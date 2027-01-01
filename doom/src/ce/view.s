; The math that places walls: distances, scales and texture columns. Runs from flash.
; Every result is exactly that of the C code; what is rare or odd is left to the C functions named ...Slow.
	.assume	adl=1

	.section .bss._view_work, "aw", @nobits
minor:	.space	5			; ld (minor + 1), hl and similar, one byte spare
major:	.space	5
product:	.space	4

; uint16_t F_Recip(uint32_t d): 0xffffffff / d, for 0x10000 <= d < 0x80000000
	.section .text._F_Recip, "ax", @progbits
	.global	_F_Recip
_F_Recip:
	ld	hl, 3
	add	hl, sp
	ld	a, (hl)
	inc	hl
	ld	hl, (hl)
recip:					; hl = d >> 8, a = its lowest byte
	ex	de, hl
	ld	hl, -0x8000
	add	hl, de
	jp	c, recip_far

	push	de			; de = d
	ld	hl, -1
	add	hl, sp
	ld	(hl), a
	dec	sp
	pop	de
	inc	sp
	ld	hl, 0xffff
	.macro	recip_bit
	scf
	adc	hl, hl
	sbc	hl, de
	jr	nc, 1f
	add	hl, de
1:	rla				; collects inverted quotient bits
	.endm
	.rept	8
	recip_bit
	.endr
	cpl
	ld	b, a
	.rept	8
	recip_bit
	.endr
	cpl
	ld	hl, 0
	ld	h, b
	ld	l, a
	ret

recip_far:				; d >= 0x800000: divide by d >> 8, which gives at most 1 too much
	ld	c, a
	ld	hl, 0x7fff
	xor	a, a
	recip_bit
	xor	a, 1
	ld	b, a
	.rept	8
	recip_bit
	.endr
	cpl				; quotient in b and a, remainder in hl
	ld	de, -512
	add	hl, de
	jr	c, 2f			; so large that the lowest byte of d does not matter
	sbc	hl, de
	push	hl
	ld	h, a
	ld	l, c
	mlt	hl
	ld	l, h
	ld	h, 0
	bit	0, b
	jr	z, 1f
	ld	de, 0
	ld	e, c
	add	hl, de
1:	ex	de, hl			; quotient * lowest byte >> 8
	pop	hl
	or	a, a
	sbc	hl, de
	ld	hl, 0
	ld	h, b
	ld	l, a
	ret	nc
	dec	hl
	ret
2:	ld	hl, 0
	ld	h, b
	ld	l, a
	ret


; fixed_t finesineapprox(int16_t x), finecosineapprox(int16_t x), 0 <= x < 8192. The table has no zeros.
	.section .text._finesineapprox, "ax", @progbits
	.global	_finesineapprox, _finecosineapprox
_finecosineapprox:
	ld	a, 8			; + 2048
	jr	1f
_finesineapprox:
	xor	a, a
1:	ld	hl, 3
	add	hl, sp
	ld	c, (hl)
	inc	hl
	add	a, (hl)
	ld	b, a
	bit	3, b
	jr	z, 1f
	cpl				; second half of a hump: mirrored
	ld	h, a
	ld	a, c
	cpl
	ld	c, a
	ld	a, h
1:	and	a, 7
	sbc	hl, hl
	ld	h, a
	ld	l, c
	add	hl, hl
	ld	de, _finesineTable_part_1
	add	hl, de
	ld	de, 0
	ld	e, (hl)
	inc	hl
	ld	d, (hl)
	bit	4, b
	jr	nz, 1f
	ex	de, hl
	ld	e, 0
	ret
1:	or	a, a
	sbc	hl, hl
	sbc	hl, de
	ld	e, -1
	ret


; bc = sine of the angle in h and l, 0 <= angle < 0x8000
	.section .text._view_sine, "ax", @progbits
sine:
	bit	6, h
	jr	z, 1f
	ld	a, l
	cpl
	ld	l, a
	ld	a, h
	cpl
	and	a, 0x7f
	ld	h, a
1:	srl	h
	rr	l
	srl	h
	rr	l
	res	0, l
	ld	de, 0
	ld	d, h
	ld	e, l
	ld	hl, _finesineTable_part_1
	add	hl, de
	ld	c, (hl)
	inc	hl
	ld	b, (hl)
	ret


; fixed_t R_ScaleFromGlobalAngle(int16_t x)
	.section .text._R_ScaleFromGlobalAngle, "ax", @progbits
	.global	_R_ScaleFromGlobalAngle
_R_ScaleFromGlobalAngle:
	ld	hl, 3
	add	hl, sp
	ld	a, (hl)
	or	a, a
	sbc	hl, hl
	ld	l, a
	add	hl, hl
	ld	de, _xtoviewangleTable
	add	hl, de
	ld	e, (hl)
	inc	hl
	ld	d, (hl)
	ld	hl, 0x4000
	add	hl, de
	bit	7, h
	jp	nz, _R_ScaleSlow
	push	hl
	ld	de, (_viewangle16)
	add	hl, de
	ld	de, (_rw_normalangle)
	or	a, a
	sbc	hl, de
	bit	7, h
	jr	nz, scale_slow
	call	sine
	pop	hl
	push	bc
	call	sine
	ld	de, (_rw_distance)
	ld	a, d
	rla
	jr	c, scale_slow
	call	_F_Multiply			; the divisor
	ld	de, -256
	add	hl, de
	jr	nc, scale_slow		; below 0x10000
	or	a, a
	sbc	hl, de
	call	recip
	pop	bc
	ex	de, hl
	call	_F_Multiply			; twice the scale
	ld	de, 0x800000
	or	a, a
	sbc	hl, de
	jr	nc, scale_max
	add	hl, de
	ld	de, 512
	or	a, a
	sbc	hl, de
	jr	c, scale_min
	add	hl, de
	push	hl
	ld	hl, 2
	add	hl, sp
	srl	(hl)
	pop	hl
	rr	h
	rr	l
	ld	e, 0
	ret
scale_max:
	ld	hl, 0x400000
	ld	e, 0
	ret
scale_min:
	ld	hl, 256
	ld	e, 0
	ret
scale_slow:
	pop	hl
	jp	_R_ScaleSlow


; int16_t R_PointToDist(int16_t x, int16_t y)
	.section .text._R_PointToDist, "ax", @progbits
	.macro	distance arg, view	; hl and a = abs((arg << 16) - view), a is the lowest byte
	ld	hl, (iy + \arg - 1)
	ld	l, 0
	ld	de, (\view + 1)
	ld	a, (\view)
	neg
	sbc	hl, de
	jp	p, 1f
	neg
	ex	de, hl
	ld	hl, 0
	sbc	hl, de
1:
	.endm

	.global	_R_PointToDist
_R_PointToDist:
	ld	iy, 0
	add	iy, sp
	distance 3, _viewx
	ld	c, a
	push	hl
	distance 6, _viewy
	ld	b, a
	pop	de
	or	a, a
	sbc	hl, de
	jr	z, 1f
	add	hl, de
	jr	c, ordered
	jr	2f
1:	add	hl, de
	ld	a, c
	cp	a, b
	jr	nc, ordered
2:	ex	de, hl
	ld	a, b
	ld	b, c
	ld	c, a
ordered:				; de, c = the longer distance and hl, b = the shorter
	ld	a, b
	ld	(minor), a
	ld	(minor + 1), hl
	ld	a, c
	ld	(major), a
	ld	(major + 1), de
	ld	hl, -256
	add	hl, de
	jp	nc, _R_PointToDistSlow	; less than 1 unit
	ex	de, hl
	call	recip
	ex	de, hl
	push	de
	ld	bc, (minor)
	call	_F_Multiply
	ld	(product), hl
	pop	de
	ld	bc, (minor + 2)
	call	_F_Multiply
	ld	h, l
	ld	l, a
	ld	de, (product + 1)
	add	hl, de			; h and l = shorter / longer, 16 bits
	.rept	5
	srl	h
	rr	l
	.endr
	res	0, l
	ld	de, 0
	ld	d, h
	ld	e, l
	ld	hl, _finesineTable_part_1 + 4094
	or	a, a
	sbc	hl, de
	ld	bc, 0
	ld	c, (hl)
	inc	hl
	ld	b, (hl)			; the cosine of the angle
	ld	de, (major + 2)
	or	a, a
	sbc	hl, hl
	ld	h, d
	ld	l, e
	ld	de, (major)
	ld	a, d
	.macro	divide_byte		; collects inverted quotient bits as the dividend leaves a
	.rept	8
	rla
	adc	hl, hl
	sbc	hl, bc
	jr	nc, 1f
	add	hl, bc
1:
	.endr
	rla
	cpl
	.endm
	divide_byte
	ld	d, a
	ld	a, e
	divide_byte
	ld	h, d
	ld	l, a
	ret


; h and l = the texture column at screen column a, for R_WallLoop:
; rw_offset -+ (rw_distance * tangent of the angle >> 16). Keeps ix.
	.section .text._R_TextureColumn, "ax", @progbits
	.global	_R_TextureColumn
_R_TextureColumn:
	or	a, a
	sbc	hl, hl
	ld	l, a
	add	hl, hl
	ld	de, _xtoviewangleTable
	add	hl, de
	ld	de, (hl)
	ld	hl, (_rw_centerangle)
	add	hl, de
	ld	a, h
	and	a, 0x40
	ld	iyl, a			; 0 left of the center: mirrored, and added
	jr	nz, 1f
	ld	a, l
	cpl
	ld	l, a
	ld	a, h
	cpl
	ld	h, a
1:	ld	de, 0
	ld	a, l
	and	a, 0xf8
	ld	e, a
	ld	a, h
	and	a, 0x1f
	ld	d, a
	srl	d
	rr	e
	ld	bc, (_rw_distance)
	bit	5, h
	jr	nz, steep
	srl	d
	rr	e
	ld	hl, _finetangentTable_part_3
	add	hl, de
	ld	e, (hl)
	inc	hl
	ld	d, (hl)
	xor	a, a
	bit	7, b
	jr	nz, any_column
	sbc	hl, hl
	ld	h, c
	ld	l, e
	mlt	hl
	ld	a, h
	ld	h, c
	ld	l, d
	mlt	hl
	add	a, l
	ld	l, a
	ld	a, h
	adc	a, 0
	ld	h, a
	ld	a, b
	ld	c, d
	ld	d, a
	mlt	de
	mlt	bc
	ld	a, l
	add	a, e
	ld	a, h
	adc	a, d
	ld	l, a
	ld	h, 0
	rl	h
	add	hl, bc
add_offset:
	ld	de, (_rw_offset)
	ld	a, iyl
	or	a, a
	jr	nz, 1f
	add	hl, de
	ret
1:	ex	de, hl
	or	a, a
	sbc	hl, de
	ret
steep:
	ld	hl, _finetangentTable_part_4
	add	hl, de
	ld	de, (hl)
	inc	hl
	inc	hl
	inc	hl
	ld	a, (hl)
any_column:				; a and de = the tangent, bc = the distance
	push	iy
	ld	l, a
	push	hl
	push	de
	push	bc
	call	_F_MulHigh
	pop	bc
	pop	de
	pop	de
	pop	iy
	jr	add_offset

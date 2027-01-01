; Multiplying, dividing and angles for the game logic. Not in viewmath.s, to keep the code for walls together.
	.assume	adl=1

	.section .bss._playmath_work, "aw", @nobits
shifted: .space	4			; the last byte stays 0
	.macro	next_byte
	ld	(shifted), hl
	ld	hl, (shifted + 1)
	.endm
	.macro	add_product i, reg
	ld	d, (iy + \i)
	ld	e, \reg
	mlt	de
	add	hl, de
	.endm

; hl = (n << 3) / (d >> 8), at most 2048, for n <= d < 0x80000000
	.section .text._long_slope, "ax", @progbits
long_slope:				; hl and a = n, de = d >> 8. Keeps c, de
	or	a, a
	sbc	hl, de
	jr	nc, 2f
	add	hl, de
	ld	b, 11
	ld	iy, 0
1:	add	iy, iy
	add	a, a
	adc	hl, hl
	sbc	hl, de
	jr	nc, 3f
	add	hl, de
	djnz	1b
	lea	hl, iy + 0
	ret
3:	inc	iy
	djnz	1b
	lea	hl, iy + 0
	ret
2:	ld	hl, 2048
	ret


; angle_t R_PointToAngle3(fixed_t x, fixed_t y): the octants are numbered as in viewtree.s
	.section .text._R_PointToAngle3, "ax", @progbits
	.global	_R_PointToAngle3
	.macro	make_positive at, bit		; c |= bit if it was negative
	ld	a, (iy + \at + 3)
	rla
	jr	nc, 1f
	or	a, a
	sbc	hl, hl
	ld	de, (iy + \at)
	sbc	hl, de
	ld	(iy + \at), hl
	ld	a, 0
	sbc	a, (iy + \at + 3)
	ld	(iy + \at + 3), a
	ld	a, c
	or	a, \bit
	ld	c, a
1:
	.endm
_R_PointToAngle3:
	ld	iy, 0
	add	iy, sp
	ld	bc, 0				; the upper byte too: it is part of an offset below
	make_positive 3, 4
	make_positive 9, 2
	ld	hl, (iy + 9)
	ld	de, (iy + 3)
	or	a, a
	sbc	hl, de
	ld	a, (iy + 12)
	sbc	a, (iy + 6)
	jr	c, 1f
	inc	c				; y >= x: x / y
	ld	hl, (iy + 9)
	ld	a, (iy + 12)
	ld	e, a
	add	hl, bc
	or	a, a
	sbc	hl, bc
	jr	nz, 2f
	or	a, a
	ret	z				; both are 0
2:	ld	a, (iy + 6)
	and	a, 0x1f				; n << 3 loses these in C too
	ld	(iy + 6), a
	ld	hl, (iy + 4)
	ld	de, (iy + 10)
	ld	a, (iy + 3)
	jr	2f
1:	ld	a, (iy + 12)
	and	a, 0x1f
	ld	(iy + 12), a
	ld	hl, (iy + 10)
	ld	de, (iy + 4)
	ld	a, (iy + 9)
2:	call	long_slope
	add	hl, hl
	add	hl, hl
	ld	de, _tantoangleTable
	add	hl, de
	ld	de, (hl)
	inc	hl
	inc	hl
	inc	hl
	ld	b, (hl)				; b and de = the angle of the slope
	push	bc
	ld	b, 0
	ld	hl, octant_angles
	add	hl, bc
	add	hl, bc
	ld	a, (hl)
	inc	hl
	ld	l, (hl)
	ld	h, l
	pop	bc
	push	af
	ld	a, l
	rla
	sbc	hl, hl				; the lower 3 bytes are all the same
	ld	a, c
	or	a, a
	jp	po, 1f				; an odd number of bits: the slope is subtracted
	pop	af
	add	hl, de
	adc	a, b
	ld	e, a
	ret
1:	pop	af
	or	a, a
	sbc	hl, de
	sbc	a, b
	ld	e, a
	ret
octant_angles:					; highest byte and the others
	.byte	0x00, 0, 0x3f, 0xff, 0x00, 0, 0xc0, 0, 0x7f, 0xff, 0x40, 0, 0x80, 0, 0xbf, 0xff


; int32_t F_MulWhole(int32_t v, int16_t w): v * w >> 8
	.section .bss._whole_work, "aw", @nobits
whole:	.space	4
	.section .text._F_MulWhole, "ax", @progbits
	.global	_F_MulWhole
_F_MulWhole:
	ld	iy, 3
	add	iy, sp
	ld	bc, (iy + 6)
	or	a, a
	sbc	hl, hl
	ex	de, hl
	sbc	hl, hl
	ld	d, (iy + 0)
	ld	e, c
	mlt	de
	ld	l, d
	add_product 0, b
	add_product 1, c
	ld	a, l
	ld	(whole), a
	next_byte
	add_product 1, b
	add_product 2, c
	ld	a, l
	ld	(whole + 1), a
	next_byte
	add_product 2, b
	add_product 3, c
	ld	a, l
	ld	(whole + 2), a
	next_byte
	add_product 3, b
	ld	a, l
	bit	7, (iy + 3)
	jr	z, 1f
	sub	a, c
1:	ld	(whole + 3), a
	bit	7, b
	jr	z, 1f
	ld	hl, (whole + 1)
	ld	de, (iy + 0)
	or	a, a
	sbc	hl, de
	ld	(whole + 1), hl
1:	ld	hl, (whole)
	ld	a, (whole + 3)
	ld	e, a
	ret


; uint16_t F_DivFraction(uint32_t a, uint32_t b): (a << 16) / b, for a < b < 0x40000000
	.section .text._F_DivFraction, "ax", @progbits
	.global	_F_DivFraction
_F_DivFraction:
	ld	iy, 0
	add	iy, sp
	ld	hl, (iy + 3)
	ld	de, (iy + 9)
	ld	c, (iy + 12)
	ld	a, (iy + 6)
	ld	b, 16
	ld	iy, 0
1:	add	iy, iy
	add	hl, hl
	adc	a, a
	sbc	hl, de
	sbc	a, c
	jr	nc, 2f
	add	hl, de
	adc	a, c
	djnz	1b
	lea	hl, iy + 0
	ret
2:	inc	iy
	djnz	1b
	lea	hl, iy + 0
	ret

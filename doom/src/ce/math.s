; Fast math that runs from flash.
	.assume	adl=1

	.macro	divide_bit		; dividend and inverted quotient in de, remainder in hl
	ex	de, hl
	adc	hl, hl
	ex	de, hl
	adc	hl, hl
	sbc	hl, bc
	jr	nc, 1f
	add	hl, bc
1:
	.endm

; The compiler's unsigned 32 bit division, e:uhl /= a:ubc. Keeps all other registers.
; Divisors below 0x800000 are fast; the library handles the rest.
	.section .text.___ldivu, "ax", @progbits
	.global	__ldivu
__ldivu:
	push	af
	push	bc
	or	a, a
	jp	nz, slow
	push	hl
	ld	hl, 0x800000
	add	hl, bc
	jp	c, slow_pop
	ld	hl, -65536
	add	hl, bc
	jr	c, divisor_17_bits
	ld	a, b
	or	a, a
	jr	nz, divisor_9_bits
	ld	a, e
	cp	a, c
	jp	nc, slow_pop		; quotient has more than 24 bits, or division by 0
divisor_9_bits:				; the top 8 bits of the dividend are less than the divisor
	pop	hl
	push	de
	ld	a, e
	ex	de, hl
	or	a, a
	sbc	hl, hl
	ld	l, a
	ld	a, 3
loop_24:
	.rept	8
	divide_bit
	.endr
	dec	a
	jp	nz, loop_24
	ex	de, hl
	adc	hl, hl
	ex	de, hl
	ld	hl, 0xffffff
	jp	divided
divisor_17_bits:			; the top 16 bits are
	ld	hl, 2
	add	hl, sp
	ld	a, (hl)
	ld	hl, 0
	ld	h, e
	ld	l, a
	ex	(sp), hl
	push	hl
	dec	sp
	pop	hl
	inc	sp
	ld	l, 0			; hl = low 16 bits of the dividend << 8
	ex	de, hl
	ex	(sp), hl		; saves de, hl = first remainder
	or	a, a
	ld	a, 2
loop_16:
	.rept	8
	divide_bit
	.endr
	dec	a
	jp	nz, loop_16
	ex	de, hl
	adc	hl, hl
	ex	de, hl
	ld	hl, 0xffff
divided:
	or	a, a
	sbc	hl, de
	pop	de
	ld	e, 0
	pop	bc
	pop	af
	ret
slow_pop:
	pop	hl
slow:
	pop	bc
	pop	af
	push	bc
	call	__ldivu_lremu_common
	ld	a, b
	pop	bc
	ret	z
	ei
	ret


; int32_t F_Mul16(int16_t a, int16_t b)
	.section .text._F_Mul16, "ax", @progbits
	.global	_F_Mul16
_F_Mul16:
	ld	iy, 0
	add	iy, sp
	ld	b, (iy + 4)
	ld	c, (iy + 7)
	mlt	bc			; high * high
	bit	7, (iy + 4)
	jr	z, 1f
	ld	hl, (iy + 6)
	ld	a, c
	sub	a, l
	ld	c, a
	ld	a, b
	sbc	a, h
	ld	b, a
1:	bit	7, (iy + 7)
	jr	z, 1f
	ld	hl, (iy + 3)
	ld	a, c
	sub	a, l
	ld	c, a
	ld	a, b
	sbc	a, h
	ld	b, a
1:	or	a, a
	sbc	hl, hl
	ex	de, hl
	sbc	hl, hl
	ld	h, (iy + 3)
	ld	l, (iy + 7)
	mlt	hl
	ld	d, (iy + 4)
	ld	e, (iy + 6)
	mlt	de
	add	hl, de			; the middle products, 17 bits
	ld	d, (iy + 3)
	ld	e, (iy + 6)
	mlt	de
	ld	(iy + 3), e		; build the result over the arguments
	ld	e, d
	ld	d, 0
	add	hl, de
	ld	(iy + 4), d
	ld	(iy + 5), c
	ld	(iy + 6), b
	ld	de, (iy + 4)
	add	hl, de			; bytes 1 to 3
	ld	(iy + 4), hl
	ld	hl, (iy + 3)
	ld	e, (iy + 6)
	ret


; void F_DoubleColumns(uint8_t *screen, uint24_t columns): copies pixels 0-1 of every 4 to pixels 2-3.
; Both have the same color, so one read is enough.
	.section .text._F_DoubleColumns, "ax", @progbits
	.global	_F_DoubleColumns
_F_DoubleColumns:
	ld	iy, 0
	add	iy, sp
	ld	hl, (iy + 3)
	ld	bc, (iy + 6)
double_16:				; columns is a multiple of 16
	.rept	16
	ld	a, (hl)
	inc	hl
	inc	hl
	ld	(hl), a
	inc	hl
	ld	(hl), a
	inc	hl
	.endr
	ex	de, hl
	ld	hl, -16
	add	hl, bc
	push	hl
	pop	bc
	or	a, a
	sbc	hl, hl
	sbc	hl, bc			; carry unless bc is 0
	ex	de, hl
	jp	c, double_16
	ret

; void F_QuadColumns(uint8_t *screen, uint8_t rows): copies pixels 0-1 of every 8 to pixels 2-7, 240 a row.
	.section .text._F_QuadColumns, "ax", @progbits
	.global	_F_QuadColumns
_F_QuadColumns:
	ld	iy, 0
	add	iy, sp
	ld	hl, (iy + 3)
	ld	b, (iy + 6)
quad_row:
	.rept	30
	ld	a, (hl)
	inc	hl
	.rept	6
	inc	hl
	ld	(hl), a
	.endr
	inc	hl
	.endr
	dec	b
	jp	nz, quad_row
	ret

; void F_StretchRows(uint8_t *lcd, const uint8_t *screen, uint8_t pairs): 240 pixels wide to 320, every 2 rows to 3.
; Pixels abc become aabc: abc is written in its own place, and then again 1 pixel to the right.
	.section .text._F_StretchRows, "ax", @progbits
	.global	_F_StretchRows
_F_StretchRows:
	push	ix
	ld	ix, 0
	add	ix, sp
	ld	iy, (ix + 6)
	ld	b, (ix + 12)
	ld	ix, (ix + 9)
	lea	ix, ix + 60
stretch_pair:
	ld	de, 320
	lea	hl, iy + 0
	add	hl, de			; the next row on the LCD
	lea	iy, iy + 80
	ld	a, 2
stretch_two:				; ix and iy point to the middle of a half row
	.set	group, 0
	.rept	40
	ld	de, (ix + 3 * group - 60)
	ld	(iy + 4 * group - 80), e
	ld	(iy + 4 * group - 79), de
	ld	(hl), e
	inc	hl
	ld	(hl), de
	inc	hl
	inc	hl
	inc	hl
	.set	group, group + 1
	.endr
	lea	ix, ix + 120
	lea	iy, iy + 80
	lea	iy, iy + 80
	dec	a
	jp	nz, stretch_two
	push	hl			; the start of the row after hl's
	pop	iy
	lea	iy, iy + 80
	ld	a, 2
stretch_one:
	.set	group, 0
	.rept	40
	ld	de, (ix + 3 * group - 60)
	ld	(iy + 4 * group - 80), e
	ld	(iy + 4 * group - 79), de
	.set	group, group + 1
	.endr
	lea	ix, ix + 120
	lea	iy, iy + 80
	lea	iy, iy + 80
	dec	a
	jp	nz, stretch_one
	lea	iy, iy - 80		; the start of the next row
	dec	b
	jp	nz, stretch_pair
	pop	ix
	ret

; void F_Archive(const char *name): moves an appvar from RAM to the archive or back. The OS may throw an error.
	.section .text._F_Archive, "ax", @progbits
	.global	_F_Archive
	.equ	OP1, 0xD005F8
	.equ	FLAGS, 0xD00080
	.equ	APPVAR, 0x15
	.equ	ARC_UNARC, 0x021448
_F_Archive:
	pop	bc
	pop	hl
	push	hl
	push	bc
	push	ix
	ld	de, OP1
	ld	a, APPVAR
	ld	(de), a
	inc	de
	ld	bc, 8				; the name and its 0
	ldir
	ld	iy, FLAGS
	call	ARC_UNARC
	pop	ix
	ret

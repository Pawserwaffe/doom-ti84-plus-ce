; The hottest routines. They run from flash: for loops like these its cache is faster than the LCD's cursor
; memory. Runs with interrupts off: uses the shadow registers.
	.assume	adl=1
	.section .text._fast, "ax", @progbits

	.equ	PITCH, 240

; void F_DrawWall(uint8_t *dest, const uint8_t *cmap, const uint8_t *src, uint16_t frac, uint16_t step, uint8_t count)
; Draws count (1-255) pixels, each 2 wide: cmap[src[frac >> 9]], frac += step.
; cmap must be 256-byte aligned. frac must not pass 65535 before the last pixel, and (step & 511) != 511.
;
; The texture pointer moves by step >> 9 plus the carry of an 8 bit fraction. The fraction really has
; 9 bits: its lowest bit carries every other pixel if step is odd, so even and odd pixels of the
; unrolled loop each have their own fraction step (b and ixl).
	.global	_F_DrawWall
_F_DrawWall:
	push	ix
	ld	iy, 0
	add	iy, sp
	ld	de, 0
	ld	a, (iy + 19)		; step
	srl	a
	ld	b, (iy + 18)
	rr	b			; b = 8 bit fraction step
	sbc	a, a
	ld	ixl, a			; -1 if step is odd
	ld	a, (iy + 16)		; frac
	srl	a
	ld	e, a
	ld	c, (iy + 15)
	rr	c			; c = 8 bit fraction
	sbc	a, a			; -1 if frac is odd
	xor	a, (iy + 21)
	and	a, 1
	and	a, ixl			; 1 if even pixels take the extra step
	ld	hl, (iy + 12)
	add	hl, de			; hl = first texel
	ld	d, a
	ld	a, ixl
	and	a, 1
	xor	a, d			; 1 if odd pixels take it
	add	a, b
	ld	ixl, a
	ld	a, b
	add	a, d
	ld	b, a
	ld	a, (iy + 19)
	srl	a
	ld	de, 0
	ld	e, a
	exx
	ld	a, (iy + 21)
	add	a, 15
	rra				; keep the carry of 241-255 + 15
	srl	a
	srl	a
	srl	a
	ld	ixh, a			; passes of 16 pixels
	xor	a, a
	sub	a, (iy + 21)
	and	a, 15			; pixels to skip in the first pass
	ld	hl, wall_loop
	srl	a
	ld	d, a
	ld	e, 29
	mlt	de			; clears the upper byte of de
	jr	nc, 1f
	ld	bc, 14
	add	hl, bc
1:	add	hl, de
	push	hl
	ld	hl, (iy + 6)
	ld	de, (iy + 9)
	ld	bc, PITCH - 1
	exx
	ret

	.macro	pixel step
	ld	a, (hl)
	exx
	ld	e, a
	ld	a, (de)
	ld	(hl), a
	inc	hl
	ld	(hl), a
	add	hl, bc
	exx
	ld	a, c
	add	a, \step
	ld	c, a
	adc	hl, de
	.endm

wall_loop:
	.rept	8
	pixel	b
	pixel	ixl
	.endr
	dec	ixh
	jp	nz, wall_loop
	pop	ix
	ret


; F_DrawWall with pixels 4 wide and 2 high: a quarter of the texels, and the fraction needs only 8 bits
	.global	_F_DrawSimple
_F_DrawSimple:
	push	ix
	ld	iy, 0
	add	iy, sp
	ld	hl, (iy + 12)
	ld	de, 0
	ld	a, (iy + 16)		; frac
	srl	a
	ld	c, (iy + 15)
	rr	c			; c = 8 bit fraction
	ld	e, a
	add	hl, de			; hl = first texel
	ld	b, (iy + 18)		; b = fraction of 2 steps
	ld	e, (iy + 19)
	exx
	ld	hl, simple_end
	ld	a, (iy + 21)
	srl	a
	jr	z, 1f
	ld	l, a
	add	a, 7
	rra
	srl	a
	srl	a
	ld	ixh, a			; passes of 8 pairs
	xor	a, a
	sub	a, l
	and	a, 7			; pairs to skip in the first pass
	ld	de, 26
	ld	d, a
	mlt	de
	ld	hl, simple_loop
	add	hl, de
1:	push	hl
	ld	hl, (iy + 6)
	ld	de, (iy + 9)
	ld	bc, PITCH - 3
	exx
	ret
simple_loop:
	.rept	8
	ld	a, (hl)
	exx
	ld	e, a
	ld	a, (de)
	ld	(hl), a
	inc	hl
	ld	(hl), a
	inc	hl
	ld	(hl), a
	inc	hl
	ld	(hl), a
	add	hl, bc
	ld	(hl), a
	inc	hl
	ld	(hl), a
	inc	hl
	ld	(hl), a
	inc	hl
	ld	(hl), a
	add	hl, bc
	exx
	ld	a, c
	add	a, b
	ld	c, a
	adc	hl, de
	.endr
	dec	ixh
	jp	nz, simple_loop
simple_end:
	bit	0, (iy + 21)
	jr	z, 1f			; no single row left
	ld	a, (hl)
	exx
	ld	e, a
	ld	a, (de)
	ld	(hl), a
	inc	hl
	ld	(hl), a
	inc	hl
	ld	(hl), a
	inc	hl
	ld	(hl), a
	exx
1:	pop	ix
	ret


; F_DrawFlat with pixels 4 wide. Changes its arguments.
	.global	_F_DrawFlatWide
_F_DrawFlatWide:
	ld	iy, 0
	add	iy, sp
	ld	a, (iy + 6)
	ld	(iy + 7), a
	ld	(iy + 8), a
	xor	a, a
	sub	a, (iy + 9)
	and	a, 7
	ld	d, a
	ld	e, 5
	mlt	de			; clears the upper byte of de
	ld	hl, flat_wide_loop
	add	hl, de
	push	hl
	ld	e, PITCH - 1
	ld	bc, (iy + 6)
	ld	hl, (iy + 3)
	ld	a, (iy + 9)
	add	a, 7
	rra
	srl	a
	srl	a			; passes of 8 pixels
	ret
flat_wide_loop:
	.rept	8
	ld	(hl), c
	inc	hl
	ld	(hl), bc
	add	hl, de
	.endr
	dec	a
	jr	nz, flat_wide_loop
	ret


; void F_DrawFlat(uint8_t *dest, uint8_t color, uint8_t count)
; Fills count (1-255) pixels, each 2 wide.
	.global	_F_DrawFlat
_F_DrawFlat:
	ld	iy, 0
	add	iy, sp
	ld	a, (iy + 9)
	add	a, 7
	rra
	srl	a
	srl	a
	ld	b, a			; passes of 8 pixels
	xor	a, a
	sub	a, (iy + 9)
	and	a, 7
	add	a, a
	add	a, a
	ld	de, 0
	ld	e, a
	ld	hl, flat_loop
	add	hl, de
	push	hl
	ld	hl, (iy + 3)
	ld	c, (iy + 6)
	ld	e, PITCH - 1
	ret
flat_loop:
	.rept	8
	ld	(hl), c
	inc	hl
	ld	(hl), c
	add	hl, de
	.endr
	djnz	flat_loop
	ret

; uint16_t F_FracStep(uint32_t scale): (uint16_t)((0xffffffff / scale) >> 7), which is
; (2^25 - 1) / scale. Its lowest 16 bits are all ones, so the division just shifts in ones.
	.global	_F_FracStep
_F_FracStep:
	ld	hl, 3
	add	hl, sp
	ld	de, (hl)
	inc	hl
	inc	hl
	ld	a, (hl)			; bits 16-23
	inc	hl
	ld	c, (hl)			; bits 24-31
	rla
	ld	a, 0
	adc	a, a
	or	a, c
	jp	nz, _R_FracStepSlow	; scale >= 0x800000: never seen, but keep it exact
	ld	hl, 511
	sbc	hl, de			; carry is clear
	jp	nc, _R_FracStepSlow	; scale < 512
	ld	hl, 511
	ld	b, 2
frac_byte:
	.rept	8
	scf
	adc	hl, hl
	sbc	hl, de
	jr	nc, 1f
	add	hl, de
1:	rla				; collects inverted quotient bits
	.endr
	cpl
	ld	c, a
	push	bc
	dec	b
	jr	z, 1f
	jp	frac_byte
1:	pop	hl			; l = low byte
	pop	de			; e = high byte
	ld	h, e
	ret


; int16_t F_MulHigh(int16_t a, uint32_t b): (int16_t)((a * (int32_t)b) >> 16)
	.global	_F_MulHigh
_F_MulHigh:
	ld	iy, 0
	add	iy, sp
	ld	bc, (iy + 3)		; a
	ld	h, c
	ld	l, (iy + 6)
	mlt	hl
	ld	a, h
	ld	h, c
	ld	l, (iy + 7)
	mlt	hl
	add	a, l
	ld	l, a
	ld	a, h
	adc	a, 0
	ld	h, a
	ld	d, b
	ld	e, (iy + 6)
	mlt	de
	ld	a, l
	add	a, e
	ld	a, h
	adc	a, d
	ld	l, a
	ld	h, 0
	rl	h
	ld	d, c
	ld	e, (iy + 8)
	mlt	de
	add	hl, de
	ld	d, b
	ld	e, (iy + 7)
	mlt	de
	add	hl, de
	ld	d, c
	ld	e, (iy + 9)
	mlt	de
	ld	a, h
	add	a, e
	ld	d, b
	ld	e, (iy + 8)
	mlt	de
	add	a, e
	ld	h, a
	bit	7, b
	ret	z
	ld	de, (iy + 6)
	or	a, a
	sbc	hl, de
	ret



; The compiler's 32 bit shifts, a:ubc by l, moving whole bytes first. They keep all other registers.
	.global	__lshrs, __lshru, __lshl
	.section .text.__lshl, "ax", @progbits

	.macro	shift_right_8
	push	af
	inc	sp
	push	bc
	inc	sp
	pop	bc
	inc	sp
	.endm

__lshru:
	push	hl
	ld	h, a
	ld	a, l
lshru_bytes:
	sub	a, 8
	jr	c, 1f
	ld	l, a
	ld	a, h
	shift_right_8
	ld	h, 0
	ld	a, l
	jr	lshru_bytes
1:	add	a, 8
	ld	l, a
	ld	a, h
	jr	z, shift_done
	push	de
	ld	e, a
	ld	a, c
	push	bc
	ld	b, l
	inc	sp
	ex	(sp), hl
	srl	e			; clears bit 7, so sra is right for the other bits
	jr	shift_first
__lshrs:
	push	hl
	ld	h, a
	ld	a, l
lshrs_bytes:
	sub	a, 8
	jr	c, 1f
	ld	l, a
	ld	a, h
	shift_right_8
	rla
	sbc	a, a
	ld	h, a
	ld	a, l
	jr	lshrs_bytes
1:	add	a, 8
	ld	l, a
	ld	a, h
	jr	z, shift_done
	push	de
	ld	e, a
	ld	a, c
	push	bc
	ld	b, l
	inc	sp
	ex	(sp), hl
2:	sra	e
shift_first:
	rr	h
	rr	l
	rra
	djnz	2b
	ex	(sp), hl
	dec	sp
	pop	bc
	ld	c, a
	ld	a, e
	pop	de
shift_done:
	pop	hl
	ret

__lshl:
	push	hl
	ld	h, a
	ld	a, l
1:	sub	a, 8
	jr	c, 2f
	push	bc
	ld	hl, 2
	add	hl, sp
	ld	h, (hl)
	dec	sp
	pop	bc
	inc	sp
	ld	c, 0
	jr	1b
2:	add	a, 8
	ld	l, a
	ld	a, h
	jr	z, 4f
	push	bc
	ld	b, l
	ex	(sp), hl
3:	add	hl, hl
	rla
	djnz	3b
	ex	(sp), hl
	pop	bc
4:	pop	hl
	ret


; fixed_t FixedMul(fixed_t a, fixed_t b): the low 32 bits of (a * b) >> 16, exactly.
; Adds up byte products column by column in 'work', where each column's sum is read back
; one byte further on, which is a shift by 8.
	.section .bss._fixedmul_work, "aw", @nobits
work:	.space	7
	.section .text._FixedMul, "ax", @progbits
	.global	_FixedMul

	.macro	product reg, high, low, i, j	; reg = a[i] * b[j]
	ld	\high, (iy + 3 + \i)
	ld	\low, (iy + 9 + \j)
	mlt	\reg
	.endm
	.macro	addproduct i, j
	product	de, d, e, \i, \j
	add	hl, de
	.endm

_FixedMul:
	ld	iy, 0
	lea	hl, iy + 0
	add	iy, sp
	ld	(work + 3), hl
	product	hl, h, l, 0, 0
	ld	(work), hl
	ld	hl, (work + 1)
	addproduct 0, 1
	addproduct 1, 0
	ld	(work + 1), hl
	ld	hl, (work + 2)
	addproduct 0, 2
	addproduct 1, 1
	addproduct 2, 0
	ld	(work + 2), hl
	ld	hl, (work + 3)
	addproduct 0, 3
	addproduct 1, 2
	addproduct 2, 1
	addproduct 3, 0
	ld	(work + 3), hl
	ld	hl, (work + 4)
	addproduct 1, 3
	addproduct 2, 2
	addproduct 3, 1
	product	de, d, e, 2, 3
	ld	a, h
	add	a, e
	product	de, d, e, 3, 2
	add	a, e
	ld	h, a
	bit	7, (iy + 3 + 3)		; the products were unsigned: correct for negative a, then b
	jr	z, 1f
	ld	de, (iy + 9)
	or	a, a
	sbc	hl, de
1:	bit	7, (iy + 9 + 3)
	jr	z, 1f
	ld	de, (iy + 3)
	or	a, a
	sbc	hl, de
1:	ld	a, l
	ld	(work + 4), a
	ld	e, h
	ld	hl, (work + 2)
	ret

; Multiplying and dividing for the renderer. The linker keeps the files in alphabetical order: what is used for
; every wall is in view.s to wallsetup.s, next to each other, so that it fits the 8 KB flash cache together.
	.assume	adl=1

	.section .bss._viewmath_work, "aw", @nobits
	.global	_wide_result
partial: .space	4
shifted: .space	4			; the last byte stays 0
_wide_result:
result:	.space	5

; hl = bc * de >> 8 and a = the lowest byte, for the low 16 bits of bc and de, unsigned. For ce/view.s too.
	.section .text._F_Multiply, "ax", @progbits
	.global	_F_Multiply
_F_Multiply:
	or	a, a
	sbc	hl, hl
	ld	h, c
	ld	l, d
	mlt	hl
	push	hl
	ld	h, b
	ld	l, e
	mlt	hl
	ld	a, c
	ld	c, d
	ld	d, a
	mlt	bc
	mlt	de
	ld	(partial + 1), bc
	ld	a, d
	ld	(partial), a
	ld	a, e
	ex	de, hl
	ld	hl, (partial)
	add	hl, de
	pop	de
	add	hl, de
	ret

	.section .text._F_MultiplyWide, "ax", @progbits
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

; result = (iy) * bc >> 16, where (iy) is a signed 32 bit number and bc is unsigned. Keeps bc, iy; a is lost
	.global	_F_MultiplyWide, _wide_result
_F_MultiplyWide:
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
	next_byte
	add_product 1, b
	add_product 2, c
	ld	a, l
	ld	(result), a
	next_byte
	add_product 2, b
	add_product 3, c
	ld	a, l
	ld	(result + 1), a
	next_byte
	add_product 3, b
	bit	7, (iy + 3)
	jr	z, 1f
	or	a, a
	sbc	hl, bc
1:	ld	(result + 2), hl
	ret


; uint16_t F_SlopeDiv(uint16_t n, uint16_t d): n >= d ? 2048 : n * 2048 / d
	.section .text._F_SlopeDiv, "ax", @progbits
	.global	_F_SlopeDiv
_F_SlopeDiv:
	ld	iy, 0
	add	iy, sp
	or	a, a
	sbc	hl, hl
	ex	de, hl
	sbc	hl, hl
	ld	e, (iy + 6)
	ld	d, (iy + 7)
	ld	l, (iy + 3)
	ld	h, (iy + 4)
	sbc	hl, de
	jr	nc, 2f
	add	hl, de
	.global	_F_SlopeDivRegisters		; hl / de, for hl < de < 0x10000. Keeps c, de
_F_SlopeDivRegisters:
	xor	a, a
	.macro	slope_bit
	add	hl, hl
	sbc	hl, de
	jr	nc, 1f
	add	hl, de
1:	rla				; collects inverted quotient bits
	.endm
	.rept	3
	slope_bit
	.endr
	xor	a, 7
	ld	b, a
	.rept	8
	slope_bit
	.endr
	cpl
	ld	h, b
	ld	l, a
	ret
2:	ld	hl, 2048
	ret

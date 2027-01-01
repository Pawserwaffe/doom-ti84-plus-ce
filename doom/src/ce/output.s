; void F_ShowWide(uint8_t *lcd, const uint8_t *screen, uint8_t pairs, uint8_t quarter)
; F_StretchRows for a view of which only pixels 0-1 of every 4 (or 8, if quarter) are drawn: each of those
; is a run of 5 1/3 (or 10 2/3) pixels on the LCD. Writes from the bottom right up, with pushes of 3 pixels.
	.assume	adl=1

	.section .bss._output_work, "aw", @nobits
savedsp: .space	3
before:	.space	3			; address of the pixel before the first one, which gets overwritten
pixel:	.space	1

	.macro	load reg, high, low, offset	; all 3 bytes = the color of the cell at offset
	ld	\reg, (iy + \offset - 1)
	ld	\low, \high
	.endm
	.macro	load_next
	.set	cell, cell - 1
	.if	cell >= 0
	.if	swapped
	load	hl, h, l, (cell * stride - 120)
	.else
	load	de, d, e, (cell * stride - 120)
	.endif
	.endif
	.endm
	.macro	push_now
	.if	swapped
	push	de
	.else
	push	hl
	.endif
	.endm
	.macro	run width			; the current cell is that wide, less what the previous push took
	.set	rest, \width - taken
	.rept	rest / 3
	push_now
	.endr
	.set	rest, rest % 3
	load_next
	.set	taken, 0
	.if	cell < 0
	push_now				; 2 pixels are left, and one too many
	.elseif	rest == 1
	.if	swapped
	ld	d, h
	ld	e, h
	.else
	ld	h, d
	ld	l, d
	.endif
	push_now
	.set	taken, 2
	.elseif	rest == 2
	.if	swapped
	ld	e, h
	.else
	ld	l, d
	.endif
	push_now
	.set	taken, 1
	.endif
	.set	swapped, 1 - swapped
	.endm

	.macro	show_rows columns, a, b, c
	.set	stride, 240 / \columns
9:
	.set	cell, \columns - 1
	.set	swapped, 0
	.set	taken, 0
	load	hl, h, l, (cell * stride - 120)
	.rept	\columns / 3
	run	\c
	run	\b
	run	\a
	.endr
	inc	sp
	djnz	1f
	dec	a
	jp	z, finish
	ld	b, 3
	lea	iy, iy - 120
	lea	iy, iy - 120
	jp	9b
1:	bit	1, b			; the lower row of a pair is shown once, the upper one twice
	jp	z, 9b
	lea	iy, iy - 120
	lea	iy, iy - 120
	jp	9b
	.endm

	.section .text._F_ShowWide, "ax", @progbits
	.global	_F_ShowWide
_F_ShowWide:
	ld	iy, 0
	add	iy, sp
	ld	(savedsp), iy
	ld	hl, (iy + 3)
	dec	hl
	ld	(before), hl
	ld	a, (hl)
	ld	(pixel), a
	ld	a, (iy + 9)
	ld	hl, 0
	ld	l, a
	ld	h, 240				; 3 * 320 = 240 * 4
	mlt	hl
	add	hl, hl
	push	hl				; pairs * 480
	add	hl, hl
	ld	de, (iy + 3)
	add	hl, de
	ex	de, hl				; end of the last row on the LCD
	pop	hl
	ld	bc, (iy + 6)
	add	hl, bc
	ld	bc, -120
	add	hl, bc
	bit	0, (iy + 12)
	push	hl
	pop	iy				; middle of the last row
	ex	de, hl
	ld	sp, hl
	ld	b, 3
	jp	nz, quarter
half:
	show_rows 60, 6, 5, 5
quarter:
	show_rows 30, 11, 11, 10
finish:
	ld	sp, (savedsp)
	ld	hl, (before)
	ld	a, (pixel)
	ld	(hl), a
	ret

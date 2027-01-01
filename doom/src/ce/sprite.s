; The math that places sprites. Runs from flash. Offsets in mobj_t are asserted in r_draw.c.
	.assume	adl=1

	.section .bss._sprite_work, "aw", @nobits
point_x: .space	4
point_y: .space	4
saved:	.space	4
	.global	_view_tx, _view_tz
_view_tz: .space 4
_view_tx: .space 4

	.section .text._FixedMul3216, "ax", @progbits
; the same for a factor of which the sign is in the carry flag, and bc are the lower 16 bits
multiply_signed:
	jp	nc, _F_MultiplyWide
	call	_F_MultiplyWide
	ld	hl, (_wide_result)
	ld	de, (iy + 0)
	or	a, a
	sbc	hl, de
	ld	(_wide_result), hl
	ld	a, (_wide_result + 3)
	sbc	a, (iy + 3)
	ld	(_wide_result + 3), a
	ret

; fixed_t FixedMul3216(fixed_t a, uint16_t blw)
	.global	_FixedMul3216, _FixedMulAngle
_FixedMul3216:
	ld	iy, 3
	add	iy, sp
	ld	bc, (iy + 6)
	call	_F_MultiplyWide
1:	ld	hl, (_wide_result)
	ld	de, (_wide_result + 3)
	ret

; fixed_t FixedMulAngle(fixed_t a, fixed_t b), b is a sine
_FixedMulAngle:
	ld	iy, 3
	add	iy, sp
	ld	bc, (iy + 6)
	ld	a, (iy + 9)
	rla
	call	multiply_signed
	jr	1b


; uint8_t F_ThingInView(const mobj_t *thing): sets view_tz and view_tx, the distance ahead and to the right.
; 0 if it is behind the view, too far away or too far off the side.
	.global	_F_ThingInView
	.macro	difference offset, view, to
	ld	hl, (iy + \offset)
	ld	de, (\view)
	or	a, a
	sbc	hl, de
	ld	(\to), hl
	ld	hl, \view + 3
	ld	a, (iy + \offset + 3)
	sbc	a, (hl)
	ld	(\to + 3), a
	.endm
	.macro	multiply_by point, sine
	ld	iy, \point
	ld	bc, (\sine)
	ld	a, (\sine + 3)
	rla
	call	multiply_signed
	.endm
	.macro	save
	ld	hl, (_wide_result)
	ld	(saved), hl
	ld	a, (_wide_result + 3)
	ld	(saved + 3), a
	.endm

_F_ThingInView:
	ld	hl, 3
	add	hl, sp
	ld	iy, (hl)
	difference 9, _viewx, point_x
	difference 13, _viewy, point_y
	multiply_by point_x, _viewcos
	save
	multiply_by point_y, _viewsin
	ld	hl, (_wide_result)
	ld	de, (saved)
	add	hl, de
	ld	(_view_tz), hl
	ld	hl, saved + 3
	ld	a, (_wide_result + 3)
	adc	a, (hl)
	ld	(_view_tz + 3), a
	rla
	jp	c, not_in_view
	ld	hl, (_view_tz + 1)
	ld	de, 0x400
	or	a, a
	sbc	hl, de
	jp	c, not_in_view			; less than 4 units
	ld	de, 0x50000 - 0x400
	sbc	hl, de
	jr	c, 1f
	jp	nz, not_in_view			; more than 1280 units
	ld	a, (_view_tz)
	or	a, a
	jp	nz, not_in_view
1:
	multiply_by point_y, _viewcos
	save
	multiply_by point_x, _viewsin
	ld	hl, (_wide_result)
	ld	de, (saved)
	or	a, a
	sbc	hl, de
	ld	(_view_tx), hl
	ex	de, hl
	ld	hl, saved + 3
	ld	a, (_wide_result + 3)
	sbc	a, (hl)
	ld	(_view_tx + 3), a
	jp	p, 1f
	ld	c, a				; c, de = abs(tx)
	or	a, a
	sbc	hl, hl
	sbc	hl, de
	ex	de, hl
	ld	a, 0
	sbc	a, c
1:	ld	c, a
	ld	hl, (_view_tz)
	ld	a, (_view_tz + 3)
	add	hl, hl
	adc	a, a
	add	hl, hl
	adc	a, a
	or	a, a
	sbc	hl, de
	sbc	a, c
	ld	a, 1
	ret	nc
not_in_view:
	xor	a, a
	ret


; uint24_t F_RecipSmall(uint24_t d): 0xffffffff / d, for 0x800 <= d < 0x400000
	.section .text._F_RecipSmall, "ax", @progbits
	.global	_F_RecipSmall
_F_RecipSmall:
	ld	hl, 3
	add	hl, sp
	ld	de, (hl)
	ld	hl, 0x7ff			; the first 11 of 32 bits
	xor	a, a
	.macro	recip_bit
	scf
	adc	hl, hl
	sbc	hl, de
	jr	nc, 1f
	add	hl, de
1:	rla					; collects inverted quotient bits
	.endm
	.rept	5
	recip_bit
	.endr
	xor	a, 0x1f
	ld	(_wide_result + 2), a
	.rept	8
	recip_bit
	.endr
	cpl
	ld	b, a
	.rept	8
	recip_bit
	.endr
	cpl
	ld	hl, (_wide_result)
	ld	h, b
	ld	l, a
	ret

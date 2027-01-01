; Everything about a wall that does not depend on the column: what R_StoreWallRange of Doom does before and
; after the columns are drawn. Runs from flash. The layouts are asserted in r_draw.c.
;
; Heights are kept in 24 bits, in 1/256 units: those of sectors never have more. Only the view has 1/65536.
	.assume	adl=1

; wall_t
	.equ	SCALE, 0
	.equ	TOPFRAC, 8
	.equ	BOTTOMFRAC, 16
	.equ	PIXHIGH, 24
	.equ	PIXLOW, 32
	.equ	X, 40
	.equ	STOPX, 41
	.equ	MARKCEILING, 42
	.equ	MARKFLOOR, 43
	.equ	MASKED, 44
	.equ	DIDSOLID, 45
	.equ	LOW, 46
	.equ	COLUMN, 50
	.equ	DEST, 53
	.equ	CEILINGCOLOR, 56
	.equ	FLOORCOLOR, 58
	.equ	COLORMAP, 59
	.equ	CLIPS, 62
	.equ	MIDDLE, 65
	.equ	TOP, 83
	.equ	BOTTOM, 101
	.equ	MASKEDCOLUMNS, 119
; tier_t
	.equ	MID, 10
	.equ	LASTCOLUMN, 12
; drawseg_t
	.equ	DS_SEG, 0
	.equ	DS_X1, 3
	.equ	DS_X2, 5
	.equ	DS_SCALE1, 7
	.equ	DS_SCALE2, 11
	.equ	DS_SCALESTEP, 15
	.equ	DS_SILHOUETTE, 19
	.equ	DS_BSILHEIGHT, 21
	.equ	DS_TSILHEIGHT, 25
	.equ	DS_TOPCLIP, 29
	.equ	DS_BOTTOMCLIP, 32
	.equ	DS_MASKED, 35
	.equ	DS_SIZE, 38
	.equ	MAXDRAWSEGS, 128
	.equ	MAXOPENINGS, 120 * 16
; sector_t, side_t, line_t, seg_t
	.equ	FLOOR, 1			; height / 256
	.equ	CEILING, 5
	.equ	FLOORPIC, 38
	.equ	CEILINGPIC, 40
	.equ	LIGHT, 42
	.equ	SIDE_TEXTUREOFFSET, 3
	.equ	SIDE_ROWOFFSET, 5
	.equ	SIDE_TOP, 7
	.equ	SIDE_BOTTOM, 9
	.equ	SIDE_MID, 11
	.equ	LINE_FLAGS, 26
	.equ	LINE_R_FLAGS, 32
	.equ	PEGTOP_BIT, 3			; ML_DONTPEGTOP
	.equ	PEGBOTTOM_BIT, 4
	.equ	RF_CLOSED_BIT, 4
	.equ	SEG_OFFSET, 8
	.equ	SEG_ANGLE, 10
	.equ	SEG_SIDENUM, 12

	.section .bss._wallsetup_work, "aw", @nobits
first:	.space	3			; column, the upper bytes stay 0
last:	.space	3
side:	.space	3
hyp:	.space	3
angle:	.space	3			; index of the sine
zero:	.space	1			; followed by a height: that height in 1/65536
height:	.space	3
step:	.space	3			; of the scale, without the sign
several: .space	1
rising:	.space	1			; 0 if the step is negative
front_floor: .space 3
front_ceiling: .space 3			; that of the back sector if both have a sky
back_floor: .space 3
back_ceiling: .space 3
worldtop: .space 4
worldbottom: .space 4
worldhigh: .space 4
worldlow: .space 4
negative: .space 4
mirrored: .space 3
factor:	.space	3
target:	.space	3

	.section .text._F_SetupWall, "ax", @progbits

	.macro	world height_, to		; to = height - viewz
	ld	hl, (\height_)
	ld	(height), hl
	ld	hl, (zero)
	ld	de, (_viewz)
	or	a, a
	sbc	hl, de
	ld	(\to), hl
	ld	a, (height + 2)
	ld	hl, _viewz + 3
	sbc	a, (hl)
	ld	(\to + 3), a
	.endm

	.macro	compare a_, b_			; flags of a - b, signed: use m and p
	ld	hl, (\a_)
	ld	de, (\b_)
	or	a, a
	sbc	hl, de
	.endm

	.macro	project from, to
	ld	iy, \from
	ld	hl, _wl + \to
	call	project_height
	.endm

; hl = ((iy) * (hl) >> 16), and the upper byte in _wide_result + 3, for 32 signed and 24 unsigned bits
	.global	_F_MultiplyHeight
_F_MultiplyHeight:
multiply_height:
	ld	bc, (hl)
	inc	hl
	inc	hl
	ld	a, (hl)
	ld	(factor), a
	ld	hl, 0
	ld	h, b
	ld	l, c
	push	hl
	pop	bc
	call	_F_MultiplyWide
	ld	a, (factor)
	or	a, a
	ld	hl, (_wide_result)
	ret	z
	ld	c, a
	ld	de, 0
	ld	d, (iy + 0)
	ld	e, c
	mlt	de
	add	hl, de
	ld	(_wide_result), hl
	ld	hl, _wide_result + 3
	ld	a, (hl)
	adc	a, 0
	ld	(hl), a
	ld	hl, (_wide_result + 1)
	ld	d, (iy + 1)
	ld	e, c
	mlt	de
	add	hl, de
	ld	(_wide_result + 1), hl
	ld	hl, (_wide_result + 2)
	ld	d, (iy + 2)
	ld	e, c
	mlt	de
	add	hl, de
	ld	b, (iy + 3)
	mlt	bc
	ld	a, h
	add	a, c
	ld	h, a
	ld	(_wide_result + 2), hl
	ld	hl, (_wide_result)
	ret

; hl points to a row and its step in wl: where height (iy) is
project_height:
	ld	(target), hl
	ld	hl, _wl + SCALE
	call	multiply_height
	ex	de, hl
	ld	hl, 0x400000			; center of the view
	or	a, a
	sbc	hl, de
	ex	de, hl
	ld	hl, _wide_result + 3
	ld	a, 0
	sbc	a, (hl)
	ld	hl, (target)
	ld	(hl), de
	inc	hl
	inc	hl
	inc	hl
	ld	(hl), a
	inc	hl
	ld	(target), hl

	ld	a, (several)			; if there is only one column to draw, the steps do not matter
	or	a, a
	ret	z
	ld	a, (rising)			; the step is -(height * step >> 16), rounded down before the sign
	or	a, a
	jr	nz, 1f
	sbc	hl, hl
	ld	de, (iy + 0)
	sbc	hl, de
	ld	(negative), hl
	ld	a, 0
	sbc	a, (iy + 3)
	ld	(negative + 3), a
	ld	iy, negative
1:	ld	hl, step
	call	multiply_height
	ex	de, hl
	or	a, a
	sbc	hl, hl
	sbc	hl, de
	ex	de, hl
	ld	hl, _wide_result + 3
	ld	a, 0
	sbc	a, (hl)
	ex	de, hl
; stores a and hl, times 1, 2 or 4 for lower detail, at (target)
store_step:
	ld	c, a
	ld	a, (_walldetail)
	or	a, a
	ld	a, c
	jr	z, 1f
	add	hl, hl
	adc	a, a
	ld	c, a
	ld	a, (_walldetail)
	cp	a, 3
	ld	a, c
	jr	nz, 1f
	add	hl, hl
	adc	a, a
1:	ex	de, hl
	ld	hl, (target)
	ld	(hl), de
	inc	hl
	inc	hl
	inc	hl
	ld	(hl), a
	ret


; hl = bc * (e and hl) >> 16 rounded down, for 0 <= bc < 65536 and a sine
multiply_sine:
	ld	a, e
	or	a, a
	jr	nz, 1f
	ex	de, hl
	call	_F_Multiply
	ld	de, 0
	jr	2f
1:	ex	de, hl
	or	a, a
	sbc	hl, hl
	sbc	hl, de
	ex	de, hl
	call	_F_Multiply
	or	a, a			; a rest?
	ld	de, 0
	jr	z, 3f
	inc	hl
3:	ld	de, 255			; round up
	add	hl, de
	ld	(height), hl
	ld	de, (height + 1)
	or	a, a
	sbc	hl, hl
	sbc.s	hl, de
	ret
2:	ld	(height), hl
	ld	hl, (height + 1)		; 16 bits, followed by a byte that nobody uses
	ret


; hl = (hl)[iy field de] helper: hl = the 16 bit entry number hl of the table at de, upper byte 0
entry:
	add	hl, hl
	add	hl, de
	ld	de, 0
	ld	e, (hl)
	inc	hl
	ld	d, (hl)
	ex	de, hl
	ret

	.macro	side_texture field		; hl = the side's texture number
	ld	iy, (side)
	ld	hl, 0
	ld	l, (iy + \field)
	ld	h, (iy + \field + 1)
	.endm

; Sets up tier iy for texture hl. Then its position, where de = the height of its top: de - viewz + rowoffset
set_tier:
	ld	a, l
	ld	(iy + 0), a
	ld	(iy + 1), h
	or	a, h
	ret	z				; there is none
	push	de
	push	hl
	push	hl
	push	iy
	call	_R_SetTierTexture
	pop	iy
	pop	hl
	pop	bc				; texture
	pop	de
	ld	(height), de
	ld	hl, (zero)
	ld	de, (_viewz)
	or	a, a
	sbc	hl, de
	push	hl
	push	iy
	ld	iy, (side)
	ld	a, (iy + SIDE_ROWOFFSET)
	or	a, (iy + SIDE_ROWOFFSET + 1)
	jr	z, 1f
	ld	de, (iy + SIDE_ROWOFFSET)
	push	bc
	push	de
	call	_R_RowOffset
	pop	de
	pop	bc
1:	pop	iy
	ld	hl, 2
	add	hl, sp
	add	a, (hl)
	ld	(hl), a
	pop	hl
	add	hl, hl				; >> 7
	ld	(height), hl
	ld	hl, (height + 1)
	ld	(iy + MID), l
	ld	(iy + MID + 1), h
	ret

; the same with the height of the texture (number bc before translation) added to de
	.macro	add_texture_height field	; hl = that height in 1/256
	side_texture \field
	ld	de, (_textureheight)
	call	entry
	ld	(mirrored + 1), hl		; << 8, nobody reads the byte after it
	ld	hl, (mirrored)
	ld	l, 0
	.endm

	.global	_F_SetupWall
_F_SetupWall:
	push	ix
	ld	iy, 0
	add	iy, sp
	ld	a, (iy + 6)
	ld	(_wl + X), a
	ld	(first), a
	ld	a, (iy + 9)
	ld	(last), a
	inc	a
	ld	(_wl + STOPX), a
	ld	ix, (_ds_p)
	lea	hl, ix + 0
	ld	de, __s_drawsegs + MAXDRAWSEGS * DS_SIZE
	or	a, a
	sbc	hl, de
	jp	z, fail
	ld	iy, (_linedef)
	set	0, (iy + LINE_R_FLAGS + 1)	; ML_MAPPED

	ld	iy, (_curline)
	ld	(ix + DS_SEG), iy
	or	a, a
	sbc	hl, hl
	ld	l, (iy + SEG_SIDENUM)
	ld	h, (iy + SEG_SIDENUM + 1)
	push	hl
	pop	de
	add	hl, hl
	add	hl, hl
	push	hl
	pop	bc
	add	hl, hl
	add	hl, bc
	add	hl, de				; * 13
	ld	de, (__g_sides)
	add	hl, de
	ld	(side), hl

	; distance to the line
	ld	hl, (iy + SEG_ANGLE)
	ld	a, l
	ld	(_rw_normalangle), a
	ld	a, h
	ld	(_rw_normalangle + 1), a
	ld	de, (_rw_angle1)
	or	a, a
	sbc	hl, de
	ld	a, h
	add	a, 0x40
	jp	p, 1f
	ld	hl, 0x4000			; more than 90 degrees off
1:	.rept	3
	srl	h
	rr	l
	.endr
	ld	(angle), hl
	push	hl
	ld	hl, (iy + 2)
	push	hl
	ld	hl, (iy + 0)
	push	hl
	call	_R_PointToDist
	pop	de
	pop	de
	ld	a, l
	ld	(hyp), a
	ld	a, h
	ld	(hyp + 1), a
	call	_finecosineapprox
	pop	bc
	ld	bc, (hyp)
	call	multiply_sine
	ld	a, l
	ld	(_rw_distance), a
	ld	a, h
	ld	(_rw_distance + 1), a

	ld	hl, (_lastopening)
	ld	de, _openings
	or	a, a
	sbc	hl, de
	push	hl
	ld	hl, (last)
	ld	de, (first)
	or	a, a
	sbc	hl, de
	inc	hl
	add	hl, hl
	add	hl, hl
	pop	de
	add	hl, de
	ld	de, MAXOPENINGS * 2 + 1
	or	a, a
	sbc	hl, de
	jp	nc, fail

	; scale at both ends
	ld	de, (first)
	ld	(ix + DS_X1), e
	ld	(ix + DS_X1 + 1), d
	push	de
	call	_R_ScaleFromGlobalAngle
	pop	de
	ld	(ix + DS_SCALE1), hl
	ld	(ix + DS_SCALE1 + 3), 0
	ld	(ix + DS_SCALE2), hl
	ld	(ix + DS_SCALE2 + 3), 0
	ld	(_wl + SCALE), hl
	xor	a, a
	ld	(_wl + SCALE + 3), a
	ld	(rising), a
	ld	de, (last)
	ld	(ix + DS_X2), e
	ld	(ix + DS_X2 + 1), d
	ld	bc, (first)
	ex	de, hl
	or	a, a
	sbc	hl, bc
	jr	z, have_step			; 0
	ld	c, l
	push	bc
	push	de
	add	hl, bc				; any value does for the upper bytes
	ld	hl, (last)
	push	hl
	call	_R_ScaleFromGlobalAngle
	pop	de
	pop	de
	pop	bc
	ld	(ix + DS_SCALE2), hl
	or	a, a
	sbc	hl, de
	jr	c, 1f
	ld	a, 1
	ld	(rising), a
	jr	2f
1:	ex	de, hl
	or	a, a
	sbc	hl, hl
	sbc	hl, de
2:	xor	a, a				; hl / c, below 128
	ld	b, 24
1:	add	hl, hl
	rla
	cp	a, c
	jr	c, 2f
	sub	a, c
	inc	l
2:	djnz	1b
have_step:
	ld	(step), hl
	ld	a, (rising)
	or	a, a
	jr	nz, 1f
	ex	de, hl
	sbc	hl, hl
	sbc	hl, de
	sbc	a, a
	jr	2f
1:	xor	a, a
2:	ld	(ix + DS_SCALESTEP), hl
	ld	(ix + DS_SCALESTEP + 3), a
	ld	de, _wl + SCALE + 4
	ld	(target), de
	call	store_step
	ld	a, (_walldetail)
	ld	hl, first
	add	a, (hl)
	ld	hl, last
	sub	a, (hl)
	sbc	a, a				; first + lowdetail < last?
	ld	(several), a

	; heights
	xor	a, a
	ld	(_wl + MASKED), a
	ld	(_wl + TOP), a
	ld	(_wl + TOP + 1), a
	ld	(_wl + BOTTOM), a
	ld	(_wl + BOTTOM + 1), a
	ld	(ix + DS_SILHOUETTE + 1), a
	or	a, a
	sbc	hl, hl
	ld	(ix + DS_MASKED), hl
	ld	iy, (_frontsector)
	ld	hl, (iy + FLOOR)
	ld	(front_floor), hl
	ld	hl, (iy + CEILING)
	ld	(front_ceiling), hl
	world	front_floor, worldbottom

	ld	iy, (_backsector)
	lea	hl, iy + 0
	add	hl, de
	or	a, a
	sbc	hl, de
	jp	nz, two_sided

	world	front_ceiling, worldtop
	ld	iy, (_linedef)
	bit	PEGBOTTOM_BIT, (iy + LINE_FLAGS)
	ld	hl, (front_ceiling)
	jr	z, 1f
	add_texture_height SIDE_MID		; bottom of the texture at the bottom
	ld	de, (front_floor)
	add	hl, de
1:	push	hl
	side_texture SIDE_MID
	ld	de, (_texturetranslation)
	call	entry
	pop	de
	ld	iy, _wl + MIDDLE
	call	set_tier
	ld	a, 1
	ld	(_wl + MARKFLOOR), a
	ld	(_wl + MARKCEILING), a
	call	silhouette_both
	jp	have_tiers

two_sided:
	ld	hl, (iy + FLOOR)
	ld	(back_floor), hl
	ld	hl, (iy + CEILING)
	ld	(back_ceiling), hl
	xor	a, a
	ld	(_wl + MIDDLE), a
	ld	(_wl + MIDDLE + 1), a
	ld	(ix + DS_SILHOUETTE), a
	sbc	hl, hl
	ld	(ix + DS_TOPCLIP), hl
	ld	(ix + DS_BOTTOMCLIP), hl
	ld	iy, (_linedef)
	bit	RF_CLOSED_BIT, (iy + LINE_R_FLAGS)
	jr	z, 1f
	call	silhouette_both
	jp	have_silhouette
1:	compare back_floor, front_floor
	jp	p, 1f
	ex	de, hl				; the front floor is higher
	set	0, (ix + DS_SILHOUETTE)
	ld	(ix + DS_BSILHEIGHT), 0
	ld	(ix + DS_BSILHEIGHT + 1), hl
	jr	2f
1:	compare _viewz + 1, back_floor
	jp	p, 2f
	set	0, (ix + DS_SILHOUETTE)
	call	bottom_max
2:	compare front_ceiling, back_ceiling
	jp	p, 1f
	add	hl, de
	set	1, (ix + DS_SILHOUETTE)
	ld	(ix + DS_TSILHEIGHT), 0
	ld	(ix + DS_TSILHEIGHT + 1), hl
	jr	have_silhouette
1:	ld	a, (_viewz)			; back ceiling < viewz?
	neg
	ld	hl, (back_ceiling)
	ld	de, (_viewz + 1)
	sbc	hl, de
	jp	p, have_silhouette
	set	1, (ix + DS_SILHOUETTE)
	call	top_min
have_silhouette:

	; mark the floor and ceiling if they are not the same behind the line
	compare	back_ceiling, front_floor	; closed door?
	jp	m, 1f
	jr	z, 1f
	compare	back_floor, front_ceiling
	jp	p, 1f
	xor	a, a
	jr	2f
1:	ld	a, 1
2:	ld	(_wl + MARKFLOOR), a
	ld	(_wl + MARKCEILING), a
	push	ix
	ld	ix, (_backsector)
	ld	iy, (_frontsector)
	ld	hl, (_skyflatnum)
	ld	de, (iy + CEILINGPIC)
	or	a, a
	sbc.s	hl, de
	jr	nz, 1f
	ld	hl, (ix + CEILINGPIC)
	or	a, a
	sbc.s	hl, de
	jr	nz, 1f
	ld	hl, (back_ceiling)		; allows height changes in outdoor areas
	ld	(front_ceiling), hl
1:	or	a, a
	jr	nz, marked
	ld	hl, (iy + LIGHT)
	ld	de, (ix + LIGHT)
	sbc.s	hl, de
	jr	nz, mark_both
	ld	hl, (iy + FLOORPIC)
	ld	de, (ix + FLOORPIC)
	or	a, a
	sbc.s	hl, de
	jr	nz, 1f
	compare	front_floor, back_floor
	jr	z, 2f
1:	ld	a, 1
	ld	(_wl + MARKFLOOR), a
2:	ld	hl, (iy + CEILINGPIC)
	ld	de, (ix + CEILINGPIC)
	or	a, a
	sbc.s	hl, de
	jr	nz, 1f
	compare front_ceiling, back_ceiling
	jr	z, marked
1:	ld	a, 1
	jr	2f
mark_both:
	ld	a, 1
	ld	(_wl + MARKFLOOR), a
2:	ld	(_wl + MARKCEILING), a
marked:
	pop	ix
	world	front_ceiling, worldtop

	compare	back_ceiling, front_ceiling
	jp	p, no_top
	ld	iy, (_linedef)
	bit	PEGTOP_BIT, (iy + LINE_FLAGS)
	ld	hl, (front_ceiling)
	jr	nz, 1f
	add_texture_height SIDE_TOP
	ld	de, (back_ceiling)
	add	hl, de
1:	push	hl
	side_texture SIDE_TOP
	ld	de, (_texturetranslation)
	call	entry
	pop	de
	ld	iy, _wl + TOP
	call	set_tier
	ld	hl, (_wl + TOP)
	ld	a, h
	or	a, l
	jr	z, no_top
	world	back_ceiling, worldhigh
	project	worldhigh, PIXHIGH
no_top:
	compare	front_floor, back_floor
	jp	p, no_bottom
	ld	iy, (_linedef)
	bit	PEGBOTTOM_BIT, (iy + LINE_FLAGS)
	ld	hl, (front_ceiling)
	jr	nz, 1f
	ld	hl, (back_floor)
1:	push	hl
	side_texture SIDE_BOTTOM
	ld	de, (_texturetranslation)
	call	entry
	pop	de
	ld	iy, _wl + BOTTOM
	call	set_tier
	ld	hl, (_wl + BOTTOM)
	ld	a, h
	or	a, l
	jr	z, no_bottom
	world	back_floor, worldlow
	project	worldlow, PIXLOW
no_bottom:
	ld	iy, (side)
	ld	a, (iy + SIDE_MID)
	or	a, (iy + SIDE_MID + 1)
	jr	z, have_tiers
	ld	a, 1
	ld	(_wl + MASKED), a
	ld	hl, (_lastopening)
	ld	de, (first)
	or	a, a
	sbc	hl, de
	sbc	hl, de
	ld	(ix + DS_MASKED), hl
	ld	(_wl + MASKEDCOLUMNS), hl
	ld	de, (last)
	add	hl, de
	add	hl, de
	inc	hl
	inc	hl
	ld	(_lastopening), hl

have_tiers:
	project	worldtop, TOPFRAC
	project	worldbottom, BOTTOMFRAC

	; texture column at the center
	ld	hl, (_wl + MIDDLE)
	ld	de, (_wl + TOP)
	ld	bc, (_wl + BOTTOM)
	ld	a, (_wl + MASKED)
	or	a, h
	or	a, l
	or	a, d
	or	a, e
	or	a, b
	or	a, c
	jr	z, 1f
	ld	hl, (angle)
	push	hl
	call	_finesineapprox
	pop	bc
	ld	a, e				; times -1
	cpl
	ld	c, a
	ex	de, hl
	or	a, a
	sbc	hl, hl
	sbc	hl, de
	ld	e, c
	ld	bc, (hyp)
	call	multiply_sine
	ld	iy, (side)
	ld	de, (iy + SIDE_TEXTUREOFFSET)
	add	hl, de
	ld	iy, (_curline)
	ld	de, (iy + SEG_OFFSET)
	add	hl, de
	ld	a, l
	ld	(_rw_offset), a
	ld	a, h
	ld	(_rw_offset + 1), a
	ld	hl, (_viewangle16)
	ld	de, 0x4000
	add	hl, de
	ld	de, (_rw_normalangle)
	or	a, a
	sbc	hl, de
	ld	a, l
	ld	(_rw_centerangle), a
	ld	a, h
	ld	(_rw_centerangle + 1), a
1:
	; planes that are on the wrong side of the view have color -1
	ld	hl, (_floorplane_color)
	ld	a, l
	ld	(_wl + FLOORCOLOR), a
	and	a, h
	inc	a
	jr	nz, 1f
	ld	(_wl + MARKFLOOR), a
1:	ld	hl, (_ceilingplane_color)
	ld	a, l
	ld	(_wl + CEILINGCOLOR), a
	ld	a, h
	ld	(_wl + CEILINGCOLOR + 1), a
	and	a, l
	inc	a
	jr	nz, 1f
	ld	(_wl + MARKCEILING), a
1:
	ld	iy, (_frontsector)
	ld	hl, (iy + LIGHT)
	push	hl
	call	_R_LoadColorMap
	pop	de
	ld	(_wl + COLORMAP), hl
	ld	hl, (first)
	push	hl
	call	_I_ColumnAddress
	ld	(_wl + DEST), hl
	pop	hl
	add	hl, hl
	ld	de, _clips + 120
	add	hl, de
	ld	(_wl + CLIPS), hl
	ld	a, (_walldetail)
	ld	(_wl + LOW), a
	xor	a, a
	ld	(_wl + DIDSOLID), a
	sbc	hl, hl
	ld	(_wl + COLUMN), hl
	ld	(_lastpatch), hl
	dec	hl
	ld	(_lastcomposed + 2), hl
	ld	a, 1
	pop	ix
	ret
fail:
	xor	a, a
	pop	ix
	ret

silhouette_both:
	ld	(ix + DS_SILHOUETTE), 3
	ld	hl, _screenheightarray
	ld	(ix + DS_TOPCLIP), hl
	ld	hl, _negonearray
	ld	(ix + DS_BOTTOMCLIP), hl
	call	top_min
bottom_max:
	or	a, a
	sbc	hl, hl
	dec	hl
	ld	(ix + DS_BSILHEIGHT), hl
	ld	(ix + DS_BSILHEIGHT + 3), 0x7f
	ret
top_min:
	or	a, a
	sbc	hl, hl
	ld	(ix + DS_TSILHEIGHT), hl
	ld	(ix + DS_TSILHEIGHT + 3), 0x80
	ret


; void F_FinishWall(void): saves what sprites need to know about the wall
	.global	_F_FinishWall
	.macro	save_clips from, to
	ld	hl, (first)
	add	hl, hl
	push	hl
	ld	de, _clips + \from
	add	hl, de
	push	hl
	ld	hl, (last)
	ld	de, (first)
	or	a, a
	sbc	hl, de
	inc	hl
	add	hl, hl
	push	hl
	pop	bc
	ld	de, (_lastopening)
	pop	hl
	ldir
	pop	bc
	ld	hl, (_lastopening)
	ld	(_lastopening), de
	or	a, a
	sbc	hl, bc
	ld	(ix + \to), hl
	.endm

_F_FinishWall:
	push	ix
	ld	ix, (_ds_p)
	ld	a, (_wl + DIDSOLID)
	or	a, a
	jr	z, 1f
	ld	iy, (_backsector)
	lea	hl, iy + 0
	add	hl, de
	or	a, a
	sbc	hl, de
	jr	z, 1f
	bit	0, (ix + DS_SILHOUETTE)		; if a column was made solid, all clipping has to be saved
	jr	nz, 2f
	set	0, (ix + DS_SILHOUETTE)
	ld	(ix + DS_BSILHEIGHT), 0
	ld	hl, (iy + FLOOR)
	ld	(ix + DS_BSILHEIGHT + 1), hl
2:	bit	1, (ix + DS_SILHOUETTE)
	jr	nz, 1f
	set	1, (ix + DS_SILHOUETTE)
	ld	(ix + DS_TSILHEIGHT), 0
	ld	hl, (iy + CEILING)
	ld	(ix + DS_TSILHEIGHT + 1), hl
1:
	ld	a, (_wl + MASKED)
	add	a, a
	or	a, (ix + DS_SILHOUETTE)
	bit	1, a
	jr	z, 1f
	ld	hl, (ix + DS_TOPCLIP)
	add	hl, de
	or	a, a
	sbc	hl, de
	jr	nz, 1f
	save_clips 240, DS_TOPCLIP
1:	ld	a, (_wl + MASKED)
	or	a, (ix + DS_SILHOUETTE)
	rra
	jr	nc, 1f
	ld	hl, (ix + DS_BOTTOMCLIP)
	add	hl, de
	or	a, a
	sbc	hl, de
	jr	nz, 1f
	save_clips 0, DS_BOTTOMCLIP
1:	ld	a, (_wl + MASKED)
	or	a, a
	jr	z, 1f
	bit	1, (ix + DS_SILHOUETTE)
	call	z, top_min
	bit	0, (ix + DS_SILHOUETTE)
	call	z, bottom_max
	ld	(ix + DS_SILHOUETTE), 3
1:	lea	ix, ix + DS_SIZE
	ld	(_ds_p), ix
	pop	ix
	ret

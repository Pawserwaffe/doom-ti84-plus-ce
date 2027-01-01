; What the renderer needs to know about a leaf of the level tree and the lines around it, and how light
; they are. Runs from flash. The layouts are asserted in r_draw.c.
	.assume	adl=1

	.equ	FLOOR, 1			; sector_t: height / 256. Heights never have more than that
	.equ	CEILING, 5
	.equ	VALIDCOUNT, 19
	.equ	THINGS, 21
	.equ	FLOORPIC, 38
	.equ	CEILINGPIC, 40
	.equ	LIGHT, 42
	.equ	SIDE_TOP, 7
	.equ	SIDE_BOTTOM, 9
	.equ	SIDE_MID, 11
	.equ	LINE_FLAGS, 26
	.equ	TWOSIDED_BIT, 2			; ML_TWOSIDED
	.equ	LINE_R_VALIDCOUNT, 30
	.equ	LINE_R_FLAGS, 32
	.equ	RF_IGNORE, 8
	.equ	RF_CLOSED, 16
	.equ	SEG_SIDENUM, 12

	.section .text._R_LoadColorMap, "ax", @progbits
; const uint8_t *R_LoadColorMap(int16_t lightlevel)
	.global	_R_LoadColorMap
_R_LoadColorMap:
	ld	hl, 3
	add	hl, sp
	ld	bc, (hl)
	ld	iy, (_curline)
	lea	hl, iy + 0
	add	hl, de
	or	a, a
	sbc	hl, de
	jr	z, colormap
	ld	hl, (iy + 2)			; walls along an axis get their own light
	ld	de, (iy + 6)
	or	a, a
	sbc.s	hl, de
	jr	nz, 1f
	ld	hl, -16
	jr	2f
1:	ld	hl, (iy + 0)
	ld	de, (iy + 4)
	or	a, a
	sbc.s	hl, de
	jr	nz, colormap
	ld	hl, 16
2:	add	hl, bc
	push	hl
	pop	bc
colormap:				; hl = the colormap for light level bc
	ld	hl, (_fixedcolormap)
	add	hl, de
	or	a, a
	sbc	hl, de
	ret	nz
	ld	hl, (_extralight)
	ld	de, (__g_gamma)
	add	hl, de
	add	hl, hl
	add	hl, hl
	add	hl, hl
	add	hl, hl
	add	hl, bc
	ex	de, hl
	ld	hl, 160
	or	a, a
	sbc.s	hl, de
	jp	p, 1f
	ld	hl, 0				; brighter than that is not possible
1:	ld	a, h
	or	a, a
	jr	nz, 1f
	ld	a, l
	cp	a, 124
	jr	c, 2f
1:	ld	a, 124
2:	rrca
	rrca
	and	a, 31
	ld	hl, _fullcolormap
	ld	de, 0
	ld	d, a
	add	hl, de
	ret


; uint8_t R_StartLeaf(uint16_t num): sets frontsector, leaf_line and the colors of floor and ceiling, and adds
; the things of the sector. Returns the number of lines
	.section .text._R_StartLeaf, "ax", @progbits
	.global	_R_StartLeaf
	.macro	flat_color pic			; hl = color of a floor or ceiling
	ld	hl, (ix + \pic)
	ld	de, 0
	ld	d, h
	ld	e, l
	ld	a, l
	cp	a, -3
	jr	nz, 1f
	ld	a, h
	inc	a
	jr	nz, 1f
	ld	a, (_nukage)
	ld	d, 0
	ld	e, a
1:	ld	hl, (colors)
	add	hl, de
	ld	a, (hl)
	ld	hl, 0
	ld	l, a
	.endm
	.macro	store16 to
	ld	a, l
	ld	(\to), a
	ld	a, h
	ld	(\to + 1), a
	.endm

_R_StartLeaf:
	ld	hl, 3
	add	hl, sp
	ld	de, 0
	ld	e, (hl)
	inc	hl
	ld	d, (hl)
	push	ix
	or	a, a
	sbc	hl, hl
	sbc	hl, de
	ex	de, hl
	add	hl, hl
	add	hl, hl
	add	hl, hl
	add	hl, de				; * 7
	ld	de, (__g_subsectors)
	add	hl, de
	push	hl
	pop	iy
	push	iy
	ld	ix, (iy + 0)
	ld	(_frontsector), ix
	ld	hl, 0
	ld	l, (iy + 5)
	ld	h, (iy + 6)
	add	hl, hl
	push	hl
	pop	de
	add	hl, hl
	add	hl, hl
	add	hl, hl
	add	hl, de				; * 18
	ld	de, (__g_segs)
	add	hl, de
	ld	(_leaf_line), hl

	ld	bc, (ix + LIGHT)
	call	colormap
	ld	(colors), hl
	ld	a, (_viewz)			; floor < viewz?
	neg
	ld	hl, (ix + FLOOR)
	ld	de, (_viewz + 1)
	sbc	hl, de
	ld	hl, -1
	jp	p, 2f
	flat_color FLOORPIC
2:	store16	_floorplane_color

	ld	hl, (ix + CEILINGPIC)
	ld	de, (_skyflatnum)
	or	a, a
	sbc.s	hl, de
	jr	nz, 1f
	call	_R_LoadSkyPatch
	ld	hl, -2
	jr	2f
1:	ld	hl, (_viewz + 1)		; ceiling > viewz?
	ld	de, (ix + CEILING)
	or	a, a
	sbc	hl, de
	ld	hl, -1
	jp	p, 2f
	flat_color CEILINGPIC
2:	store16	_ceilingplane_color

	; a sector may have been split into several leaves
	ld	hl, (ix + VALIDCOUNT)
	ld	de, (_validcount)
	or	a, a
	sbc.s	hl, de
	jr	z, 1f
	ld	(ix + VALIDCOUNT), e
	ld	(ix + VALIDCOUNT + 1), d
	ld	hl, (ix + THINGS)
	add	hl, de
	or	a, a
	sbc	hl, de
	jr	z, 1f
	ld	de, (colors)
	push	de
	push	hl
	call	_R_AddThings
	pop	hl
	pop	de
1:	pop	iy
	ld	a, (iy + 3)
	pop	ix
	ret

	.section .bss._leaf_work, "aw", @nobits
colors:	.space	3


; void R_RecalcLineFlags(void): is linedef closed, or can it be ignored? Seen from frontsector along curline
	.section .text._R_RecalcLineFlags, "ax", @progbits
	.global	_R_RecalcLineFlags
	.macro	compare a_, b_			; flags of a - b
	ld	hl, \a_
	ld	de, \b_
	or	a, a
	sbc	hl, de
	.endm
	.macro	compare16 offset
	ld	hl, (ix + \offset)
	ld	de, (iy + \offset)
	or	a, a
	sbc.s	hl, de
	.endm

_R_RecalcLineFlags:
	push	ix
	ld	ix, (_backsector)
	ld	iy, (_linedef)
	ld	hl, (__g_gametic)
	ld	(iy + LINE_R_VALIDCOUNT), l
	ld	(iy + LINE_R_VALIDCOUNT + 1), h
	bit	TWOSIDED_BIT, (iy + LINE_FLAGS)
	ld	iy, (_frontsector)
	jp	z, closed
	compare	(iy + FLOOR), (ix + CEILING)
	jp	p, closed
	compare	(ix + FLOOR), (iy + CEILING)
	jp	p, closed
	compare	(ix + FLOOR), (ix + CEILING)
	jp	m, not_closed

	; closed by the back sector, unless it is a transparent door or lift, or the sky
	call	side
	compare	(ix + CEILING), (iy + CEILING)
	jp	p, 1f
	push	iy
	ld	iy, (linesside)
	ld	a, (iy + SIDE_TOP)
	or	a, (iy + SIDE_TOP + 1)
	pop	iy
	jr	z, not_closed
1:	compare	(iy + FLOOR), (ix + FLOOR)
	jp	p, 1f
	push	iy
	ld	iy, (linesside)
	ld	a, (iy + SIDE_BOTTOM)
	or	a, (iy + SIDE_BOTTOM + 1)
	pop	iy
	jr	z, not_closed
1:	ld	hl, (_skyflatnum)
	ld	de, (ix + CEILINGPIC)
	or	a, a
	sbc.s	hl, de
	jr	nz, closed
	ld	hl, (_skyflatnum)
	ld	de, (iy + CEILINGPIC)
	or	a, a
	sbc.s	hl, de
	jr	nz, closed

not_closed:				; the same on both sides? That is used for triggers
	compare	(ix + FLOOR), (iy + FLOOR)
	jr	nz, normal
	compare	(ix + CEILING), (iy + CEILING)
	jr	nz, normal
	compare16 FLOORPIC
	jr	nz, normal
	compare16 CEILINGPIC
	jr	nz, normal
	compare16 LIGHT
	jr	nz, normal
	call	side
	ld	iy, (linesside)
	ld	a, (iy + SIDE_MID)
	or	a, (iy + SIDE_MID + 1)
	jr	nz, normal
	ld	a, RF_IGNORE
	jr	1f
closed:
	ld	a, RF_CLOSED
	jr	1f
normal:
	xor	a, a
1:	ld	iy, (_linedef)
	ld	(iy + LINE_R_FLAGS), a
	ld	a, (iy + LINE_R_FLAGS + 1)
	and	a, 1				; ML_MAPPED
	ld	(iy + LINE_R_FLAGS + 1), a
	pop	ix
	ret

side:					; linesside = the side of curline
	push	iy
	ld	iy, (_curline)
	ld	hl, 0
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
	ld	(linesside), hl
	pop	iy
	ret

	.section .bss._side_work, "aw", @nobits
linesside: .space 3

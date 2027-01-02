; void R_WallLoop(void): draws the columns of one wall, with its floor and ceiling, as described by wl.
; This is the loop of Doom's R_RenderSegLoop.
;
; Rows are kept as row + 1 in a byte. Rows above the screen become 0, and rows far below it 200;
; nothing visible depends on how far off they are.
; In the loop: b = yl, c = yh, d = ceilingclip, e = floorclip, ix = wl.
	.assume	adl=1
	.section .text._R_WallLoop, "ax", @progbits
	.global	_R_WallLoop

	.equ	VIEWWIDTH, 120
	.equ	VIEWHEIGHT, 128
	.equ	PITCH, 240

; wall_t, checked in r_draw.c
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
	.equ	HAVECOLUMN, 47
	.equ	FRACSTEP, 48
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
	.equ	TEXTURE, 0
	.equ	PATCH, 5
	.equ	WIDTHMASK, 8
	.equ	MID, 10
	.equ	LASTCOLUMN, 12
	.equ	SOURCE, 15

	.macro	clamp_row		; a = hl as a row, see above
	ld	a, h
	or	a, a
	ld	a, l
	jr	nz, 1f
	cp	a, 199
	jr	c, 2f
	ld	a, 199
2:	inc	a
	jr	3f
1:	ld	a, h
	rlca
	sbc	a, a
	cpl
	and	a, 200
3:
	.endm

	.macro	row_above reg		; a = max(reg - 1, 0)
	ld	a, \reg
	sub	a, 1
	adc	a, 0
	.endm

	.macro	ceil_row field		; hl = (field + 65535) >> 16
	ld	hl, (ix + \field + 2)
	ld	a, (ix + \field)
	or	a, (ix + \field + 1)
	jr	z, 1f
	inc	hl
1:
	.endm

	.macro	advance field		; field += the step that follows it
	ld	hl, (ix + \field)
	ld	de, (ix + \field + 4)
	add	hl, de
	ld	(ix + \field), hl
	ld	a, (ix + \field + 3)
	adc	a, (ix + \field + 7)
	ld	(ix + \field + 3), a
	.endm

	.macro	draw_with function	; draws b pixels from row c, frac = hl
	ld	a, c
	ld	c, b
	push	bc
	ld	de, (ix + FRACSTEP)
	push	de
	push	hl
	ld	hl, (iy + SOURCE)
	push	hl
	ld	hl, (ix + COLORMAP)
	push	hl
	or	a, a
	sbc	hl, hl
	ld	h, PITCH
	ld	l, a
	mlt	hl
	ld	de, (ix + DEST)
	add	hl, de
	push	hl
	call	\function
	ld	hl, 18
	add	hl, sp
	ld	sp, hl
	ret
	.endm

_R_WallLoop:
	ld	a, (_lowdetail)
	ld	hl, _walldetail
	cp	a, (hl)
	jr	z, 1f
	ld	hl, _F_DrawSimple
	ld	(_wall_drawer), hl
	ld	hl, _F_DrawFlatWide
	ld	(_flat_drawer), hl
	call	1f
	ld	hl, _F_DrawWall			; sprites are always drawn in full
	ld	(_wall_drawer), hl
	ld	hl, _F_DrawFlat
	ld	(_flat_drawer), hl
	ret
1:
	push	ix
	ld	ix, _wl

next_column:
	ld	iy, (ix + CLIPS)
	ld	(ix + HAVECOLUMN), 0
	ld	d, (iy + VIEWWIDTH)
	inc	d
	ld	e, (iy - VIEWWIDTH)
	inc	e
	ceil_row TOPFRAC
	clamp_row
	ld	b, a
	ld	a, d
	cp	a, b
	jr	c, 1f
	ld	b, a
	inc	b			; no space above the wall
1:	ld	hl, (ix + BOTTOMFRAC + 2)
	clamp_row
	ld	c, a

	ld	a, (ix + MARKCEILING)
	or	a, a
	jr	z, no_ceiling
	ld	a, b
	dec	a
	cp	a, e
	jr	c, 1f
	row_above e
1:	ld	h, a
	sub	a, d
	jr	c, ceiling_done
	jr	z, ceiling_done
	push	bc
	push	hl
	push	de
	ld	l, a
	bit	7, (ix + CEILINGCOLOR + 1)
	jr	nz, sky
	ld	c, (ix + CEILINGCOLOR)
	call	draw_flat
	jr	ceiling_drawn
sky:
	push	hl
	ld	e, d
	push	de
	call	_R_WallSky
	pop	de
	pop	hl
ceiling_drawn:
	pop	de
	pop	hl
	pop	bc
ceiling_done:
	ld	d, h
no_ceiling:

	row_above e
	cp	a, c
	jr	nc, 1f
	ld	c, a
1:	ld	l, a
	ld	a, (ix + MARKFLOOR)
	or	a, a
	jr	z, no_floor
	ld	a, c
	cp	a, d
	jr	nc, 1f
	ld	a, d
1:	ld	e, a
	inc	e
	ld	h, a
	ld	a, l
	sub	a, h
	jr	c, no_floor
	jr	z, no_floor
	push	bc
	push	de
	ld	d, h
	ld	l, a
	ld	c, (ix + FLOORCOLOR)
	call	draw_flat
	pop	de
	pop	bc
no_floor:

	ld	a, (ix + MIDDLE + TEXTURE)
	or	a, (ix + MIDDLE + TEXTURE + 1)
	jr	z, two_sided
	ld	a, c
	sub	a, b
	jr	c, 1f
	inc	a
	ld	d, b
	dec	d
	lea	iy, ix + MIDDLE
	call	draw_tier
1:	ld	de, ((VIEWHEIGHT + 1) << 8) | 0
	jp	column_done

two_sided:
	ld	a, (ix + MASKED)
	or	a, a
	jr	z, not_masked
	push	bc
	push	de
	call	get_column
	ld	hl, (ix + MASKEDCOLUMNS)
	ld	de, 0
	ld	e, (ix + X)
	add	hl, de
	add	hl, de
	ld	de, (ix + COLUMN)
	ld	(hl), e
	inc	hl
	ld	(hl), d
	ld	a, (ix + LOW)
	or	a, a
	jr	z, 1f
	inc	hl				; simple walls: these are drawn in full later
	ld	(hl), e
	inc	hl
	ld	(hl), d
1:	pop	de
	pop	bc
not_masked:

	ld	a, (ix + TOP + TEXTURE)
	or	a, (ix + TOP + TEXTURE + 1)
	jr	z, no_top
	ld	hl, (ix + PIXHIGH + 2)
	push	hl
	push	de
	advance	PIXHIGH
	pop	de
	pop	hl
	clamp_row
	cp	a, e
	jr	c, 1f
	row_above e
1:	cp	a, b
	jr	c, top_empty
	push	af
	push	bc
	push	de
	sub	a, b
	inc	a
	ld	d, b
	dec	d
	lea	iy, ix + TOP
	call	draw_tier
	pop	de
	pop	bc
	pop	af
	ld	d, a
	jr	top_done
no_top:
	ld	a, (ix + MARKCEILING)
	or	a, a
	jr	z, top_done
top_empty:
	ld	d, b
	dec	d
top_done:

	ld	a, (ix + BOTTOM + TEXTURE)
	or	a, (ix + BOTTOM + TEXTURE + 1)
	jr	z, no_bottom
	ceil_row PIXLOW
	push	hl
	push	de
	advance	PIXLOW
	pop	de
	pop	hl
	clamp_row
	ld	h, a
	ld	a, d
	cp	a, h
	jr	c, 1f
	ld	h, a
	inc	h			; no space above it
1:	ld	a, c
	sub	a, h
	jr	c, bottom_empty
	inc	a
	push	hl
	push	de
	ld	d, h
	dec	d
	lea	iy, ix + BOTTOM
	call	draw_tier
	pop	de
	pop	hl
	ld	e, h
	jr	bottom_done
no_bottom:
	ld	a, (ix + MARKFLOOR)
	or	a, a
	jr	z, bottom_done
bottom_empty:
	ld	e, c
	inc	e
bottom_done:

	; if this column is completely blocked now, R_ClipWallSegment has to know
	ld	a, (ix + MARKCEILING)
	or	a, (ix + MARKFLOOR)
	jr	z, column_done
	ld	a, d
	inc	a
	cp	a, e
	jr	c, column_done
	ld	hl, _solidcol
	ld	bc, 0
	ld	c, (ix + X)
	add	hl, bc
	ld	(hl), 1
	ld	(ix + DIDSOLID), 1
	ld	b, (ix + LOW)
	inc	b
	jr	2f
1:	inc	hl
	ld	(hl), 1
2:	djnz	1b

column_done:
	ld	iy, (ix + CLIPS)
	or	a, a
	sbc	hl, hl
	ld	l, e
	dec	hl
	ld	(iy - VIEWWIDTH), l
	ld	(iy - VIEWWIDTH + 1), h
	ex	de, hl			; de = floorclip, h = ceilingclip + 1
	ld	a, h
	or	a, a
	sbc	hl, hl
	ld	l, a
	dec	hl
	ld	(iy + VIEWWIDTH), l
	ld	(iy + VIEWWIDTH + 1), h
	ld	b, (ix + LOW)
	inc	b
	jr	2f
1:	lea	iy, iy + 2		; the columns that will be covered by this one
	ld	(iy - VIEWWIDTH), e
	ld	(iy - VIEWWIDTH + 1), d
	ld	(iy + VIEWWIDTH), l
	ld	(iy + VIEWWIDTH + 1), h
	inc	(ix + X)
2:	djnz	1b
	lea	iy, iy + 2
	ld	(ix + CLIPS), iy
	ld	de, 0
	ld	e, (ix + LOW)
	inc	e
	sla	e
	ld	hl, (ix + DEST)
	add	hl, de
	ld	(ix + DEST), hl
	advance	SCALE
	advance	TOPFRAC
	advance	BOTTOMFRAC
	ld	a, (ix + X)
	inc	a
	ld	(ix + X), a
	cp	a, (ix + STOPX)
	jp	c, next_column
	pop	ix
	ret


draw_flat:				; draws l pixels of color c from row d
	ld	a, l
	or	a, a
	sbc	hl, hl
	ld	h, PITCH
	ld	l, d
	mlt	hl
	ld	de, (ix + DEST)
	add	hl, de
	ld	e, a
	push	de
	push	bc
	push	hl
	call	1f
	pop	hl
	pop	bc
	pop	de
	ret
1:	ld	hl, (_flat_drawer)
	jp	(hl)


get_column:				; texture column and vertical step
	ld	a, (ix + X)
	call	_R_TextureColumn
	ld	(ix + COLUMN), l
	ld	(ix + COLUMN + 1), h
	ld	de, (ix + SCALE + 3)
	push	de
	ld	hl, (ix + SCALE)
	push	hl
	call	_F_FracStep
	pop	de
	pop	de
	ld	(ix + FRACSTEP), l
	ld	(ix + FRACSTEP + 1), h
	ld	(ix + HAVECOLUMN), 1
	ret


draw_tier:				; draws a pixels of tier iy from row d, keeps bc
	push	bc
	call	1f
	pop	bc
	ret
1:	ld	b, a
	ld	c, d
	ld	a, (ix + HAVECOLUMN)
	or	a, a
	jr	nz, 1f
	push	bc
	push	iy
	call	get_column
	pop	iy
	pop	bc
1:	ld	hl, (iy + LASTCOLUMN)
	ld	de, (ix + COLUMN)
	or	a, a
	sbc	hl, de
	jp	z, have_source		; close walls show each column several times
	ld	(iy + LASTCOLUMN), de
	ld	hl, (iy + PATCH)
	add	hl, de
	or	a, a
	sbc	hl, de
	jp	z, not_simple
	ld	a, e
	and	a, (iy + WIDTHMASK)
	ld	e, a
	ld	a, d
	and	a, (iy + WIDTHMASK + 1)
	ld	d, a
	srl	d			; columnofs[column / 4]
	rr	e
	res	0, e
	ld	hl, (iy + PATCH)	; patch + 2
	add	hl, de
	ld	de, 6
	add	hl, de
	ld	e, (hl)
	inc	hl
	ld	d, (hl)
	ld	hl, (iy + PATCH)
	add	hl, de
	jp	new_source
not_simple:
	push	bc
	ld	hl, (iy + TEXTURE + 2)		; in the same patch as the last column?
	ld	bc, (_lastpatch)
	or	a, a
	sbc	hl, bc
	jr	nz, 1f
	ld	a, e
	and	a, (iy + WIDTHMASK)
	ld	l, a
	ld	a, d
	and	a, (iy + WIDTHMASK + 1)
	ld	h, a
	ld	bc, (_lastpatch + 3)
	or	a, a
	sbc.s	hl, bc
	ld	de, 0
	ld	d, h
	ld	e, l
	ld	hl, (_lastpatch + 5)
	or	a, a
	sbc.s	hl, de
	jr	c, 1f
	jr	z, 1f
	ex	de, hl
	srl	h			; columnofs[column / 4]
	rr	l
	res	0, l
	ld	de, (_lastpatch + 7)
	add	hl, de
	ld	bc, 8				; columnofs
	add	hl, bc
	ld	c, (hl)
	inc	hl
	ld	b, (hl)
	ex	de, hl
	add	hl, bc
	inc	hl
	inc	hl
	pop	bc
	jr	new_source
1:	ld	hl, (iy + TEXTURE + 2)
	ld	bc, 6				; overlapped: made of patches drawn over each other. Still in the cache?
	add	hl, bc
	ld	a, (hl)
	or	a, a
	jr	z, 1f
	ld	a, (ix + COLUMN)
	and	a, 0xfc
	and	a, (iy + WIDTHMASK)
	ld	e, a
	ld	a, (ix + COLUMN + 1)
	and	a, (iy + WIDTHMASK + 1)
	ld	d, a
	ld	b, a
	ld	a, e
	srl	b
	rra
	srl	b
	rra
	ld	b, (iy + TEXTURE)
	ld	c, 71
	mlt	bc
	xor	a, c
	and	a, 127
	ld	bc, 0
	ld	c, a				; where FindColumnCacheItem looks first
	ld	hl, _columnCacheEntries
	add	hl, bc
	add	hl, bc
	ld	a, (hl)
	cp	a, e
	jr	nz, 1f
	inc	hl
	ld	a, d
	or	a, (iy + TEXTURE)
	cp	a, (hl)
	jr	nz, 1f
	ld	b, 128
	mlt	bc
	ld	hl, _columnCache
	add	hl, bc
	pop	bc
	jr	new_source
1:	push	iy
	call	_R_TierSource
	pop	iy
	pop	bc
new_source:
	ld	(iy + SOURCE), hl
	.global	_F_DrawPart			; for ce/things.s: draws b pixels from row c, with the values above
have_source:
_F_DrawPart:

	; frac = mid + (row - VIEWHEIGHT / 2) * step
	ld	a, c
	sub	a, VIEWHEIGHT / 2
	ld	h, a
	ld	l, (ix + FRACSTEP)
	mlt	hl
	ld	d, a
	ld	e, (ix + FRACSTEP + 1)
	mlt	de
	ld	a, h
	jr	nc, 1f
	sub	a, (ix + FRACSTEP)	; the row was negative
1:	add	a, e
	ld	h, a
	ld	de, (iy + MID)
	add	hl, de

	; F_DrawWall needs frac + (count - 1) * step <= 65535 and (step & 511) != 511
	ld	d, b
	dec	d
	ld	e, (ix + FRACSTEP)
	mlt	de
	ld	a, l
	add	a, e
	ld	a, h
	adc	a, d
	jr	c, repeats
	ld	d, b
	dec	d
	ld	e, (ix + FRACSTEP + 1)
	mlt	de
	add	a, e
	jr	c, repeats
	ld	a, d
	or	a, a
	jr	nz, repeats
	ld	a, (ix + FRACSTEP)
	inc	a
	jr	nz, 1f
	bit	0, (ix + FRACSTEP + 1)
	jr	nz, repeats
1:	draw_with draw_now
draw_now:
	ld	hl, (_wall_drawer)
	jp	(hl)
	.section .data._wall_drawer, "aw", @progbits
	.global	_wall_drawer
_wall_drawer:
	.d24	_F_DrawWall			; or F_DrawSimple
_flat_drawer:
	.d24	_F_DrawFlat			; or F_DrawFlatWide
	.section .text._R_WallLoop, "ax", @progbits
repeats:
	draw_with _R_DrawColumnParts


	.section .bss._unpack_colors, "aw", @nobits
	.balign	256
unpack_colors:	.space	16

	.section .text._F_Unpack, "ax", @progbits
; void F_Unpack(uint8_t *dest, const uint8_t *src, const uint8_t *colors, uint8_t skip, uint8_t count)
; Writes count (1-128) pixels from src, which has 2 in each byte, after the first skip ones.
	.global	_F_Unpack
_F_Unpack:
	ld	iy, 0
	add	iy, sp
	ld	hl, (iy + 9)
	ld	de, unpack_colors
	ld	bc, 16
	ldir
	ld	hl, (iy + 6)
	ld	a, (iy + 12)
	ld	c, a				; bc was 0
	srl	c
	add	hl, bc
	ld	de, (iy + 3)
	ld	bc, unpack_colors
	rra
	ld	a, (iy + 15)
	jr	nc, 1f
	push	af				; starts with the second one of a byte
	ld	a, (hl)
	inc	hl
	and	a, 15
	ld	c, a
	ld	a, (bc)
	ld	(de), a
	inc	de
	pop	af
	dec	a
	ret	z
1:	srl	a
	push	af				; carry: one more at the end
	jr	z, 3f
	ld	iyl, a
2:	ld	a, (hl)
	rrca
	rrca
	rrca
	rrca
	and	a, 15
	ld	c, a
	ld	a, (bc)
	ld	(de), a
	inc	de
	ld	a, (hl)
	inc	hl
	and	a, 15
	ld	c, a
	ld	a, (bc)
	ld	(de), a
	inc	de
	dec	iyl
	jr	nz, 2b
3:	pop	af
	ret	nc
	ld	a, (hl)
	rrca
	rrca
	rrca
	rrca
	and	a, 15
	ld	c, a
	ld	a, (bc)
	ld	(de), a
	ret

; Finds, clips and draws the sprites. Runs from flash. The layouts are asserted in r_draw.c.
	.assume	adl=1

	.equ	VIEWHEIGHT, 128
; mobj_t
	.equ	THING_X, 9
	.equ	THING_Y, 13
	.equ	THING_Z, 17
	.equ	THING_NEXT, 21
	.equ	THING_ANGLE, 27
	.equ	THING_SPRITE, 31
	.equ	THING_FRAME, 34
	.equ	THING_FLAGS, 87
	.equ	SHADOW_BIT, 2			; MF_SHADOW, in the third byte
; spriteframe_t
	.equ	FRAME_FLIPMASK, 16
	.equ	FRAME_ROTATE, 17
	.equ	FRAME_SIZE, 20
; patch_t
	.equ	PATCH_WIDTH, 0
	.equ	PATCH_LEFTOFFSET, 4
	.equ	PATCH_TOPOFFSET, 6
	.equ	PATCH_COLUMNOFS, 8
; vissprite_t
	.equ	VIS_X1, 0
	.equ	VIS_X2, 2
	.equ	VIS_GX, 4
	.equ	VIS_GZ, 12
	.equ	VIS_STARTFRAC, 16
	.equ	VIS_SCALE, 20
	.equ	VIS_XISCALE, 24
	.equ	VIS_TEXTUREMID, 28
	.equ	VIS_FRACSTEP, 32
	.equ	VIS_LUMP, 34
	.equ	VIS_TOPOFFSET, 36
	.equ	VIS_COLORMAP, 38
	.equ	VIS_SIZE, 41
	.equ	MAXVISSPRITES, 80
; drawseg_t
	.equ	DS_SEG, 0
	.equ	DS_X1, 3
	.equ	DS_X2, 5
	.equ	DS_SCALE1, 7
	.equ	DS_SCALE2, 11
	.equ	DS_SILHOUETTE, 19
	.equ	DS_BSILHEIGHT, 21
	.equ	DS_TSILHEIGHT, 25
	.equ	DS_TOPCLIP, 29
	.equ	DS_BOTTOMCLIP, 32
	.equ	DS_MASKED, 35
	.equ	DS_SIZE, 38

	.section .bss._things_work, "aw", @nobits
	.global	_vissprite_end
_vissprite_end:	.space 3		; the next free vissprite
colormap: .space 3			; of the sector
patch:	.space	3
lump:	.space	2
flip:	.space	1
z:	.space	3			; whole units ahead
xscale:	.space	3
iscale:	.space	3
from:	.space	4			; edges on the screen, columns << 16
to:	.space	4
edge:	.space	4
x1:	.space	3
left:	.space	3			; the upper bytes stay 0
right:	.space	3
swap:	.space	4

	.section .text._F_AddSprites, "ax", @progbits

	.macro	load16 reg, high, low, offset	; reg = 16 bits at iy + offset, upper byte 0
	ld	\reg, 0
	ld	\low, (iy + \offset)
	ld	\high, (iy + \offset + 1)
	.endm

	.macro	quotient_bits count		; inverted quotient bits go to a, as hl is shifted up
	.rept	\count
	add	hl, hl
	sbc	hl, de
	jr	nc, 1f
	add	hl, de
1:	rla
	.endr
	.endm

; hl = the column of tx + hl (32 bits: a and hl) at xscale, << 16, less the center. The upper byte is in a
project_edge:
	ld	(edge), hl
	ld	(edge + 3), a
	ld	iy, edge
	ld	hl, xscale
	call	_F_MultiplyHeight
	ld	a, (_wide_result + 3)
	ret

; void F_AddSprites(const mobj_t *thing, const uint8_t *colormap): the things in a sector
	.global	_F_AddSprites
_F_AddSprites:
	push	ix
	ld	iy, 0
	add	iy, sp
	ld	hl, (iy + 9)
	ld	(colormap), hl
	ld	ix, (iy + 6)
next_thing:
	lea	hl, ix + 0
	add	hl, de
	or	a, a
	sbc	hl, de
	jr	nz, 1f
	pop	ix
	ret
1:	push	ix
	call	_F_ThingInView
	pop	ix
	or	a, a
	call	nz, add_sprite
	ld	ix, (ix + THING_NEXT)
	jr	next_thing

add_sprite:
	; the frame, as seen from here
	lea	iy, ix + 0
	load16	hl, h, l, THING_SPRITE
	push	hl
	pop	de
	add	hl, hl
	add	hl, de				; * 3
	ld	de, (_sprites)
	add	hl, de
	ld	de, (hl)
	load16	hl, h, l, THING_FRAME
	res	7, h
	add	hl, hl
	add	hl, hl
	push	hl
	pop	bc
	add	hl, hl
	add	hl, hl
	add	hl, bc				; * 20
	add	hl, de
	push	hl
	pop	iy
	ld	a, (iy + FRAME_ROTATE)
	or	a, a
	jr	z, 1f
	push	iy
	ld	hl, (ix + THING_Y + 2)
	push	hl
	ld	hl, (ix + THING_X + 2)
	push	hl
	call	_R_PointToAngle16
	pop	de
	pop	de
	pop	iy
	ld	de, (ix + THING_ANGLE + 2)
	or	a, a
	sbc	hl, de
	ld	de, 0x9000
	add	hl, de
	ld	a, h
	rlca
	rlca
	rlca
	and	a, 7
1:	ld	de, 0
	ld	e, a
	ld	b, a
	inc	b
	ld	a, (iy + FRAME_FLIPMASK)
2:	rrca
	djnz	2b
	sbc	a, a
	ld	(flip), a
	add	iy, de
	add	iy, de
	ld	hl, (iy + 0)
	ld	(lump), hl			; and flip is written again
	ld	(flip), a
	push	hl
	call	_W_GetLumpByNum
	pop	de
	ld	(patch), hl

	; edges: center + (offset from it * scale)
	ex	de, hl
	push	de
	pop	iy
	load16	hl, h, l, PATCH_LEFTOFFSET
	ld	a, (flip)
	or	a, a
	jr	z, 1f
	ex	de, hl
	ld	hl, (iy + PATCH_WIDTH)
	sbc.s	hl, de
1:	ex	de, hl				; e and d: columns left of the thing
	ld	hl, (_view_tx + 2)
	or	a, a
	sbc.s	hl, de
	ld	a, l
	ld	(_view_tx + 2), a
	ld	a, h
	ld	(_view_tx + 3), a

	ld	hl, (_view_tz + 2)
	ld	a, l
	ld	(z), a
	ld	a, h
	ld	(z + 1), a
	ld	de, (z)
	ld	hl, 3				; 60 << 16 = 1111, and 18 zeros
	scf
	adc	hl, hl
	sbc	hl, de
	jr	nc, 1f
	add	hl, de
1:	rla
	scf
	adc	hl, hl
	sbc	hl, de
	jr	nc, 1f
	add	hl, de
1:	rla
	quotient_bits 2
	cpl
	and	a, 0x0f
	ld	c, a
	quotient_bits 8
	cpl
	ld	b, a
	quotient_bits 8
	cpl
	ld	hl, xscale
	ld	(hl), a
	inc	hl
	ld	(hl), b
	inc	hl
	ld	(hl), c

	ld	hl, (_view_tx)
	ld	a, (_view_tx + 3)
	call	project_edge
	ld	de, 60 << 16
	add	hl, de
	adc	a, 0
	ld	(from), hl
	ld	(from + 3), a
	ld	hl, (from + 2)
	ld	a, l
	ld	(x1), a
	ld	a, h
	ld	(x1 + 1), a
	rla
	jr	c, 1f
	ld	a, h
	or	a, a
	ret	nz
	ld	a, l
	cp	a, 121
	ret	nc				; off the right side
1:
	ld	iy, (patch)
	ld	de, (iy + PATCH_WIDTH)
	ld	hl, (_view_tx)
	ld	(edge), hl
	ld	a, (_view_tx + 2)
	add	a, e
	ld	(edge + 2), a
	ld	a, (_view_tx + 3)
	adc	a, d
	ld	hl, (edge)
	call	project_edge
	ld	de, 59 << 16
	add	hl, de
	adc	a, 0
	ret	m				; off the left side
	ld	(to), hl
	ld	(to + 3), a
	ld	c, a

	ld	de, (from)			; too small?
	ld	a, (from + 3)
	ld	b, a
	ld	hl, 0x4000
	add	hl, de
	ld	a, b
	adc	a, 0
	ld	b, a
	ex	de, hl
	ld	hl, (to)
	or	a, a
	sbc	hl, de				; to - (from + 0.25) has to be above 0
	jr	nz, 1f
	ld	a, c
	sbc	a, b
	ret	z
	jr	2f
1:	ld	a, c
	sbc	a, b
2:	ret	m

	; columns
	ld	a, (_lowdetail)
	ld	c, a
	ld	hl, (x1)
	ld	b, 0
	bit	7, h
	jr	nz, 1f
	ld	a, l
	add	a, c
	ld	b, a
	ld	a, c
	cpl
	and	a, b
	ld	b, a
1:	ld	a, b
	ld	(left), a
	ld	hl, (to + 2)
	ld	a, h
	or	a, a
	jr	nz, 1f
	ld	a, l
	cp	a, 120
	jr	c, 2f
1:	ld	a, 119				; column 120
2:	inc	a
	add	a, c
	ld	h, a
	ld	a, c
	cpl
	and	a, h
	ld	(right), a
	cp	a, b
	ret	z
	ret	c

	ld	iy, (_vissprite_end)
	ld	de, _vissprites + MAXVISSPRITES * VIS_SIZE
	lea	hl, iy + 0
	or	a, a
	sbc	hl, de
	ret	z
	lea	hl, iy + VIS_SIZE
	ld	(_vissprite_end), hl
	push	ix
	lea	de, iy + VIS_GX
	lea	hl, ix + THING_X
	ld	bc, 12
	ldir
	lea	ix, iy + 0
	ld	hl, (left)
	ld	(ix + VIS_X1), l
	ld	(ix + VIS_X1 + 1), h
	ld	hl, (right)
	dec	hl
	ld	(ix + VIS_X2), l
	ld	(ix + VIS_X2 + 1), h
	ld	hl, (lump)
	ld	(ix + VIS_LUMP), l
	ld	(ix + VIS_LUMP + 1), h
	ld	iy, (patch)
	ld	hl, (iy + PATCH_TOPOFFSET)
	ld	(ix + VIS_TOPOFFSET), l
	ld	(ix + VIS_TOPOFFSET + 1), h
	ex	de, hl
	ld	hl, (ix + VIS_GZ + 2)		; texturemid = top - viewz
	add	hl, de
	ld	(ix + VIS_TEXTUREMID + 2), l
	ld	(ix + VIS_TEXTUREMID + 3), h
	ld	a, (ix + VIS_GZ)
	ld	(ix + VIS_TEXTUREMID), a
	ld	a, (ix + VIS_GZ + 1)
	ld	(ix + VIS_TEXTUREMID + 1), a
	ld	hl, (ix + VIS_TEXTUREMID)
	ld	de, (_viewz)
	or	a, a
	sbc	hl, de
	ld	(ix + VIS_TEXTUREMID), hl
	ld	hl, _viewz + 3
	ld	a, (ix + VIS_TEXTUREMID + 3)
	sbc	a, (hl)
	ld	(ix + VIS_TEXTUREMID + 3), a

	ld	de, (z)				; scale = (128 << 16) / z
	ld	hl, 2
	xor	a, a
	quotient_bits 6
	cpl
	and	a, 0x3f
	ld	c, a
	quotient_bits 8
	cpl
	ld	b, a
	quotient_bits 8
	cpl
	ld	(ix + VIS_SCALE), a
	ld	(ix + VIS_SCALE + 1), b
	ld	(ix + VIS_SCALE + 2), c
	ld	(ix + VIS_SCALE + 3), 0
	ld	hl, (_view_tz + 1)		; fracstep = tz >> 14
	add	hl, hl
	add	hl, hl
	ld	(swap), hl
	ld	hl, (swap + 1)
	ld	(ix + VIS_FRACSTEP), l
	ld	(ix + VIS_FRACSTEP + 1), h

	; horizontal steps
	ld	hl, (xscale)
	push	hl
	call	_F_RecipSmall
	pop	de
	ld	(iscale), hl
	ld	de, (x1)			; columns to skip
	ld	hl, (left)
	or	a, a
	sbc.s	hl, de
	jr	z, 1f
	jp	m, 1f
	ld	b, h
	ld	c, l				; iscale * bc
	ld	hl, (iscale)
	ld	(edge + 1), hl
	xor	a, a
	ld	(edge), a
	ld	hl, 0
	ld	h, b
	ld	l, c
	push	hl
	pop	bc
	ld	iy, edge
	call	_F_MultiplyWide			; >> 8
	ld	a, (iscale)
	ld	h, a
	ld	l, c
	mlt	hl
	ld	a, l				; the lowest byte
	ld	hl, (_wide_result)
	ld	(swap + 1), hl
	ld	(swap), a
	ld	hl, (swap)
	ld	a, (_wide_result + 2)
	jr	2f
1:	or	a, a
	sbc	hl, hl
	xor	a, a
2:	ld	c, a
	ld	a, (flip)
	or	a, a
	jr	nz, 1f
	ld	(ix + VIS_STARTFRAC), hl
	ld	(ix + VIS_STARTFRAC + 3), c
	ld	hl, (iscale)
	ld	(ix + VIS_XISCALE), hl
	ld	(ix + VIS_XISCALE + 3), a
	jr	2f
1:	ex	de, hl				; width - 1 / 65536 - what is skipped
	ld	iy, (patch)
	ld	hl, (iy + PATCH_WIDTH)
	ld	a, l
	ld	(swap + 2), a
	ld	a, h
	ld	(swap + 3), a
	xor	a, a
	ld	(swap), a
	ld	(swap + 1), a
	ld	hl, (swap)
	scf
	sbc	hl, de
	ld	(ix + VIS_STARTFRAC), hl
	ld	a, (swap + 3)
	sbc	a, c
	ld	(ix + VIS_STARTFRAC + 3), a
	ld	de, (iscale)
	or	a, a
	sbc	hl, hl
	sbc	hl, de
	ld	(ix + VIS_XISCALE), hl
	sbc	a, a
	ld	(ix + VIS_XISCALE + 3), a
2:
	; light
	lea	iy, ix + 0
	pop	ix
	or	a, a
	sbc	hl, hl
	bit	SHADOW_BIT, (ix + THING_FLAGS + 2)
	jr	nz, 1f
	ld	hl, (_fixedcolormap)
	add	hl, de
	or	a, a
	sbc	hl, de
	jr	nz, 1f
	ld	hl, _fullcolormap
	bit	7, (ix + THING_FRAME + 1)
	jr	nz, 1f
	ld	hl, (colormap)
1:	ld	(iy + VIS_COLORMAP), hl
	ret


	.section .bss._sprite_columns, "aw", @nobits
; a wall_t and tier_t, as far as _F_DrawPart uses them, and what else the loop needs
	.equ	STEP, 0
	.equ	FRAC, 4
	.equ	TOPSCREEN, 8
	.equ	SCALE, 12
	.equ	CLIPTOP, 16
	.equ	CLIPBOTTOM, 17
	.equ	COLUMNSLEFT, 18
	.equ	WIDTH, 19
	.equ	MIDBASE, 21
	.equ	FRACSTEP, 48
	.equ	DEST, 53
	.equ	COLORMAP, 59
	.equ	TIER, 65
	.equ	MID, TIER + 10
	.equ	SOURCE, TIER + 15
columns: .space	84
clip_bottom: .space 3
clip_top: .space 3

	.section .text._F_DrawSpriteColumns, "ax", @progbits

	.macro	add_scaled base			; h, l, d, e = scale * a + base
	ld	d, a
	ld	e, (ix + SCALE)
	mlt	de
	ld	h, a
	ld	l, (ix + SCALE + 2)
	mlt	hl
	ld	b, a
	ld	c, (ix + SCALE + 1)
	mlt	bc
	ld	a, d
	add	a, c
	ld	d, a
	ld	a, b
	adc	a, l
	ld	l, a
	jr	nc, 1f
	inc	h
1:	ld	a, e
	add	a, (ix + \base)
	ld	a, d
	adc	a, (ix + \base + 1)
	ld	a, l
	adc	a, (ix + \base + 2)
	ld	l, a
	ld	a, h
	adc	a, (ix + \base + 3)
	ld	h, a
	.endm
	.macro	clamp_row			; a = the row in h and l: 0 if above the view, 200 if far below it
	ld	a, h
	or	a, a
	ld	a, l
	jr	nz, 1f
	cp	a, 200
	jr	c, 2f
	ld	a, 200
	jr	2f
1:	ld	a, h
	rlca
	sbc	a, a
	cpl
	and	a, 200
2:
	.endm

; void F_DrawSpriteColumns(const vissprite_t *vis, const patch_t *patch), where vis covers columns and has a colormap
	.global	_F_DrawSpriteColumns
_F_DrawSpriteColumns:
	push	ix
	ld	hl, 6
	add	hl, sp
	ld	iy, (hl)
	inc	hl
	inc	hl
	inc	hl
	ld	hl, (hl)
	ld	(patch), hl
	ld	ix, columns
	push	iy
	lea	iy, iy + VIS_TEXTUREMID
	lea	hl, iy + VIS_SCALE - VIS_TEXTUREMID
	call	_F_MultiplyHeight
	ex	de, hl
	ld	hl, 0x400000 + 0xffff		; the center, and to round up
	or	a, a
	sbc	hl, de
	ld	(ix + TOPSCREEN), hl
	ld	hl, _wide_result + 3
	ld	a, 0
	sbc	a, (hl)
	ld	(ix + TOPSCREEN + 3), a
	pop	iy
	ld	hl, (iy + VIS_SCALE)
	ld	(ix + SCALE), hl
	ld	hl, (iy + VIS_FRACSTEP)
	ld	(ix + FRACSTEP), l
	ld	(ix + FRACSTEP + 1), h
	ld	hl, (iy + VIS_COLORMAP)
	ld	(ix + COLORMAP), hl
	ld	hl, (iy + VIS_TEXTUREMID)
	add	hl, hl
	ld	(swap), hl
	ld	hl, (swap + 1)
	ld	(ix + MIDBASE), l
	ld	(ix + MIDBASE + 1), h
	ld	hl, (iy + VIS_STARTFRAC)
	ld	(ix + FRAC), hl
	ld	a, (iy + VIS_STARTFRAC + 3)
	ld	(ix + FRAC + 3), a
	ld	a, (_lowdetail)
	inc	a
	ld	c, a
	ld	hl, (iy + VIS_XISCALE)
	ld	a, (iy + VIS_XISCALE + 3)
1:	srl	c
	jr	c, 2f
	add	hl, hl
	adc	a, a
	jr	1b
2:	ld	(ix + STEP), hl
	ld	(ix + STEP + 3), a
	ld	a, 120
	sub	a, (iy + VIS_X1)
	ld	(ix + COLUMNSLEFT), a
	ld	hl, 0
	ld	l, (iy + VIS_X1)
	add	hl, hl
	push	hl
	push	hl
	ld	de, (_mfloorclip)
	add	hl, de
	ld	(clip_bottom), hl
	pop	hl
	ld	de, (_mceilingclip)
	add	hl, de
	ld	(clip_top), hl
	pop	hl
	ld	de, 0xD52C00			; CE_BACK_BUFFER
	add	hl, de
	ld	(ix + DEST), hl

sprite_column:
	ld	hl, (clip_top)
	ld	a, (hl)
	add	a, 2				; the first row that is open, + 1
	ld	(ix + CLIPTOP), a
	ld	hl, (clip_bottom)
	ld	a, (hl)
	or	a, a
	jp	p, 1f
	inc	hl				; -1, or 128
	bit	7, (hl)
	jr	z, 1f
	xor	a, a
1:	ld	(ix + CLIPBOTTOM), a		; the last row that is open, + 1
	ld	hl, 0
	ld	l, (ix + FRAC + 2)
	ld	h, (ix + FRAC + 3)
	res	0, l				; columnofs[column / 2]
	ld	de, (patch)
	add	hl, de
	ld	bc, PATCH_COLUMNOFS
	add	hl, bc
	ld	c, (hl)
	inc	hl
	ld	b, (hl)
	ex	de, hl
	add	hl, bc				; the column, always below 65536
	push	hl
	pop	iy
post:
	ld	a, (iy + 0)
	inc	a
	jp	z, column_done
	dec	a
	jr	z, first_post
	add_scaled TOPSCREEN
	jr	1f
first_post:
	ld	l, (ix + TOPSCREEN + 2)
	ld	h, (ix + TOPSCREEN + 3)
1:	clamp_row
	inc	a
	cp	a, (ix + CLIPTOP)
	jr	nc, 1f
	ld	a, (ix + CLIPTOP)
1:	push	af
	ld	a, (iy + 0)			; shortcut: rows of sprites that are over 255 high are lost
	add	a, (iy + 1)
	jr	nc, 1f
	ld	a, 255
1:	add_scaled TOPSCREEN
	clamp_row
	cp	a, (ix + CLIPBOTTOM)
	jr	c, 1f
	ld	a, (ix + CLIPBOTTOM)
1:	pop	bc				; b = first row + 1, a = last row + 1
	sub	a, b
	jr	c, next_post
	inc	a
	ld	c, b
	dec	c
	ld	b, a
	lea	hl, iy + 2
	ld	(ix + SOURCE), hl
	ld	a, (iy + 0)			; mid - (topdelta << 9)
	add	a, a
	ld	h, a
	ld	a, (ix + MIDBASE + 1)
	sub	a, h
	ld	(ix + MID + 1), a
	ld	a, (ix + MIDBASE)
	ld	(ix + MID), a
	ld	a, c				; leave out the last rows that are past the last pixel:
	add	a, b				; mid + (row - VIEWHEIGHT / 2) * step, as in F_DrawPart
	dec	a
	sub	a, VIEWHEIGHT / 2
	ld	h, a
	ld	l, (ix + FRACSTEP)
	mlt	hl
	ld	d, a
	ld	e, (ix + FRACSTEP + 1)
	mlt	de
	ld	a, h
	jr	nc, 1f
	sub	a, (ix + FRACSTEP)
1:	add	a, e
	ld	h, a
	ld	de, (ix + MID)
	add.s	hl, de
	ld	de, (ix + FRACSTEP)
3:	ld	a, h
	srl	a
	cp	a, (iy + 1)
	jr	c, 1f
	sbc.s	hl, de
	djnz	3b
	jr	next_post
1:	ld	a, b				; and the first rows that are before the first pixel
	dec	a
	ld	d, a
	ld	e, (ix + FRACSTEP)
	mlt	de
	or	a, a
	sbc.s	hl, de
	ld	d, a
	ld	e, (ix + FRACSTEP + 1)
	mlt	de
	ld	a, h
	sub	a, e
	ld	h, a
	ld	de, (ix + FRACSTEP)
3:	ld	a, h
	srl	a
	cp	a, (iy + 1)
	jr	c, 1f
	add.s	hl, de
	inc	c
	djnz	3b
	jr	next_post
1:	push	iy
	lea	iy, ix + TIER
	call	_F_DrawPart
	pop	iy
next_post:
	ld	de, 2
	add	iy, de
	ld	e, (iy + 1 - 2)
	add	iy, de
	jp	post

column_done:
	ld	hl, (ix + FRAC)
	ld	de, (ix + STEP)
	add	hl, de
	ld	(ix + FRAC), hl
	ld	a, (ix + FRAC + 3)
	adc	a, (ix + STEP + 3)
	ld	(ix + FRAC + 3), a
	jp	m, sprite_done
	ld	hl, (ix + FRAC + 2)
	ld	iy, (patch)
	ld	de, (iy + PATCH_WIDTH)
	or	a, a
	sbc.s	hl, de
	jp	nc, sprite_done
	ld	de, 0
	ld	a, (_lowdetail)
	inc	a
	ld	e, a
	ld	a, (ix + COLUMNSLEFT)
	sub	a, e
	jr	z, sprite_done
	jr	c, sprite_done
	ld	(ix + COLUMNSLEFT), a
	ld	hl, (ix + DEST)
	add	hl, de
	add	hl, de
	ld	(ix + DEST), hl
	ld	hl, (clip_top)
	add	hl, de
	add	hl, de
	ld	(clip_top), hl
	ld	hl, (clip_bottom)
	add	hl, de
	add	hl, de
	ld	(clip_bottom), hl
	jp	sprite_column
sprite_done:
	pop	ix
	ret


	.section .bss._clip_work, "aw", @nobits
gzt:	.space	4			; top of the sprite
size:	.space	3			; the upper bytes stay 0

	.section .text._F_ClipSprite, "ax", @progbits
; void F_ClipSprite(const vissprite_t *spr): sets floorclip and ceilingclip for it, from the walls in front
	.global	_F_ClipSprite
_F_ClipSprite:
	push	ix
	ld	hl, 6
	add	hl, sp
	ld	iy, (hl)
	ld	a, (iy + VIS_X2)
	sub	a, (iy + VIS_X1)
	inc	a
	add	a, a				; at most 240
	ld	(size), a
	ld	de, 0
	ld	e, (iy + VIS_X1)
	sla	e
	ld	hl, _screenheightarray
	add	hl, de
	push	de
	push	hl
	ld	hl, _clips
	add	hl, de
	ex	de, hl
	pop	hl
	ld	bc, (size)
	ldir
	pop	de
	ld	hl, _negonearray
	add	hl, de
	push	hl
	ld	hl, _clips + 240
	add	hl, de
	ex	de, hl
	pop	hl
	ld	bc, (size)
	ldir

	ld	hl, (iy + VIS_GZ)
	ld	(gzt), hl
	ld	a, (iy + VIS_GZ + 3)
	ld	(gzt + 3), a
	ld	hl, (gzt + 2)
	ld	de, (iy + VIS_TOPOFFSET)
	add	hl, de
	ld	a, l
	ld	(gzt + 2), a
	ld	a, h
	ld	(gzt + 3), a

	ld	ix, (_ds_p)
next_wall:
	lea	ix, ix - DS_SIZE
	ld	de, __s_drawsegs
	lea	hl, ix + 0
	or	a, a
	sbc	hl, de
	jr	nc, 1f
	pop	ix
	ret
1:	ld	a, (iy + VIS_X2)
	cp	a, (ix + DS_X1)
	jr	c, next_wall
	ld	a, (ix + DS_X2)
	cp	a, (iy + VIS_X1)
	jr	c, next_wall
	ld	hl, (ix + DS_MASKED)
	add	hl, de
	or	a, a
	sbc	hl, de
	jr	nz, 1f
	ld	a, (ix + DS_SILHOUETTE)
	or	a, a
	jr	z, next_wall
1:
	ld	bc, (iy + VIS_SCALE)		; the wall is behind the sprite if both ends are smaller
	ld	hl, (ix + DS_SCALE1)
	or	a, a
	sbc	hl, bc
	sbc	a, a
	ld	hl, (ix + DS_SCALE2)
	or	a, a
	sbc	hl, bc
	sbc	hl, hl
	add	a, l
	jr	z, in_front
	cp	a, -2
	jr	z, behind
	push	iy				; one is: look at the sides
	ld	hl, (ix + DS_SEG)
	push	hl
	ld	hl, (iy + VIS_GX + 6)
	ld	h, 0
	ld	l, (iy + VIS_GX + 7)
	push	hl
	ld	hl, (iy + VIS_GX + 4)
	push	hl
	ld	hl, 0
	ld	l, (iy + VIS_GX + 3)
	push	hl
	ld	hl, (iy + VIS_GX)
	push	hl
	call	_R_PointOnSegSide
	ld	a, l
	pop	hl
	pop	hl
	pop	hl
	pop	hl
	pop	hl
	pop	iy
	or	a, a
	jr	nz, in_front
behind:
	ld	hl, (ix + DS_MASKED)
	add	hl, de
	or	a, a
	sbc	hl, de
	jp	z, next_wall
	push	iy
	call	common_columns
	push	hl
	push	bc
	push	ix
	call	_R_RenderMaskedSegRange
	pop	hl
	pop	hl
	pop	hl
	pop	iy
	jp	next_wall

common_columns:				; bc = first and hl = last column that both cover
	ld	bc, 0
	ld	a, (ix + DS_X1)
	cp	a, (iy + VIS_X1)
	jr	nc, 1f
	ld	a, (iy + VIS_X1)
1:	ld	c, a
	ld	hl, 0
	ld	a, (ix + DS_X2)
	cp	a, (iy + VIS_X2)
	jr	c, 1f
	ld	a, (iy + VIS_X2)
1:	ld	l, a
	ret

in_front:
	bit	0, (ix + DS_SILHOUETTE)
	jr	z, no_bottom
	ld	hl, (iy + VIS_GZ)		; is the lower end below the top of the wall there?
	ld	de, (ix + DS_BSILHEIGHT)
	or	a, a
	sbc	hl, de
	ld	a, (iy + VIS_GZ + 3)
	sbc	a, (ix + DS_BSILHEIGHT + 3)
	jp	pe, 1f
	xor	a, 0x80
1:	jp	m, no_bottom
	call	common_columns
	call	columns_count
	ld	hl, (ix + DS_BOTTOMCLIP)
	add	hl, bc
	add	hl, bc
	ex	de, hl
	ld	hl, _clips
	add	hl, bc
	add	hl, bc
	ld	b, a
	ld	a, (_lowdetail)
	ld	c, a
1:	ld	a, (hl)
	cp	a, VIEWHEIGHT			; not clipped yet
	jr	nz, 2f
	ld	a, (de)
	ld	(hl), a
	inc	de
	inc	hl
	ld	a, (de)
	ld	(hl), a
	jr	3f
2:	inc	de
	inc	hl
3:	inc	de
	inc	hl
	call	skip_columns
	djnz	1b
no_bottom:
	bit	1, (ix + DS_SILHOUETTE)
	jp	z, next_wall
	ld	hl, (ix + DS_TSILHEIGHT)	; is the upper end above the lower edge there?
	ld	de, (gzt)
	or	a, a
	sbc	hl, de
	ld	hl, gzt + 3
	ld	a, (ix + DS_TSILHEIGHT + 3)
	sbc	a, (hl)
	jp	pe, 1f
	xor	a, 0x80
1:	jp	m, next_wall
	call	common_columns
	call	columns_count
	ld	hl, (ix + DS_TOPCLIP)
	add	hl, bc
	add	hl, bc
	ex	de, hl
	ld	hl, _clips + 240
	add	hl, bc
	add	hl, bc
	ld	b, a
	ld	a, (_lowdetail)
	ld	c, a
1:	inc	hl
	inc	de
	bit	7, (hl)				; -1: not clipped yet
	jr	z, 2f
	ld	a, (de)
	ld	(hl), a
	dec	hl
	dec	de
	ld	a, (de)
	ld	(hl), a
	inc	hl
	inc	de
2:	inc	hl
	inc	de
	call	skip_columns
	djnz	1b
	jp	next_wall

columns_count:				; a = how many columns bc to l are, at this detail
	ld	a, (_lowdetail)
	ld	h, a
	ld	a, l
	sub	a, c
	inc	a
1:	srl	h
	ret	nc
	srl	a
	jr	1b

skip_columns:				; hl and de skip c columns
	ld	a, c
	or	a, a
	ret	z
	push	bc
	ld	bc, 0
	ld	c, a
	add	hl, bc
	add	hl, bc
	ex	de, hl
	add	hl, bc
	add	hl, bc
	ex	de, hl
	pop	bc
	ret

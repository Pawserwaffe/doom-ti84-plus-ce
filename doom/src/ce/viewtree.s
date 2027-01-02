; Finds the visible walls: walks the level tree front to back, and clips the lines of each leaf to the
; columns that are still open. Runs from flash. The layouts are asserted in r_draw.c.
	.assume	adl=1

	.equ	NODE_BBOX, 8
	.equ	NODE_CHILDREN, 24

	.equ	SEG_LINENUM, 14
	.equ	SEG_BACKSECTOR, 17
	.equ	SEG_SIZE, 18

	.equ	LINE_R_VALIDCOUNT, 30
	.equ	LINE_R_FLAGS, 32
	.equ	RF_IGNORE_BIT, 3
	.equ	RF_CLOSED_BIT, 4

	.equ	CLIP, 0x2008			; half of the angle that is in view
	.equ	COLUMNS, 120
	.equ	TOX_MAX, 1034			; VIEWANGLETOXMAX
	.equ	TOX_SIZE, 4096 - 1023 - TOX_MAX

	.section .bss._bsp_work, "aw", @nobits
angle_1: .space	3
angle_2: .space	3
last_x:	.space	3			; the end of the last line, where the next one often starts
last_y:	.space	3
last_angle: .space 3
first:	.space	3
clip_end: .space 1
closed:	.space	1
open:	.space	3			; a column that was open when last checked

; void F_RenderTree(uint16_t node)
	.section .text._F_RenderTree, "ax", @progbits
	.global	_F_RenderTree
_F_RenderTree:
	ld	hl, 3
	add	hl, sp
	ld	bc, (hl)
	ld	hl, _solidcol
	ld	(open), hl
	ld	hl, 0x7fff
	ld	(last_x), hl			; no such place
	push	ix
	call	tree
	pop	ix
	ret

tree:						; everything below node or leaf bc. Sets carry if no column is open
	bit	7, b
	jp	nz, leaf
	or	a, a
	sbc	hl, hl
	ld	h, b
	ld	l, c
	add	hl, hl
	add	hl, hl
	push	hl
	pop	de
	add	hl, hl
	add	hl, hl
	add	hl, hl
	or	a, a
	sbc	hl, de				; * 28
	ld	de, (_nodes)
	add	hl, de
	push	hl
	pop	iy
	call	_F_ViewSide
	push	iy
	push	af
	add	a, a
	ld	de, 0
	ld	e, a
	add	iy, de
	ld	bc, (iy + NODE_CHILDREN)
	call	tree
	pop	bc
	pop	iy
	ret	c
	ld	a, b
	xor	a, 1
	ld	b, a
	ld	de, 0
	add	a, a
	ld	e, a
	lea	hl, iy + NODE_CHILDREN
	add	hl, de
	push	hl
	add	hl, de				; the box is at 8 + side * 8
	add	hl, de
	add	hl, de
	ld	de, NODE_BBOX - NODE_CHILDREN
	add	hl, de
	push	hl
	pop	iy
	call	check_box
	pop	hl
	ret	nc				; carry is clear
	ld	bc, (hl)
	jp	tree

leaf:
	res	7, b
	push	bc
	call	_R_StartLeaf			; sets leaf_line, returns the number of lines
	pop	bc
	ld	b, a
	ld	ix, (_leaf_line)
	or	a, a
	jr	z, 2f
1:	push	bc
	call	add_line
	pop	bc
	lea	ix, ix + SEG_SIZE
	djnz	1b
	or	a, a
	sbc	hl, hl
	ld	(_curline), hl
2:	ld	hl, (open)			; is there still an open column?
	xor	a, a
	cp	a, (hl)
	ret	z
	ld	de, _solidcol + COLUMNS
1:	inc	hl
	or	a, a
	sbc	hl, de
	add	hl, de
	jr	z, 1f
	xor	a, a
	cp	a, (hl)
	jr	nz, 1b
	ld	(open), hl
	ret
1:	ld	hl, _solidcol			; at the end: start over, as it may not have started at the first column
2:	xor	a, a
	cp	a, (hl)
	jr	nz, 3f
	ld	(open), hl
	ret
3:	inc	hl
	or	a, a
	sbc	hl, de
	add	hl, de
	jr	nz, 2b
	dec	hl
	ld	(open), hl
	scf
	ret


; hl = the global angle of the point hl, de as seen from the view, bc is lost. 16 bits: the upper byte is any
; for hl and de, and 0 in the result.
	.section .text._bsp_angle, "ax", @progbits
	.global	_R_PointToAngle16
_R_PointToAngle16:
	ld	iy, 0
	add	iy, sp
	ld	hl, (iy + 3)
	ld	de, (iy + 6)
angle:
	ld	bc, (_viewx + 2)
	or	a, a
	sbc.s	hl, bc
	ex	de, hl
	ld	bc, (_viewy + 2)
	or	a, a
	sbc.s	hl, bc
	ld	bc, 0				; bc = abs(x), de = abs(y), and a = the octant, see below
	xor	a, a
	bit	7, d
	jr	z, 1f
	sub	a, e
	ld	c, a
	sbc	a, a
	sub	a, d
	ld	b, a
	ld	a, 4
	jr	2f
1:	ld	c, e
	ld	b, d
2:	ld	de, 0
	bit	7, h
	jr	z, 1f
	or	a, 2
	ld	d, a
	xor	a, a
	sub	a, l
	ld	e, a
	sbc	a, a
	sub	a, h
	ld	h, a
	ld	a, d
	ld	d, h
	jr	2f
1:	ld	e, l
	ld	d, h
2:	push	bc
	pop	hl
	or	a, a
	sbc	hl, de
	jr	z, diagonal
	jr	c, 1f
	ex	de, hl				; x > y: y / x
	push	bc
	pop	de
	jr	2f
1:	inc	a				; else x / y
	push	bc
	pop	hl
2:	ld	c, a
	call	_F_SlopeDivRegisters
	add	hl, hl
	add	hl, hl
3:	ld	de, _tantoangleTable + 2
	add	hl, de
	ld	de, (hl)
	ld	hl, octants
	ld	b, 0
	add	hl, bc
	add	hl, bc
	ld	hl, (hl)
	ld	a, c
	or	a, a				; in the octants with an odd number of bits, the slope is subtracted
	jp	po, 1f
	add	hl, de
	jr	2f
1:	or	a, a
	sbc.s	hl, de
2:	ex	de, hl
	or	a, a
	sbc	hl, hl
	ld	h, d
	ld	l, e
	ret
diagonal:					; hl = 0
	inc	a
	ld	h, b
	ld	l, c
	ld	b, a
	ld	a, h
	or	a, l
	ret	z				; at the view itself
	ld	a, b
	ld	bc, 0
	ld	c, a
	ld	hl, 2048 * 4
	jr	3b
octants:					; y >= x: + 1, y < 0: + 2, x < 0: + 4, for abs(x) and abs(y)
	.short	0x0000, 0x3fff, 0x0000, 0xc000, 0x7fff, 0x4000, 0x8000, 0xbfff
	.byte	0				; read along with the last one


; a = the column that angle hl is at, where 0x4000 is the center of the view and hl is within 0x2008 of that
	.section .text._bsp_lines, "ax", @progbits
to_column:
	ex	de, hl
	srl	d
	rr	e
	srl	d
	rr	e
	srl	d
	rr	e
	ld	hl, -TOX_MAX
	add	hl, de
	jr	nc, 1f
	ld	de, -TOX_SIZE
	add	hl, de
	ld	a, 0
	ret	c
	ld	de, _viewangletoxTable + TOX_SIZE
	add	hl, de
	ld	a, (hl)
	ld	hl, _walldetail
	add	a, (hl)
	ld	e, a
	ld	a, (hl)
	cpl
	and	a, e
	ret
1:	ld	a, COLUMNS
	ret


; draws what is visible of seg ix, keeps ix
add_line:
	ld	(_curline), ix
	ld	hl, (ix + 0)			; does it start where the last one ended?
	ld	de, (ix + 2)
	ld	bc, (last_x)
	or	a, a
	sbc.s	hl, bc
	jr	nz, 1f
	ld	hl, (last_y)
	sbc.s	hl, de
	jr	nz, 1f
	ld	hl, (last_angle)
	jr	2f
1:	ld	hl, (ix + 0)
	call	angle
2:	ld	(angle_1), hl
	ld	a, l
	ld	(_rw_angle1), a
	ld	a, h
	ld	(_rw_angle1 + 1), a
	ld	hl, (ix + 4)
	ld	(last_x), hl
	ld	de, (ix + 6)
	ld	(last_y), de
	call	angle
	ld	(last_angle), hl
	ex	de, hl				; de = angle 2
	ld	hl, (angle_1)
	or	a, a
	sbc.s	hl, de
	bit	7, h
	ret	nz				; the back
	ld	bc, 0
	ld	b, h
	ld	c, l				; bc = the angle it covers

	push	de
	ld	hl, (angle_1)
	ld	de, (_viewangle16)
	or	a, a
	sbc.s	hl, de
	ld	de, CLIP
	add.s	hl, de
	ld	de, 0
	ld	d, h
	ld	e, l
	ld	hl, 2 * CLIP
	or	a, a
	sbc	hl, de
	jr	nc, 1f
	ex	de, hl
	or	a, a
	ld	de, 2 * CLIP
	sbc	hl, de
	or	a, a
	sbc	hl, bc
	pop	hl
	ret	nc				; completely off the left edge
	push	hl
1:	ld	hl, 0x4000 - CLIP
	add	hl, de
	ex	(sp), hl			; hl = angle 2

	ld	de, (_viewangle16)
	or	a, a
	sbc.s	hl, de
	ex	de, hl
	ld	hl, CLIP
	or	a, a
	sbc.s	hl, de
	ld	de, 0
	ld	d, h
	ld	e, l
	ld	hl, 2 * CLIP
	or	a, a
	sbc	hl, de
	jr	nc, 1f
	ex	de, hl
	or	a, a
	ld	de, 2 * CLIP
	sbc	hl, de
	or	a, a
	sbc	hl, bc
	pop	bc
	ret	nc				; completely off the right edge
	push	bc
1:	ld	hl, 0x4000 + CLIP
	or	a, a
	sbc	hl, de
	call	to_column
	ld	(clip_end), a
	pop	hl
	call	to_column
	ld	hl, clip_end
	cp	a, (hl)
	ret	nc				; does not cross a column
	ld	hl, 0
	ld	l, a
	ld	(first), hl

	or	a, a
	sbc	hl, hl
	ld	a, (ix + SEG_BACKSECTOR)
	cp	a, 0xff
	jr	z, 1f
	ld	h, a
	ld	l, 52				; sizeof(sector_t)
	mlt	hl
	ld	de, (__g_sectors)
	add	hl, de
	bit	7, (ix + SEG_LINENUM + 1)	; bit 8 of the sector number
	jr	z, 1f
	ld	de, 256 * 52
	add	hl, de
1:	ld	(_backsector), hl
	ld	hl, 0
	ld	l, (ix + SEG_LINENUM)
	ld	a, (ix + SEG_LINENUM + 1)
	and	a, 0x3f
	ld	h, a
	add	hl, hl
	add	hl, hl
	push	hl
	pop	de
	add	hl, hl
	add	hl, hl
	add	hl, hl
	add	hl, de				; * 36
	ld	de, (__g_lines)
	add	hl, de
	ld	(_linedef), hl
	push	hl
	pop	iy
	ld	hl, (iy + LINE_R_VALIDCOUNT)
	ld	de, (__g_gametic)
	or	a, a
	sbc.s	hl, de
	jr	z, 1f
	push	iy
	call	_R_RecalcLineFlags
	pop	iy
1:	ld	a, (iy + LINE_R_FLAGS)
	bit	RF_IGNORE_BIT, a
	ret	nz
	and	a, 1 << RF_CLOSED_BIT
	ld	(closed), a

	; draw the parts of it that are in front of open columns
	ld	de, (first)
	ld	bc, 0
	ld	a, (_walldetail)
	inc	a
	ld	c, a				; bc = columns per step
clip_loop:
	ld	hl, _solidcol
	add	hl, de
	ld	a, (clip_end)
1:	cp	a, e
	ret	z
	bit	0, (hl)
	jr	z, 1f
	add	hl, bc
	ex	de, hl
	add	hl, bc
	ex	de, hl
	jr	1b
1:	ld	(first), de
1:	add	hl, bc
	ex	de, hl
	add	hl, bc
	ex	de, hl
	cp	a, e
	jr	z, 1f
	bit	0, (hl)
	jr	z, 1b
1:	push	bc
	push	de
	dec	de
	push	de
	ld	hl, (first)
	push	hl
	call	_R_StoreWallRange
	pop	hl
	pop	hl
	pop	de
	pop	bc
	ld	a, (closed)
	or	a, a
	jr	z, clip_loop
	ld	hl, (first)
	ld	a, e
	sub	a, l
	push	bc
	push	de
	ld	b, a
	ld	de, _solidcol
	add	hl, de
1:	ld	(hl), 1
	inc	hl
	djnz	1b
	pop	de
	pop	bc
	jr	clip_loop


; sets carry if something in the box at iy might be visible
check_box:
	ld	b, 0				; where the view is: 0, 1, 2 for x, plus 0, 4, 8 for y
	ld	hl, (iy + 4)
	ld	de, (_view_up_x)
	or	a, a
	sbc.s	hl, de
	jp	p, 1f				; x <= left
	inc	b
	ld	hl, (_viewx + 2)
	ld	de, (iy + 6)
	or	a, a
	sbc.s	hl, de
	jp	m, 1f				; x < right
	inc	b
1:	ld	hl, (_viewy + 2)
	ld	de, (iy + 0)
	or	a, a
	sbc.s	hl, de
	jp	p, 1f				; y >= top
	set	2, b
	ld	hl, (iy + 2)
	ld	de, (_view_up_y)
	or	a, a
	sbc.s	hl, de
	jp	m, 1f				; y > bottom
	ld	a, b
	xor	a, 12
	ld	b, a
1:	ld	a, b
	cp	a, 5
	scf
	ret	z				; inside
	add	a, a
	add	a, a
	ld	bc, 0
	ld	c, a
	ld	hl, corners
	add	hl, bc
	push	hl
	call	corner
	pop	bc
	push	hl
	push	bc
	pop	hl
	inc	hl
	inc	hl
	call	corner
	ex	de, hl				; de = angle 2 + 0x8000
	pop	hl				; hl = angle 1 + 0x8000
	or	a, a
	sbc	hl, de
	add	hl, de
	jr	nc, 1f
	ld	bc, 0x4000			; one of them is behind the view
	or	a, a
	sbc	hl, bc
	add	hl, bc
	jr	nc, 2f
	ld	hl, 0xffff
	jr	1f
2:	ld	de, 0
1:	ld	bc, 0x8000 - CLIP
	or	a, a
	sbc	hl, bc
	add	hl, bc
	jr	c, hidden			; both off the right edge
	jr	z, hidden
	ld	bc, 0x8000 + CLIP
	or	a, a
	sbc	hl, bc
	add	hl, bc
	jr	c, 1f
	push	bc
	pop	hl
1:	ex	de, hl				; hl = angle 2
	or	a, a
	sbc	hl, bc
	add	hl, bc
	ret	nc				; both off the left edge
	ld	bc, 0x8000 - CLIP
	or	a, a
	sbc	hl, bc
	add	hl, bc
	jr	nc, 1f
	push	bc
	pop	hl
1:	ld	bc, -0x4000
	add	hl, bc
	ex	de, hl
	add	hl, bc
	push	de
	call	to_column
	pop	hl
	push	af
	call	to_column
	pop	bc				; b = first column, a = end
	sub	a, b
	ret	z
	ld	de, 0
	ld	e, b
	ld	hl, _solidcol
	add	hl, de
	ld	b, a
	xor	a, a
1:	cp	a, (hl)
	jr	z, 1f
	inc	hl
	djnz	1b
hidden:
	or	a, a
	ret
1:	scf
	ret

corner:						; hl = 0x8000 + angle of the corner that hl points to, in the view
	ld	bc, 0
	ld	c, (hl)
	inc	hl
	ld	a, (hl)
	lea	hl, iy + 0
	push	hl
	add	hl, bc
	ld	de, (hl)
	pop	hl
	ld	c, a
	add	hl, bc
	ld	hl, (hl)
	ex	de, hl
	call	angle
	ld	de, (_viewangle16)
	or	a, a
	sbc.s	hl, de
	ld	de, 0x8000
	add.s	hl, de
	ld	de, 0
	ld	d, h
	ld	e, l
	ex	de, hl
	ret

corners:					; offsets in the box of x and y of both corners, for each place
	.byte	6, 0, 4, 2
	.byte	6, 0, 4, 0
	.byte	6, 2, 4, 0
	.byte	0, 0, 0, 0
	.byte	4, 0, 4, 2
	.byte	0, 0, 0, 0
	.byte	6, 2, 6, 0
	.byte	0, 0, 0, 0
	.byte	4, 0, 6, 2
	.byte	4, 2, 6, 2
	.byte	4, 2, 6, 0

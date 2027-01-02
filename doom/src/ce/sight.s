; Line of sight: walks the level tree and skips the lines that can't matter. Runs from flash.
; Lines with a gap that do cross the line of sight go to P_SightGap in p_sight.c. The layouts are asserted there.
	.assume	adl=1

	.equ	VIEW_X1, 0		; sight_t: whole parts of both ends (3 bytes each), and if there is more
	.equ	VIEW_Y1, 3
	.equ	VIEW_X2, 6
	.equ	VIEW_Y2, 9
	.equ	MORE_X1, 12
	.equ	MORE_Y1, 13
	.equ	MORE_X2, 14
	.equ	MORE_Y2, 15
	.equ	TOP, 16
	.equ	BOTTOM, 18
	.equ	LEFT, 20
	.equ	RIGHT, 22
	.equ	START_X, 24		; first end, rounded up
	.equ	START_Y, 27
	.equ	DELTA_X, 30		; 0 if the line of sight is exactly horizontal or vertical
	.equ	DELTA_Y, 33

	.equ	NODE_X, 0
	.equ	NODE_Y, 2
	.equ	NODE_DX, 4
	.equ	NODE_DY, 6
	.equ	NODE_CHILDREN, 24
	.equ	NODE_SIZE, 28

	.equ	SEG_LINE, 14
	.equ	SEG_SIZE, 18

	.equ	SEG_FRONTSECTOR, 16
	.equ	SEG_BACKSECTOR, 17

	.equ	FLOOR, 1		; sector_t: height / 256. Heights never have more than that
	.equ	CEILING, 5

	.equ	LINE_DX, 8
	.equ	LINE_DY, 10
	.equ	LINE_BBOX, 16
	.equ	LINE_FLAGS, 26
	.equ	TWOSIDED_BIT, 2		; ML_TWOSIDED
	.equ	LINE_VALIDCOUNT, 28

	.section .bss._sight_work, "aw", @nobits
a_:	.space	3
dx_:	.space	3
b_:	.space	3
dy_:	.space	3



; compares a_ * dx_ with b_ * dy_, signed 16 bit numbers: a = 0 if less, 1 if greater, 2 if equal. Keeps ix, iy.
	.section .text._sight_side, "ax", @progbits
	.macro	absolute		; de = abs(de) in 16 bits, upper byte any
	bit	7, d
	jr	z, 1f
	xor	a, a
	sub	a, e
	ld	e, a
	sbc	a, a
	sub	a, d
	ld	d, a
1:
	.endm
compare:
	ld	a, (a_ + 1)
	ld	hl, dx_ + 1
	xor	a, (hl)
	ld	c, a			; sign of the first product
	ld	a, (b_ + 1)
	ld	hl, dy_ + 1
	xor	a, (hl)
	xor	a, c
	jp	p, same_signs
	ld	de, (a_)
	ld	a, d
	or	a, e
	jr	z, 1f
2:	ld	a, c			; first product negative: 0, else 1
	cpl
	rlca
	and	a, 1
	ret
1:	ld	de, (b_)
	ld	a, d
	or	a, e
	jr	nz, 2b
	ld	a, 2
	ret
same_signs:
	push	bc
	ld	de, (dx_)
	absolute
	ld	b, d
	ld	c, e
	ld	de, (a_)
	absolute
	call	_F_Multiply
	push	hl
	push	af
	ld	de, (dy_)
	absolute
	ld	b, d
	ld	c, e
	ld	de, (b_)
	absolute
	call	_F_Multiply
	pop	bc			; b = lowest byte of the first product
	pop	de
	ld	c, a
	or	a, a
	sbc	hl, de
	jr	c, 1f			; first is larger
	jr	nz, 2f
	ld	a, c
	cp	a, b
	jr	z, 3f
	jr	c, 1f
2:	pop	bc			; first magnitude is smaller
	ld	a, c
	rlca
	and	a, 1
	ret
1:	pop	bc
	ld	a, c
	cpl
	rlca
	and	a, 1
	ret
3:	pop	bc
	ld	a, 2
	ret


; uint8_t F_CompareProducts(int16_t a, int16_t dx, int16_t b, int16_t dy): the above for C, 0 if a * dx < b * dy
	.section .text._F_CompareProducts, "ax", @progbits
	.global	_F_CompareProducts
_F_CompareProducts:
	ld	hl, 3
	add	hl, sp
	ld	de, a_
	ld	bc, 12
	ldir
	jp	compare


; uint8_t F_CrossSide(fixed_t x, fixed_t y, const divline_t *line): P_DivlineSide if neither dx nor dy is 0
	.section .bss._cross_work, "aw", @nobits
difference: .space 4
	.section .text._F_CrossSide, "ax", @progbits
	.global	_F_CrossSide
_F_CrossSide:
	ld	iy, 0
	add	iy, sp
	push	ix
	ld	ix, (iy + 15)
	ld	hl, (iy + 3)
	ld	de, (ix + 0)
	or	a, a
	sbc	hl, de
	ld	(difference), hl
	ld	a, (iy + 6)
	sbc	a, (ix + 3)
	ld	(difference + 3), a
	ld	hl, (difference + 2)
	ld	(b_), hl
	ld	hl, (iy + 9)
	ld	de, (ix + 4)
	or	a, a
	sbc	hl, de
	ld	(difference), hl
	ld	a, (iy + 12)
	sbc	a, (ix + 7)
	ld	(difference + 3), a
	ld	hl, (difference + 2)
	ld	(a_), hl
	ld	hl, (ix + 10)
	ld	(dx_), hl
	ld	hl, (ix + 14)
	ld	(dy_), hl
	pop	ix
	jp	compare


; void F_AimSight(const mobj_t *from, const mobj_t *to): sets sight, and the positions in los
	.equ	LOS_TO, 4			; x, y
	.equ	LOS_FROM, 12
	.equ	LOS_DELTA, 20
	.equ	MOBJ_X, 9
	.section .text._F_AimSight, "ax", @progbits
	.global	_F_AimSight
	.macro	axis position, n, first, second, more1, more2, start, delta, low, high
	ld	hl, (iy + \position)
	ld	(_los + LOS_FROM + \n), hl
	ld	a, h
	or	a, l
	ld	(_sight + \more1), a
	ld	a, (iy + \position + 3)
	ld	(_los + LOS_FROM + \n + 3), a
	ld	c, a
	rla
	sbc	hl, hl
	ld	h, c
	ld	l, (iy + \position + 2)
	ld	(_sight + \first), hl
	ld	a, (_sight + \more1)
	or	a, a
	jr	z, 1f
	inc	hl
1:	ld	(_sight + \start), hl
	ld	hl, (ix + \position)
	ld	(_los + LOS_TO + \n), hl
	ld	a, h
	or	a, l
	ld	(_sight + \more2), a
	ld	a, (ix + \position + 3)
	ld	(_los + LOS_TO + \n + 3), a
	ld	c, a
	rla
	sbc	hl, hl
	ld	h, c
	ld	l, (ix + \position + 2)
	ld	(_sight + \second), hl
	ld	hl, (ix + \position)
	ld	de, (iy + \position)
	or	a, a
	sbc	hl, de
	ld	(_los + LOS_DELTA + \n), hl
	ld	a, (ix + \position + 3)
	sbc	a, (iy + \position + 3)
	ld	(_los + LOS_DELTA + \n + 3), a
	ld	c, a
	rla
	sbc	hl, hl
	ld	h, c
	ld	a, (_los + LOS_DELTA + \n + 2)
	ld	l, a
	ld	(_sight + \delta), hl
	ld	de, (_sight + \second)
	bit	7, c				; the box around both ends
	jr	z, 2f
	ld	a, (_sight + \more2)
	or	a, a
	jr	z, 1f
	inc	de
1:	ld	hl, (_sight + \first)
	jr	3f
2:	ex	de, hl
	ld	de, (_sight + \start)
3:	ld	a, e
	ld	(_sight + \low), a
	ld	a, d
	ld	(_sight + \low + 1), a
	ld	a, l
	ld	(_sight + \high), a
	ld	a, h
	ld	(_sight + \high + 1), a
	.endm
_F_AimSight:
	ld	iy, 0
	add	iy, sp
	push	ix
	ld	ix, (iy + 6)
	ld	iy, (iy + 3)
	axis	MOBJ_X, 0, VIEW_X1, VIEW_X2, MORE_X1, MORE_X2, START_X, DELTA_X, LEFT, RIGHT
	axis	MOBJ_X + 4, 4, VIEW_Y1, VIEW_Y2, MORE_Y1, MORE_Y2, START_Y, DELTA_Y, BOTTOM, TOP
	pop	ix
	ld	hl, (_los + LOS_DELTA + 4)	; dx = 0 if dy is
	ld	a, (_los + LOS_DELTA + 7)
	ld	de, 0
	or	a, a
	ret	nz
	adc	hl, de
	ret	nz
	ld	(_sight + DELTA_X), hl
	ret


; uint8_t F_CrossTree(uint16_t node): 1 if nothing below that node blocks the line of sight
	.section .text._F_CrossTree, "ax", @progbits
	.global	_F_CrossTree
	.macro	side x, y, morex, morey, linedx=NODE_DX, linedy=NODE_DY	; a = which side of node (or line) iy that end is on
	ld	hl, (iy + \linedx)
	ld	de, (iy + \linedy)
	ld	a, h
	or	a, l
	jr	z, 11f
	ld	a, d
	or	a, e
	jr	z, 12f
	ld	(dx_), hl
	ld	(dy_), de
	ld	hl, (_sight + \y)
	ld	de, (iy + NODE_Y)
	or	a, a
	sbc	hl, de
	ld	(a_), hl
	ld	hl, (_sight + \x)
	ld	de, (iy + NODE_X)
	or	a, a
	sbc	hl, de
	ld	(b_), hl
	call	compare
	jr	19f
11:	ld	c, d			; vertical line: 1 if (x <= node x) is (dy > 0)
	ld	hl, (_sight + \x)
	ld	de, (iy + NODE_X)
	ld	a, (_sight + \morex)
	jr	13f
12:	ld	a, h			; horizontal line: 1 if (y <= node y) is (dx < 0)
	cpl
	ld	c, a
	ld	hl, (_sight + \y)
	ld	de, (iy + NODE_Y)
	ld	a, (_sight + \morey)
13:	ld	b, a
	or	a, a
	sbc	hl, de
	ld	a, h
	or	a, l
	jr	nz, 14f
	ld	a, b
	or	a, a
	ld	a, 2
	jr	z, 19f
14:	ld	a, h
	xor	a, c
	rlca
	and	a, 1
19:
	.endm

_F_CrossTree:
	push	ix
	ld	hl, 6
	add	hl, sp
	ld	bc, (hl)
	call	cross
	pop	ix
	ret

cross:					; node or leaf bc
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
	sbc	hl, de			; * 28
	ld	de, (_nodes)
	add	hl, de
	push	hl
	pop	iy
	side	VIEW_X1, VIEW_Y1, MORE_X1, MORE_Y1
	and	a, 1
	push	af
	side	VIEW_X2, VIEW_Y2, MORE_X2, MORE_Y2
	pop	bc
	cp	a, b
	jr	nz, both_sides
	add	a, a
	ld	de, 0
	ld	e, a
	add	iy, de
	ld	bc, (iy + NODE_CHILDREN)
	jp	cross
both_sides:
	ld	a, b
	add	a, a
	ld	de, 0
	ld	e, a
	lea	hl, iy + NODE_CHILDREN
	add	hl, de
	ld	bc, (hl)
	xor	a, 2
	ld	e, a
	lea	hl, iy + NODE_CHILDREN
	add	hl, de
	push	hl
	call	cross
	pop	hl
	or	a, a
	ret	z
	ld	bc, (hl)
	jp	cross

leaf:
	res	7, b
	ld	a, b
	cp	a, 0x7f
	jr	nz, 1f
	ld	a, c
	inc	a
	jr	nz, 1f
	ld	b, a			; -1 is leaf 0
	ld	c, a
1:	or	a, a
	sbc	hl, hl
	ld	h, b
	ld	l, c
	push	hl
	pop	de
	add	hl, hl
	add	hl, hl
	add	hl, hl
	or	a, a
	sbc	hl, de			; * 7
	ld	de, (__g_subsectors)
	add	hl, de
	inc	hl
	inc	hl
	inc	hl
	ld	b, (hl)			; lines, always below 256
	inc	hl
	inc	hl
	ld	de, 0
	ld	e, (hl)
	inc	hl
	ld	d, (hl)
	ex	de, hl
	push	hl
	add	hl, hl
	add	hl, hl
	add	hl, hl
	pop	de
	add	hl, de
	add	hl, hl			; * 18
	ld	de, (__g_segs)
	add	hl, de
	push	hl
	pop	ix
	inc	b
	jr	next_line

	.macro	outside box, view	; skips the line if box > view, or the reverse
	ld	hl, (iy + \box)
	ld	de, (_sight + \view)
	or	a, a
	.endm
line_loop:
	ld	hl, 0
	ld	l, (ix + SEG_LINE)
	ld	a, (ix + SEG_LINE + 1)
	and	a, 0x3f			; the rest is bit 8 of the sector numbers
	ld	h, a
	add	hl, hl
	add	hl, hl
	ex	de, hl
	or	a, a
	sbc	hl, hl
	add	hl, de
	add	hl, hl
	add	hl, hl
	add	hl, hl
	add	hl, de			; * 36
	ld	de, (__g_lines)
	add	hl, de
	push	hl
	pop	iy
	ld	hl, (iy + LINE_VALIDCOUNT)
	ld	de, (_validcount)
	or	a, a
	sbc.s	hl, de
	jr	z, skip_line
	ld	(iy + LINE_VALIDCOUNT), e
	ld	(iy + LINE_VALIDCOUNT + 1), d
	; shortcut: assumes that the map is less than 32768 units wide and high, true for Episodes 1 and 2
	outside	LINE_BBOX + 4, RIGHT
	sbc.s	hl, de
	jr	z, 1f
	jp	p, skip_line
1:	outside	LINE_BBOX + 6, LEFT
	sbc.s	hl, de
	jp	m, skip_line
	outside	LINE_BBOX + 2, TOP
	sbc.s	hl, de
	jr	z, 1f
	jp	p, skip_line
1:	outside	LINE_BBOX + 0, BOTTOM
	sbc.s	hl, de
	jp	m, skip_line
	jr	check_line
skip_line:
	lea	ix, ix + SEG_SIZE
next_line:
	djnz	line_loop
	ld	a, 1
	ret

	.macro	end_side x, y		; a = side of the line of sight that this end of line iy is on
	ld	hl, (iy + \y)
	ld	de, (_sight + START_Y)
	or	a, a
	sbc	hl, de
	ld	(a_), hl
	ld	hl, (iy + \x)
	ld	de, (_sight + START_X)
	or	a, a
	sbc	hl, de
	ld	(b_), hl
	call	compare
	.endm
check_line:
	push	bc
	call	sight_line
	pop	bc
	or	a, a
	jp	nz, skip_line
	ld	(_sight_blocker), ix
	ret


; a = 1 if line iy does not block the line of sight, where ix is its seg. Keeps ix.
sight_line:
	ld	a, 1
	ld	(solid), a
	bit	TWOSIDED_BIT, (iy + LINE_FLAGS)
	jr	z, sides
	ld	(line), iy
	ld	h, (ix + SEG_FRONTSECTOR)
	ld	l, 52				; sizeof(sector_t)
	mlt	hl
	ld	de, (__g_sectors)
	add	hl, de
	bit	6, (ix + SEG_LINE + 1)		; bit 8 of the sector number
	jr	z, 1f
	ld	bc, 256 * 52
	add	hl, bc
1:	push	hl
	ld	h, (ix + SEG_BACKSECTOR)
	ld	l, 52
	mlt	hl
	add	hl, de
	bit	7, (ix + SEG_LINE + 1)
	jr	z, 1f
	ld	bc, 256 * 52
	add	hl, bc
1:	push	hl
	pop	iy
	ld	bc, (iy + FLOOR)
	ld	de, (iy + CEILING)
	pop	iy
	ld	hl, (iy + FLOOR)
	or	a, a
	sbc	hl, bc
	jr	nz, 1f
	ld	hl, (iy + CEILING)
	sbc	hl, de
	jp	z, clear			; the same on both sides
	xor	a, a
	sbc	hl, hl				; for the sign
1:	jp	m, 1f
	ld	bc, (iy + FLOOR)
1:	ld	hl, (iy + CEILING)
	or	a, a
	sbc	hl, de
	jp	p, 1f
	ld	de, (iy + CEILING)
1:	ld	iy, (line)
	ld	hl, 0				; bc = the higher floor, de = the lower ceiling
	add	hl, bc
	or	a, a
	sbc	hl, de
	jp	p, sides
	xor	a, a
	ld	(solid), a

sides:	; does the line cross the line of sight?
	ld	hl, (_sight + DELTA_X)
	ld	(dx_), hl
	ld	de, (_sight + DELTA_Y)
	ld	(dy_), de
	ld	a, h
	or	a, l
	jr	z, 1f
	ld	a, d
	or	a, e
	jr	z, 1f
	end_side 0, 2
	push	af
	end_side 4, 6
	pop	bc
	cp	a, b
	jp	z, clear
	jr	2f
1:	push	iy				; horizontal, vertical or very short
	call	_P_LineCrossesSight
	pop	iy
	ld	a, l
	or	a, a
	jp	z, clear
2:	side	VIEW_X1, VIEW_Y1, MORE_X1, MORE_Y1, LINE_DX, LINE_DY
	push	af
	side	VIEW_X2, VIEW_Y2, MORE_X2, MORE_Y2, LINE_DX, LINE_DY
	pop	bc
	cp	a, b
	jr	z, clear
	ld	a, (solid)
	xor	a, 1
	ret	z
	push	ix
	push	iy
	call	_P_SightGap
	pop	de
	pop	de
	ld	a, l
	ret
clear:
	ld	a, 1
	ret
	.section .bss._sight_line_work, "aw", @nobits
solid:	.space	1
line:	.space	3

; uint8_t F_SightLine(const line_t *line, const seg_t *seg): the above for C
	.section .text._F_CrossTree, "ax", @progbits
	.global	_F_SightLine
_F_SightLine:
	ld	iy, 0
	add	iy, sp
	push	ix
	ld	ix, (iy + 6)
	ld	iy, (iy + 3)
	call	sight_line
	pop	ix
	ret

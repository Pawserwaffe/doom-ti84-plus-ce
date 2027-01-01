; Which side of a line or a tree node is a point on? Next to the code for walls: it starts with finding those.
	.assume	adl=1

	.section .bss._side_work, "aw", @nobits
	.global	_side_x8, _side_y8, _side_dx, _side_dy
_side_x8:	.space	3			; 24.8 position relative to the line
_side_y8:	.space	3
_side_dx:	.space	3
_side_dy:	.space	3
low_x:	.space	1
low_y:	.space	1

	.equ	LINE_DX, 8
	.equ	LINE_DY, 10

; a = 1 if _side_y8 * _side_dx >= _side_x8 * _side_dy, else 0. _side_dx and _side_dy are 16 bit and not 0. Keeps iy.
	.section .text._play_side, "ax", @progbits
	.macro	magnitude from, low, step	; hl = abs(from) >> 8, low = its lowest byte, bc = abs(step)
	ld	hl, (\step)
	bit	7, h
	jr	z, 1f
	ex	de, hl
	or	a, a
	sbc	hl, hl
	sbc	hl, de
1:	push	hl
	ld	hl, (\from)
	ld	a, (\from + 2)
	rla
	jr	nc, 1f
	ex	de, hl
	or	a, a
	sbc	hl, hl
	sbc	hl, de
1:	ld	(\from), hl
	ld	a, l
	ld	(\low), a
	ld	de, (\from + 1)
	pop	bc
	.endm
	.macro	fraction low			; hl = low * bc >> 8, a = its lowest byte
	ld	a, (\low)
	or	a, a
	sbc	hl, hl
	ld	h, a
	ld	l, b
	mlt	hl
	ld	b, a
	mlt	bc
	ld	a, c
	ld	e, b
	ld	bc, 0
	ld	c, e
	add	hl, bc
	.endm
	.global	_F_Side
_F_Side:				; the same, but the caller wants 1 for 0 >= 0
	ld	hl, (_side_y8)
	ld	de, 0
	or	a, a
	adc	hl, de
	jr	nz, side
	ld	hl, (_side_x8)
	adc	hl, de
	jr	nz, side
	ld	a, 1
	ret
side:
	ld	a, (_side_y8 + 2)
	ld	hl, _side_dx + 1
	xor	a, (hl)
	ld	c, a
	ld	a, (_side_x8 + 2)
	ld	hl, _side_dy + 1
	xor	a, (hl)
	ld	b, a
	xor	a, c
	jp	p, 1f
	ld	a, b
	rlca
	and	a, 1
	ret
1:	push	bc
	magnitude _side_y8, low_y, _side_dx
	push	bc
	call	_F_Multiply
	push	af
	push	hl
	magnitude _side_x8, low_x, _side_dy
	push	bc
	call	_F_Multiply
	; de = first product, hl = second, their lowest bytes on the stack and in a
	ld	c, a
	exx
	pop	bc			; bc' = abs(dy)
	exx
	pop	de
	pop	af
	sub	a, c
	ld	c, a
	ex	de, hl
	sbc	hl, de			; hl and c = first - second
	jp	c, second_larger
	ld	de, 255
	sbc	hl, de
	add	hl, de
	jr	c, close
	pop	hl
	pop	bc
	ld	a, b
	cpl				; first is larger: 1 if positive
	rlca
	and	a, 1
	ret
second_larger:
	ld	de, 255
	add	hl, de
	jr	nc, 1f
	or	a, a
	sbc	hl, de
	jr	close
1:
	pop	hl
	pop	bc
	ld	a, b
	rlca
	and	a, 1
	ret
close:					; undecided: add the products of the lowest bytes
	push	hl
	dec	sp
	ld	hl, 0
	add	hl, sp
	ld	(hl), c
	pop	de			; de = first - second
	inc	sp
	exx
	fraction low_x
	pop	bc			; abs(dx)
	push	hl
	push	af
	fraction low_y
	pop	bc			; b = lowest byte of the other
	sub	a, b
	pop	bc
	sbc	hl, bc
	ld	c, a			; hl and c = first - second
	push	hl
	exx
	pop	hl
	add	hl, de
	push	hl
	exx
	pop	hl
	ld	a, c
	pop	bc
	ld	c, a
	ld	de, 0
	or	a, a
	adc	hl, de
	jr	nz, 1f
	ld	a, c
	or	a, a
	ld	a, 1
	ret	z			; equal
	; hl is 0 and there is a rest: first is larger
	ld	a, b
	cpl
	rlca
	and	a, 1
	ret
1:	jp	m, 2f
	ld	a, b
	cpl
	rlca
	and	a, 1
	ret
2:	ld	a, b
	rlca
	and	a, 1
	ret

; uint8_t F_LineSide(fixed_t x, fixed_t y, const line_t *line): P_PointOnLineSide, neither dx nor dy may be 0
	.section .text._F_LineSide, "ax", @progbits
	.global	_F_LineSide
_F_LineSide:
	ld	iy, 0
	add	iy, sp
	ld	bc, (iy + 4)
	ld	hl, (iy + 10)
	ld	iy, (iy + 15)
	ld	de, (iy + 1)		; v1.y << 8
	ld	e, 0
	or	a, a
	sbc	hl, de
	ld	(_side_y8), hl
	ld	hl, (iy - 1)
	ld	l, 0
	ex	de, hl
	push	bc
	pop	hl
	or	a, a
	sbc	hl, de
	ld	(_side_x8), hl
	ld	hl, (iy + LINE_DX)
	ld	(_side_dx), hl
	ld	hl, (iy + LINE_DY)
	ld	(_side_dy), hl
	jp	_F_Side


; uint8_t F_TraceSide(fixed_t x, fixed_t y, const divline_t *line): P_PointOnDivlineSide, for a dx and dy of which
; the whole parts are not 0
	.section .bss._trace_work, "aw", @nobits
difference: .space 4
	.section .text._F_TraceSide, "ax", @progbits
	.global	_F_TraceSide
_F_TraceSide:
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
	ld	hl, (difference + 1)
	ld	(_side_x8), hl
	ld	hl, (iy + 9)
	ld	de, (ix + 4)
	or	a, a
	sbc	hl, de
	ld	(difference), hl
	ld	a, (iy + 12)
	sbc	a, (ix + 7)
	ld	(difference + 3), a
	ld	hl, (difference + 1)
	ld	(_side_y8), hl
	ld	hl, (ix + 10)
	ld	(_side_dx), hl
	ld	hl, (ix + 14)
	ld	(_side_dy), hl
	pop	ix
	jp	side


; uint16_t F_FindLeaf(uint16_t node, fixed_t x, fixed_t y): the leaf below node that the point is in
	.equ	NODE_DX, 4
	.equ	NODE_DY, 6
	.equ	NODE_CHILDREN, 24
	.section .bss._leaf_work, "aw", @nobits
point_x: .space	3			; position >> 8
point_y: .space	3
	.section .text._F_FindLeaf, "ax", @progbits
	.global	_F_FindLeaf, _F_NodeSide
_F_FindLeaf:
	ld	iy, 0
	add	iy, sp
	ld	hl, (iy + 7)
	ld	(point_x), hl
	ld	hl, (iy + 13)
	ld	(point_y), hl
	ld	bc, (iy + 3)
find:
	or	a, a
	sbc	hl, hl
	ld	h, b
	ld	l, c
	bit	7, h
	ret	nz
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
	call	node_side
	add	a, a
	ld	de, 0
	ld	e, a
	add	iy, de
	ld	bc, (iy + NODE_CHILDREN)
	jr	find

; uint8_t F_NodeSide(fixed_t x, fixed_t y, const mapnode_t *node): R_PointOnSide
_F_NodeSide:
	ld	iy, 0
	add	iy, sp
	ld	hl, (iy + 4)
	ld	(point_x), hl
	ld	hl, (iy + 10)
	ld	(point_y), hl
	ld	iy, (iy + 15)
	jr	node_side
	.global	_F_ViewSide			; for ce/viewtree.s: a = the side of node iy that the view is on, keeps iy
_F_ViewSide:
	ld	hl, (_viewx + 1)
	ld	(point_x), hl
	ld	hl, (_viewy + 1)
	ld	(point_y), hl
node_side:
	ld	hl, (iy + NODE_DX)
	ld	de, (iy + NODE_DY)
	ld	a, h
	or	a, l
	jr	z, vertical
	ld	a, d
	or	a, e
	jr	z, horizontal
	ld	(_side_dx), hl
	ld	(_side_dy), de
	ld	hl, (iy + 1)		; y << 8
	ld	l, 0
	ex	de, hl
	ld	hl, (point_y)
	or	a, a
	sbc	hl, de
	ld	(_side_y8), hl
	ld	hl, (iy - 1)
	ld	l, 0
	ex	de, hl
	ld	hl, (point_x)
	or	a, a
	sbc	hl, de
	ld	(_side_x8), hl
	jp	side
vertical:				; whole part of x <= node x ? dy > 0 : dy < 0
	ld	c, d
	ld	hl, (iy + 0)
	ld	de, (point_x + 1)
	jr	1f
horizontal:				; whole part of y <= node y ? dx < 0 : dx > 0
	ld	a, h
	cpl
	ld	c, a
	ld	hl, (iy + 2)
	ld	de, (point_y + 1)
1:	or	a, a
	sbc.s	hl, de
	ld	a, h
	cpl				; bit 7 = 1 if the point is not beyond the node
	xor	a, c
	rlca
	and	a, 1
	ret

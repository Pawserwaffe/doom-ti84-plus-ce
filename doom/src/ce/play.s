; Game logic that runs for every object or line in every tic. Runs from flash.
; The layouts are asserted in p_tick.c and p_sight.c. C functions return boolean in l.
	.assume	adl=1

	.section .bss._play_work, "aw", @nobits
near:	.space	12			; rounded _g_tmbbox: top, bottom, left, right

	.equ	MOBJ_FLAGS, 87
	.equ	THINKER_NEXT, 3
	.equ	THINKER_FUNCTION, 6
	.equ	MOBJ_Z, 17
	.equ	MOBJ_FLOORZ, 45
	.equ	MOBJ_MOMX, 65
	.equ	MOBJ_MOMZ, 73
	.equ	MOBJ_TICS, 82

; void F_RunThinkers(thinker_t *cap): calls all of them, except those that would only count a tic
	.section .text._F_RunThinkers, "ax", @progbits
	.global	_F_RunThinkers
_F_RunThinkers:
	ld	hl, 3
	add	hl, sp
	ld	hl, (hl)
	push	ix
	push	hl
	pop	ix
	ld	(ix + THINKER_FUNCTION), hl	; anything but 0, to stop there
	ld	iy, (ix + THINKER_NEXT)
	ld	de, 0
	or	a, a
	jr	2f
1:	ld	iy, (iy + THINKER_NEXT)
2:	ld	hl, (iy + THINKER_FUNCTION)
	adc	hl, de
	jr	z, 1b
	ld	bc, _P_MobjThinker
	sbc	hl, bc
	jr	z, mobj
	add	hl, bc
	ld	bc, _P_MobjBrainlessThinker
	or	a, a
	sbc	hl, bc
	jr	z, count_tic
	add	hl, bc
	lea	bc, ix + 0
	or	a, a
	sbc	hl, bc
	jr	z, all_done
	add	hl, bc
	jr	run
mobj:
	ld	hl, (iy + MOBJ_MOMX)	; not moving?
	adc	hl, de
	jr	nz, run_mobj
	ld	hl, (iy + MOBJ_MOMX + 3)
	adc	hl, de
	jr	nz, run_mobj
	ld	hl, (iy + MOBJ_MOMX + 5)
	adc	hl, de
	jr	nz, run_mobj
	ld	hl, (iy + MOBJ_MOMZ)
	adc	hl, de
	jr	nz, run_mobj
	ld	a, (iy + MOBJ_MOMZ + 3)
	or	a, a
	jr	nz, run_mobj
	ld	hl, (iy + MOBJ_Z)
	ld	bc, (iy + MOBJ_FLOORZ)
	sbc	hl, bc
	jr	nz, run_mobj
	ld	a, (iy + MOBJ_Z + 3)
	cp	a, (iy + MOBJ_FLOORZ + 3)
	jr	nz, run_mobj
	ld	a, (__g_respawnmonsters)
	or	a, a
	jr	nz, run_mobj
	bit	0, (iy + MOBJ_FLAGS + 3)	; MF_SKULLFLY?
	jr	nz, run_mobj
count_tic:
	ld	a, (iy + MOBJ_TICS)
	and	a, (iy + MOBJ_TICS + 1)
	inc	a
	jp	z, 1b			; -1 is forever
	ld	hl, (iy + MOBJ_TICS)
	dec	hl
	ld	a, h
	or	a, l
	jr	z, run_thinker		; the next state starts now
	ld	(iy + MOBJ_TICS), l
	ld	(iy + MOBJ_TICS + 1), h
	or	a, a
	jp	1b
run_thinker:
run_mobj:
	ld	hl, (iy + THINKER_FUNCTION)
run:
	ld	bc, (iy + THINKER_NEXT)
	push	bc
	push	iy
	call	jump
	pop	de
	pop	iy
	ld	de, 0
	or	a, a
	jp	2b
all_done:
	pop	ix
	ret
jump:
	jp	(hl)


; What a thing at some place touches. uint8_t F_SetBox(const mobj_t *thing, fixed_t x, fixed_t y) has to come
; first: it sets _g_tmbbox and the map blocks to look in. All radii are whole and below 128, and the map is less
; than 32768 units and 256 blocks wide and high, true for Episode 1.
	.equ	TMTOP, 0
	.equ	TMBOTTOM, 4
	.equ	TMLEFT, 8
	.equ	TMRIGHT, 12
	.equ	MOBJ_X, 9
	.equ	MOBJ_Y, 13
	.equ	MOBJ_BNEXT, 36
	.equ	MOBJ_RADIUS, 57
	.equ	TOUCHABLE, 7			; MF_SPECIAL | MF_SOLID | MF_SHOOTABLE
	.equ	MAX_CROSSED, 16
	.section .bss._box_work, "aw", @nobits
	.global	_lines_known
_lines_known: .space 1			; if crossed is complete for this box. Lines never move
box_x:	.space	4
box_y:	.space	4
box_thing: .space 3
box_radius: .space 1
lines_x: .space	2			; first block, and the one after the last
lines_y: .space	2
things_x: .space 2
things_y: .space 2
block_x: .space	1
block_y: .space	1
function: .space 3
shifted: .space	3
crossed_count: .space 1
crossed: .space	3 * MAX_CROSSED

	.section .text._F_SetBox, "ax", @progbits
	.global	_F_SetBox
	.macro	same at, box			; carry is 0
	ld	hl, (iy + \at)
	ld	de, (\box)
	sbc	hl, de
	jr	nz, new_box
	ld	hl, (iy + \at + 1)
	ld	de, (\box + 1)
	sbc	hl, de
	jr	nz, new_box
	.endm
	.macro	block_range from, origin, size, lines, things	; from = low edge, high edge in hl >> 8
	push	hl
	ld	de, (\origin + 1)
	or	a, a
	sbc	hl, de
	push	hl
	ld	bc, (\size)
	call	last_block
	ld	(\lines + 1), a
	pop	hl
	ld	de, 32 * 256			; MAXRADIUS
	add	hl, de
	call	last_block
	ld	(\things + 1), a
	ld	hl, (\from + 1)
	ld	de, (\origin + 1)
	or	a, a
	sbc	hl, de
	push	hl
	call	first_block
	ld	(\lines), a
	pop	hl
	ld	de, 32 * 256
	or	a, a
	sbc	hl, de
	call	first_block
	ld	(\things), a
	pop	hl
	.endm
	.macro	round_up to			; near = hl >> 8, one more if there is a fraction in a or l
	ld	(shifted), hl
	or	a, l
	ld	hl, (shifted + 1)
	jr	z, 1f
	inc	hl
1:	ld	(near + \to), hl
	.endm
_F_SetBox:
	ld	iy, 0
	add	iy, sp
	ld	a, (_lines_known)
	or	a, a
	jr	z, new_box
	same	6, box_x
	same	12, box_y
	ld	iy, (iy + 3)
	ld	(box_thing), iy
	ld	a, (box_radius)
	cp	a, (iy + MOBJ_RADIUS + 2)
	ret	z
	ld	iy, 0
	add	iy, sp
new_box:
	xor	a, a
	ld	(_lines_known), a
	lea	hl, iy + 6
	ld	de, box_x
	ld	bc, 4
	ldir
	lea	hl, iy + 12
	ld	c, 4
	ldir
	ld	hl, (iy + 3)
	ld	(box_thing), hl
	ld	c, MOBJ_RADIUS + 2
	add	hl, bc
	ld	a, (hl)
	ld	(box_radius), a

	ld	a, (iy + 6)
	ld	(__g_tmbbox + TMLEFT), a
	ld	(__g_tmbbox + TMRIGHT), a
	ld	hl, (iy + 7)
	ld	a, (box_radius)
	ld	de, 0
	ld	d, a
	or	a, a
	sbc	hl, de
	ld	(__g_tmbbox + TMLEFT + 1), hl
	add	hl, de
	add	hl, de
	ld	(__g_tmbbox + TMRIGHT + 1), hl
	block_range __g_tmbbox + TMLEFT, __g_bmaporgx, __g_bmapwidth, lines_x, things_x
	ld	a, (iy + 6)
	round_up 9
	ld	hl, (__g_tmbbox + TMLEFT + 2)
	ld	(near + 6), hl

	ld	a, (iy + 12)
	ld	(__g_tmbbox + TMBOTTOM), a
	ld	(__g_tmbbox + TMTOP), a
	ld	hl, (iy + 13)
	ld	a, (box_radius)
	ld	de, 0
	ld	d, a
	or	a, a
	sbc	hl, de
	ld	(__g_tmbbox + TMBOTTOM + 1), hl
	add	hl, de
	add	hl, de
	ld	(__g_tmbbox + TMTOP + 1), hl
	block_range __g_tmbbox + TMBOTTOM, __g_bmaporgy, __g_bmapheight, lines_y, things_y
	ld	a, (iy + 12)
	round_up 0
	ld	hl, (__g_tmbbox + TMBOTTOM + 2)
	ld	(near + 3), hl
	ret
first_block:				; a = the block of hl >> 8, at least 0
	add	hl, hl
	ld	a, 0
	ret	c
	ld	(shifted), hl
	ld	a, (shifted + 2)
	ret
last_block:				; a = the block after that of hl >> 8, at most c
	add	hl, hl
	ld	a, 0
	ret	c
	ld	(shifted), hl
	ld	a, (shifted + 2)
	cp	a, c
	jr	c, 1f
	ld	a, c
	ret
1:	inc	a
	ret


; boolean F_ThingsNear(boolean func(mobj_t *)): calls it for the other things that the box may touch, until false
	.section .text._F_ThingsNear, "ax", @progbits
	.global	_F_ThingsNear
	.macro	too_far	position, center	; next thing if they can't touch. Keeps bc = both radii * 256
	ld	hl, (iy + \position + 1)
	ld	de, (\center + 1)
	or	a, a
	sbc	hl, de
	jp	p, 1f
	ex	de, hl
	or	a, a
	sbc	hl, hl
	sbc	hl, de
1:	scf
	sbc	hl, bc
	jp	p, next_thing
	.endm
_F_ThingsNear:
	ld	hl, 3
	add	hl, sp
	ld	hl, (hl)
	ld	(function), hl
	ld	a, (things_x)
things_column:
	ld	(block_x), a
	ld	hl, things_x + 1
	cp	a, (hl)
	jp	nc, no_more
	ld	a, (things_y)
things_block:
	ld	(block_y), a
	ld	hl, things_y + 1
	cp	a, (hl)
	jp	nc, 2f
	ld	hl, (__g_bmapwidth)
	ld	h, a
	mlt	hl
	ld	bc, 0
	ld	a, (block_x)
	ld	c, a
	add	hl, bc
	push	hl
	pop	bc
	add	hl, hl
	add	hl, bc
	ld	bc, (__g_blocklinks)
	add	hl, bc
	ld	iy, (hl)
	jr	1f
next_thing:
	ld	iy, (iy + MOBJ_BNEXT)
1:	lea	hl, iy + 0
	add	hl, de
	or	a, a
	sbc	hl, de
	jp	z, block_done
	ld	a, (iy + MOBJ_FLAGS)
	and	a, TOUCHABLE
	jr	z, next_thing
	ld	a, (box_radius)
	add	a, (iy + MOBJ_RADIUS + 2)
	ld	bc, 0
	ld	b, a
	too_far	MOBJ_X, box_x
	too_far	MOBJ_Y, box_y
	lea	hl, iy + 0
	ld	de, (box_thing)
	or	a, a
	sbc	hl, de
	jr	z, next_thing
	push	iy
	push	iy
	call	jump_near
	pop	de
	pop	iy
	ld	a, l
	or	a, a
	jp	nz, next_thing
	ret				; hl = false
block_done:
	ld	a, (block_y)
	inc	a
	jp	things_block
2:	ld	a, (block_x)
	inc	a
	jp	things_column
no_more:
	ld	hl, 1
	ret
jump_near:
	ld	hl, (function)
	jp	(hl)


; boolean F_LinesNear(boolean func(line_t *)): calls it for the lines that cross the box, until it returns false
	.equ	LINE_DX, 8
	.equ	LINE_DY, 10
	.equ	LINE_BBOX, 16
	.equ	LINE_VALIDCOUNT, 28
	.section .text._F_LinesNear, "ax", @progbits
	.global	_F_LinesNear
	.macro	corner	x, y			; a = side of line iy that this corner of the box is on
	ld	hl, (__g_tmbbox + \x + 1)
	ld	de, (iy - 1)
	ld	e, 0
	or	a, a
	sbc	hl, de
	ld	(_side_x8), hl
	ld	hl, (__g_tmbbox + \y + 1)
	ld	de, (iy + 1)
	ld	e, 0
	or	a, a
	sbc	hl, de
	ld	(_side_y8), hl
	call	_F_Side
	.endm
_F_LinesNear:
	ld	hl, 3
	add	hl, sp
	ld	hl, (hl)
	ld	(function), hl
	ld	a, (_lines_known)
	or	a, a
	jr	z, search
	ld	a, (crossed_count)
	ld	hl, crossed
1:	or	a, a
	jp	z, no_more
	push	af
	push	hl
	ld	hl, (hl)
	push	hl
	call	jump_near
	pop	de
	ld	a, l
	pop	hl
	pop	bc
	or	a, a
	jr	z, 2f
	inc	hl
	inc	hl
	inc	hl
	ld	a, b
	dec	a
	jr	1b
2:	sbc	hl, hl
	ret

search:
	xor	a, a
	ld	(crossed_count), a
	ld	a, (lines_x)
lines_column:
	ld	(block_x), a
	ld	hl, lines_x + 1
	cp	a, (hl)
	jr	c, 1f
	ld	a, (crossed_count)
	cp	a, MAX_CROSSED + 1
	jp	nc, no_more
	ld	a, 1
	ld	(_lines_known), a
	jp	no_more
1:	ld	a, (lines_y)
lines_block:
	ld	(block_y), a
	ld	hl, lines_y + 1
	cp	a, (hl)
	jr	c, 1f
	ld	a, (block_x)
	inc	a
	jr	lines_column
1:	ld	hl, (__g_bmapwidth)
	ld	h, a
	mlt	hl
	ld	bc, 0
	ld	a, (block_x)
	ld	c, a
	add	hl, bc
	add	hl, hl
	ld	de, (__g_blockmap)
	add	hl, de
	ld	c, (hl)
	inc	hl
	ld	b, (hl)
	ld	hl, (__g_blockmaplump)
	inc	hl			; skips the 0 at the start
	inc	hl
	add	hl, bc
	add	hl, bc
	jr	next_near
skip_near:
	pop	hl
next_near:
	ld	bc, 0
	ld	c, (hl)
	inc	hl
	ld	b, (hl)
	inc	hl
	ld	a, c
	and	a, b
	inc	a
	jr	nz, 1f
	ld	a, (block_y)
	inc	a
	jr	lines_block
1:	push	hl
	push	bc
	pop	hl
	add	hl, hl
	add	hl, hl
	push	hl
	pop	de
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
	jr	z, skip_near
	ld	(iy + LINE_VALIDCOUNT), e
	ld	(iy + LINE_VALIDCOUNT + 1), d
	ld	hl, (iy + LINE_BBOX + 4)	; left >= right side of the box
	ld	de, (near + 9)
	or	a, a
	sbc.s	hl, de
	jp	p, skip_near
	ld	hl, (near + 6)			; left side of the box >= right
	ld	de, (iy + LINE_BBOX + 6)
	or	a, a
	sbc.s	hl, de
	jp	p, skip_near
	ld	hl, (iy + LINE_BBOX + 2)
	ld	de, (near + 0)
	or	a, a
	sbc.s	hl, de
	jp	p, skip_near
	ld	hl, (near + 3)
	ld	de, (iy + LINE_BBOX + 0)
	or	a, a
	sbc.s	hl, de
	jp	p, skip_near

	ld	hl, (iy + LINE_DX)		; P_BoxOnLineSide. A line along an axis does cross
	ld	de, (iy + LINE_DY)
	ld	a, h
	or	a, l
	jp	z, crosses
	ld	a, d
	or	a, e
	jp	z, crosses
	ld	(_side_dx), hl
	ld	(_side_dy), de
	ld	a, h
	xor	a, d
	jp	m, falling
	corner	TMRIGHT, TMBOTTOM
	push	af
	corner	TMLEFT, TMTOP
	jr	1f
falling:
	corner	TMLEFT, TMBOTTOM
	push	af
	corner	TMRIGHT, TMTOP
1:	pop	bc
	cp	a, b
	jp	z, skip_near
crosses:
	ld	a, (crossed_count)
	cp	a, MAX_CROSSED
	jr	nc, 1f
	ld	bc, 3
	ld	b, a
	mlt	bc
	ld	hl, crossed
	add	hl, bc
	ld	(hl), iy
	jr	2f
1:	ld	a, MAX_CROSSED			; too many, but that is no problem
2:	inc	a
	ld	(crossed_count), a
	push	iy
	call	jump_near
	pop	de
	ld	a, l
	or	a, a
	jp	nz, skip_near
	pop	de
	ret				; hl = false

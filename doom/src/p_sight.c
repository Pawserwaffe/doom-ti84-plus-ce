/* Emacs style mode select   -*- C++ -*-
 *-----------------------------------------------------------------------------
 *
 *
 *  PrBoom: a Doom port merged with LxDoom and LSDLDoom
 *  based on BOOM, a modified and improved DOOM engine
 *  Copyright (C) 1999 by
 *  id Software, Chi Hoang, Lee Killough, Jim Flynn, Rand Phares, Ty Halderman
 *  Copyright (C) 1999-2000 by
 *  Jess Haas, Nicolas Kalkhof, Colin Phipps, Florian Schulze
 *  Copyright 2005, 2006 by
 *  Florian Schulze, Colin Phipps, Neil Stevens, Andrey Budko
 *  Copyright 2023-2025 by
 *  Frenkel Smeijers
 *
 *  This program is free software; you can redistribute it and/or
 *  modify it under the terms of the GNU General Public License
 *  as published by the Free Software Foundation; either version 2
 *  of the License, or (at your option) any later version.
 *
 *  This program is distributed in the hope that it will be useful,
 *  but WITHOUT ANY WARRANTY; without even the implied warranty of
 *  MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
 *  GNU General Public License for more details.
 *
 *  You should have received a copy of the GNU General Public License
 *  along with this program; if not, write to the Free Software
 *  Foundation, Inc., 59 Temple Place - Suite 330, Boston, MA
 *  02111-1307, USA.
 *
 * DESCRIPTION:
 *      LineOfSight/Visibility checks, uses REJECT Lookup Table.
 *
 *-----------------------------------------------------------------------------*/

#include "d_player.h"
#include "r_main.h"
#include "p_map.h"
#include "p_maputl.h"
#include "p_setup.h"
#include <stddef.h>
#include "ce/fast.h"

#include "globdata.h"


typedef struct {
  fixed_t sightzstart, t2x, t2y;   // eye z of looker
  divline_t strace;                // from t1 to t2
  fixed_t topslope, bottomslope;   // slopes to top and bottom of target
} los_t;


los_t los; // CE: for ce/sight.s


const seg_t __far* sight_blocker; // CE: set by ce/sight.s

// CE: the same for ce/sight.s, which knows the layout of this
sight_t sight;

_Static_assert(offsetof(sight_t, bbox) == 16 && offsetof(sight_t, startx) == 24 && sizeof(sight_t) == 36
	&& offsetof(mapnode_t, children) == 24 && sizeof(mapnode_t) == 28 && offsetof(seg_t, linenum) == 14 && sizeof(seg_t) == 18
	&& offsetof(line_t, bbox) == 16 && offsetof(line_t, validcount) == 28 && sizeof(line_t) == 36
	&& offsetof(los_t, t2x) == 4 && offsetof(los_t, strace) == 12 && offsetof(mobj_t, x) == 9
	&& offsetof(seg_t, frontsectornum) == 16 && offsetof(seg_t, backsectornum) == 17 && sizeof(sector_t) == 52
	&& offsetof(line_t, dx) == 8 && offsetof(line_t, flags) == 26 && ML_TWOSIDED == 4
	&& offsetof(subsector_t, firstline) == 5 && sizeof(subsector_t) == 7, "sight.s needs changing too");


//
// P_DivlineSide
// Returns side 0 (front), 1 (back), or 2 (on).
//

static int8_t P_DivlineSide(fixed_t x, fixed_t y, const divline_t *node)
{
  return
    !node->dx ? x == node->x ? 2 : x <= node->x ? node->dy > 0 : node->dy < 0 :
    !node->dy ? y == node->y ? 2 : y <= node->y ? node->dx < 0 : node->dx > 0 :
    F_CrossSide(x, y, node); // CE: 0 if (y - node->y) * node->dx < (x - node->x) * node->dy, in whole units
}


static uint16_t PUREFUNC P_InterceptVector2(const divline_t *v2, const divline_t *v1)
{
	// CE: v1 is a line, in whole units
	fixed_t a = F_MulWhole((v1->x - v2->x) & ~0xffL, HI16(v1->dy));
	fixed_t b = F_MulWhole((v2->y - v1->y) & ~0xffL, HI16(v1->dx));

	fixed_t num = a + b;

	if (num == 0)
		return 0;

	fixed_t c = F_MulWhole(v2->dx, HI16(v1->dy));
	fixed_t d = F_MulWhole(v2->dy, HI16(v1->dx));

	fixed_t den = c - d;

	if (den == 0 || (den >> 12) == 0)
		return 0;

	fixed_t r = (num << 4) / (den >> 12);
	return (uint32_t)r <= 0xffffu ? r : 0xffffu;
}


// CE: ce/sight.s walks the tree and finds the lines that cross the line of sight. It calls this for those with
// a gap between the sectors. Returns true if the line of sight can go through.

boolean P_SightGap(const line_t __far* line, const seg_t __far* seg)
{
    const sector_t __far* front = &_g_sectors[SEG_FRONTSECTOR(seg)];
    const sector_t __far* back  = &_g_sectors[SEG_BACKSECTOR(seg)];
    divline_t divl;

    divl.x = (fixed_t)line->v1.x<<FRACBITS;
    divl.y = (fixed_t)line->v1.y<<FRACBITS;
    divl.dx = (fixed_t)line->dx<<FRACBITS;
    divl.dy = (fixed_t)line->dy<<FRACBITS;

    uint16_t frac = P_InterceptVector2(&los.strace, &divl);

    if (front->floorheight != back->floorheight)
    {
        fixed_t openbottom = front->floorheight > back->floorheight ? front->floorheight : back->floorheight;
        fixed_t slope = frac != 0 ? ((openbottom - los.sightzstart) >> FRACBITS) * FixedReciprocalSmall(frac) : INT32_MAX;
        if (slope > los.bottomslope)
            los.bottomslope = slope;
    }

    if (front->ceilingheight != back->ceilingheight)
    {
        fixed_t opentop = front->ceilingheight < back->ceilingheight ? front->ceilingheight : back->ceilingheight;
        fixed_t slope = frac != 0 ? ((opentop - los.sightzstart) >> FRACBITS) * FixedReciprocalSmall(frac) : INT32_MAX;
        if (slope < los.topslope)
            los.topslope = slope;
    }

    return los.topslope > los.bottomslope;
}


// CE: for ce/sight.s, if the line of sight is horizontal, vertical or very short.
boolean P_LineCrossesSight(const line_t __far* line)
{
    return P_DivlineSide((fixed_t)line->v1.x<<FRACBITS, (fixed_t)line->v1.y<<FRACBITS, &los.strace)
        != P_DivlineSide((fixed_t)line->v2.x<<FRACBITS, (fixed_t)line->v2.y<<FRACBITS, &los.strace);
}


static uint32_t linearAddress(const void __far* ptr)
{
#if defined _M_I86
	uint32_t seg = D_FP_SEG(ptr);
	uint16_t off = D_FP_OFF(ptr);

	return seg * 16 + off;
#else
	return (uint32_t)ptr;
#endif
}


//
// P_CheckSight
// Returns true
//  if a straight line between t1 and t2 is unobstructed.
// Uses REJECT.
//
// killough 4/20/98: cleaned up, made to use new LOS struct

boolean P_CheckSight(mobj_t __far* t1, mobj_t __far* t2)
{
  static uint32_t prevlat1;
  static uint32_t prevlat2;
  static boolean prevr;

  if (prevlat1 == linearAddress(t1)
   && prevlat2 == linearAddress(t2))
    return prevr;
  prevlat1 = linearAddress(t1);
  prevlat2 = linearAddress(t2);

  // CE: a leaf is in the sector of its first line; this needs no division
  int s1 = SEG_FRONTSECTOR(&_g_segs[t1->subsector->firstline]);
  int s2 = SEG_FRONTSECTOR(&_g_segs[t2->subsector->firstline]);

  // First check for trivial rejection.
  // Determine subsector entries in REJECT table.
  //
  // Check in REJECT table.
  // CE: it starts with the number of the row of each sector, because many are the same

  const byte __far* row = _g_rejectmatrix + _g_numsectors + _g_rejectmatrix[s1] * ((_g_numsectors + 7) >> 3);
  if (row[s2>>3] & (1 << (s2&7)))   // can't possibly be connected
  {
    prevr = false;
    return prevr;
  }

  /* killough 11/98: shortcut for melee situations
   * same subsector? obviously visible
   * cph - compatibility optioned for demo sync, cf HR06-UV.LMP */
  if (t1->subsector == t2->subsector)
  {
    prevr = true;
    return prevr;
  }

  // An unobstructed LOS is possible.
  // Now look from eyes of t1 to any part of t2.

  validcount++;

  los.topslope = (los.bottomslope = t2->z - (los.sightzstart =
                                             t1->z + t1->height -
                                             (t1->height>>2))) + t2->height;
  F_AimSight(t1, t2); // CE


  // the head node is the last node output
  // CE: What blocked it the last time mostly still does.
  const seg_t __far* seg = t1->sightseg;
  if (seg && !F_SightLine(SEG_LINE(seg), seg))
    prevr = false;
  else
  {
    prevr = F_CrossTree(numnodes-1);
    t1->sightseg = prevr ? NULL : sight_blocker;
  }
  return prevr;
}

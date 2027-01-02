#ifndef __FAST__
#define __FAST__

#include <stdint.h>
#include "doomtype.h"

void F_DrawWall(uint8_t *dest, const uint8_t *cmap, const uint8_t *src, uint16_t frac, uint16_t step, uint8_t count);
void F_DrawSimple(uint8_t *dest, const uint8_t *cmap, const uint8_t *src, uint16_t frac, uint16_t step, uint8_t count);
extern void (*wall_drawer)(uint8_t *dest, const uint8_t *cmap, const uint8_t *src, uint16_t frac, uint16_t step, uint8_t count);
extern uint8_t simplewalls; /* 1: high detail draws walls with half the columns, and half the texels in each */
void F_DrawFlat(uint8_t *dest, uint8_t color, uint8_t count);
void F_Unpack(uint8_t *dest, const uint8_t *src, const uint8_t *colors, uint8_t skip, uint8_t count); /* wall.s */

uint16_t F_FracStep(uint32_t scale);
int16_t F_MulHigh(int16_t a, uint32_t b);

/* sight.s */
struct mobj_s;
typedef struct
{
	int24_t x1, y1, x2, y2; /* whole parts of both ends */
	uint8_t morex1, morey1, morex2, morey2; /* if they have a fraction */
	int16_t bbox[4]; /* in whole map units, rounded so that comparing them with a line's box is exact */
	int24_t startx, starty; /* the first end, rounded up */
	int24_t dx, dy; /* whole parts of the difference; dx is 0 if the slow way is needed */
} sight_t;
extern sight_t sight;
uint8_t F_CrossTree(uint16_t node);
uint8_t F_SightLine(const void *line, const void *seg); /* 1 if the line does not block the line of sight */
uint8_t F_CrossSide(int32_t x, int32_t y, const void *divline); /* neither dx nor dy may be 0 */
void F_AimSight(const struct mobj_s *from, const struct mobj_s *to);
uint8_t F_CompareProducts(int16_t a, int16_t dx, int16_t b, int16_t dy); /* 0 if a * dx < b * dy, 1 if greater, 2 if equal */

/* output.s */
void F_ShowWide(uint8_t *lcd, const uint8_t *screen, uint8_t pairs, uint8_t quarter);

/* play.s */
struct thinker_s; struct line_s;
void F_RunThinkers(struct thinker_s *cap);
extern uint8_t lines_known; /* set it to 0 if the lines have changed */
void F_SetBox(const struct mobj_s *thing, int32_t x, int32_t y); /* before the next two; also sets _g_tmbbox */
boolean F_ThingsNear(boolean func(struct mobj_s *)); /* others that may touch the box, until func returns false */
boolean F_LinesNear(boolean func(struct line_s *)); /* lines that cross the box, until func returns false */
uint8_t F_TraceSide(int32_t x, int32_t y, const void *divline); /* the whole parts of dx and dy may not be 0 */
uint8_t F_LineSide(int32_t x, int32_t y, const struct line_s *line); /* neither dx nor dy may be 0 */
uint16_t F_FindLeaf(uint16_t node, int32_t x, int32_t y);
uint8_t F_NodeSide(int32_t x, int32_t y, const void *node);

/* sprite.s */
struct mobj_s;
extern int32_t view_tz, view_tx;
uint8_t F_ThingInView(const struct mobj_s *thing);
uint24_t F_RecipSmall(uint24_t d); /* 0xffffffff / d, for 0x800 <= d < 0x400000 */

/* view.s: 0xffffffff / d, for 0x10000 <= d < 0x80000000 */
uint16_t F_Recip(uint32_t d);

/* math.s */
uint16_t F_SlopeDiv(uint16_t n, uint16_t d);
int32_t F_MulWhole(int32_t v, int16_t w); /* v * w >> 8 */
uint16_t F_DivFraction(uint32_t a, uint32_t b); /* (a << 16) / b, for a < b < 0x40000000 */
void F_DoubleColumns(uint8_t *screen, uint24_t columns);
void F_QuadColumns(uint8_t *screen, uint8_t rows);
void F_StretchRows(uint8_t *lcd, const uint8_t *screen, uint8_t pairs);
int32_t F_Mul16(int16_t a, int16_t b);

/* The high and low 16 bits of a 32 bit variable in memory, without shifting it down. */
#define HI16(v) (((const volatile int16_t *)&(v))[1])
#define LO16(v) (((const volatile uint16_t *)&(v))[0])
/* (v + FRACUNIT - 1) >> FRACBITS */
#define CEIL16(v) ((int16_t)(HI16(v) + (LO16(v) != 0)))

#endif

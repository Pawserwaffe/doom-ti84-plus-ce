#ifndef __B_BENCH__
#define __B_BENCH__

#include <stdint.h>

/* make BENCH=1: replays the start of demo3, then stops with the results in memory (see tools/bench.py). */
#define BENCH_FRAMES 200

/* PHASE(name) charges the time since the previous one to name, and COUNT(name) counts. */
enum { P_OTHER, P_TICS, P_SOUND, P_TREE, P_WALLSETUP, P_WALLS, P_THINGS, P_MASKED, P_WEAPON, P_WIDEN, P_STATUS, P_STRETCH, PHASES };
enum { C_NODES, C_BOXES, C_LEAVES, C_LINES, C_WALLS, C_THINGS, C_SPRITES, C_POSTS, COUNTS };
#if defined BENCH
extern uint32_t bench_counts[COUNTS];
extern uint32_t bench_ticks;
extern uint16_t bench_frames;
void B_Phase(uint8_t phase);
#define PHASE(p) B_Phase(p)
#define COUNT(c) (bench_counts[c]++)
#else
#define PHASE(p) ((void)0)
#define COUNT(c) ((void)0)
#endif

void B_CheckMath(void);
void B_FrameDone(const uint8_t *screen);

#endif

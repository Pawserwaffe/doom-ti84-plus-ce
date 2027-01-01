#if defined BENCH
#include <string.h>
#include <time.h>

#include "b_bench.h"
#include "fast.h"
#include "r_defs.h"
#include "doomdata.h"

int32_t FixedMul(int32_t a, int32_t b);
uint32_t R_PointToAngle3(int32_t x, int32_t y);
uint32_t R_PointToAngleSlow(int32_t x, int32_t y);

extern int32_t viewx, viewy;
extern int16_t rw_distance;
extern uint16_t viewangle16, rw_normalangle;
extern const uint16_t xtoviewangleTable[];
int16_t R_PointToDist(int16_t x, int16_t y);
int16_t R_PointToDistSlow(int16_t x, int16_t y);
int32_t R_ScaleFromGlobalAngle(int16_t x);
int32_t R_ScaleSlow(int16_t x);

uint24_t bench_sums[BENCH_FRAMES];
uint32_t bench_ticks;
uint16_t bench_frames;
uint16_t bench_errors;


/* Compare the assembly math with plain C, for extreme and pseudo-random values. */
void B_CheckMath(void)
{
	static const uint32_t edge[] = { 0, 1, 0xff, 0x100, 0x1ff, 0x200, 0x7fff, 0x8000, 0xffff, 0x10000, 0x18000, 0x7fffff,
		0x800000, 0xffffff, 0x1000000, 0x12345678, 0x7fffffff, 0x80000000, 0x80000001, 0xffff0000, 0xffffffff };
	enum { EDGES = sizeof(edge) / sizeof(*edge) };
	uint32_t seed = 1;

	for (uint24_t i = 0; i < EDGES * EDGES + 1500; i++)
	{
		uint32_t a, b;
		if (i < EDGES * EDGES)
			a = edge[i % EDGES], b = edge[i / EDGES];
		else
		{
			a = seed = seed * 1103515245 + 12345;
			b = seed = seed * 1103515245 + 12345;
			a = (int32_t)a >> (b & 15);
		}

		if (FixedMul(a, b) != (int32_t)(((int64_t)(int32_t)a * (int32_t)b) >> 16))
			bench_errors++;
		if (F_MulHigh(a, b) != (int16_t)(((int64_t)(int16_t)a * (int32_t)b) >> 16))
			bench_errors++;
		uint32_t scale = a & 0x7fffff;
		if (scale != 0 && F_FracStep(scale) != (uint16_t)((uint64_t)0x1ffffff / scale))
			bench_errors++;
		if (a != 0 && F_FracStep(a) != (uint16_t)((uint64_t)0x1ffffff / a))
			bench_errors++;

		uint16_t n16 = a, d16 = b;
		if (F_SlopeDiv(n16, d16) != (n16 >= d16 ? 2048 : (uint16_t)((uint64_t)n16 * 2048 / d16)))
			bench_errors++;
		if (a != 0x80000000 && b != 0x80000000 && R_PointToAngle3(a, b) != R_PointToAngleSlow(a, b))
			bench_errors++;
		if (F_MulWhole(a, b) != (int32_t)(((int64_t)(int32_t)a * (int16_t)b) >> 8))
			bench_errors++;
		uint32_t den = (b & 0x3fffffff) + 1, num = a % den;
		if (den < 0x40000000 && F_DivFraction(num, den) != (uint16_t)(((uint64_t)num << 16) / den))
			bench_errors++;
		if (F_Mul16(a, b) != (int32_t)((int64_t)(int16_t)a * (int16_t)b))
			bench_errors++;

		uint32_t divisor = b >> (a & 31);
		if (divisor != 0 && a / divisor != (uint32_t)((uint64_t)a / divisor))
			bench_errors++;
		if (b != 0 && a / b != (uint32_t)((uint64_t)a / b))
			bench_errors++;

		uint32_t far = a & 0x7fffffff;
		if (far >= 0x10000 && F_Recip(far) != (uint16_t)(0xffffffffu / far))
			bench_errors++;

		// Places walls like the game does: the view inside the map, and walls less than 32768 units away.
		viewx = (int32_t)a >> 2;
		viewy = (int32_t)b >> 2;
		int16_t x = (int16_t)b >> 2, y = (int16_t)a >> 2;
		if (R_PointToDist(x, y) != R_PointToDistSlow(x, y))
			bench_errors++;
		rw_distance = (int16_t)a;
		viewangle16 = b >> 16;
		rw_normalangle = b;
		x = (b & 0xff) % 121;
		if ((int16_t)(0x4000 + xtoviewangleTable[x] + viewangle16 - rw_normalangle) >= 0 && R_ScaleFromGlobalAngle(x) != R_ScaleSlow(x))
			bench_errors++;

		// Which side of a line or node is a point on? Inside a map of 32768 units, and for what C can do in 32 bits.
		static line_t line;
		static mapnode_t node;
		line.v1.x = node.x = (int16_t)b >> 3;
		line.v1.y = node.y = (int32_t)b >> 19;
		line.dx = node.dx = (int16_t)a >> 5;
		line.dy = node.dy = (int32_t)a >> 21;
		seed = seed * 1103515245 + 12345;
		int32_t px = ((int32_t)node.x << 16) + ((int32_t)seed >> (i & 7)) / 16;
		seed = seed * 1103515245 + 12345;
		int32_t py = ((int32_t)node.y << 16) + ((int32_t)seed >> (i & 7)) / 16;
		if (node.dx && node.dy)
		{
			int32_t rx = px - ((int32_t)node.x << 16), ry = py - ((int32_t)node.y << 16);
			int64_t left = (int64_t)(rx >> 8) * node.dy, right = (int64_t)(ry >> 8) * node.dx;
			if (F_LineSide(px, py, &line) != (right >= left))
				bench_errors++;
			if (F_NodeSide(px, py, &node) != ((node.dy ^ node.dx ^ HI16(rx) ^ HI16(ry)) < 0 ? (node.dy ^ HI16(rx)) < 0 : right >= left))
				bench_errors++;
			struct { int32_t x, y, dx, dy; } trace = { ((int32_t)node.x << 16) + (b & 0xffff), (int32_t)node.y << 16, ((int32_t)node.dx << 16) + (a & 0xffff), (int32_t)node.dy << 16 };
			int32_t tx = px - trace.x;
			if (F_TraceSide(px, py, &trace) != ((node.dy ^ node.dx ^ HI16(tx) ^ HI16(ry)) < 0 ? (node.dy ^ HI16(tx)) < 0 : right >= (int64_t)(tx >> 8) * node.dy))
				bench_errors++;
			int32_t cy = F_Mul16(HI16(ry), node.dx), cx = F_Mul16(HI16(tx), node.dy);
			if (F_CrossSide(px, py, &trace) != (cy < cx ? 0 : cy == cx ? 2 : 1))
				bench_errors++;
			int32_t c = F_Mul16(HI16(ry), node.dx), d = F_Mul16(HI16(rx), node.dy);
			if (F_CompareProducts(HI16(ry), node.dx, HI16(rx), node.dy) != (c < d ? 0 : c == d ? 2 : 1))
				bench_errors++;
		}
		else if ((node.dx || node.dy) && F_NodeSide(px, py, &node) != (!node.dx ? HI16(px) <= node.x ? node.dy > 0 : node.dy < 0
			: HI16(py) <= node.y ? node.dx < 0 : node.dx > 0))
			bench_errors++;

		if (FixedMul3216(a, b) != (int32_t)(((int64_t)(int32_t)a * (uint16_t)b) >> 16))
			bench_errors++;
		int32_t sine = (int32_t)(b & 0x1ffff) - 65535;
		if (sine < 65536 && FixedMulAngle(a, sine) != (int32_t)(((int64_t)(int32_t)a * sine) >> 16))
			bench_errors++;
		uint24_t small = (a & 0x3fffff) >> (i & 7);
		if (small >= 0x800 && F_RecipSmall(small) != 0xffffffff / small)
			bench_errors++;

		volatile uint8_t n = b & 31;
		volatile uint32_t left = a, right = a;
		volatile int32_t arithmetic = a;
		for (uint8_t k = 0; k < n; k++)
		{
			left = left + left;
			right = right / 2;
			arithmetic = arithmetic < 0 ? -((-(arithmetic + 1)) / 2) - 1 : arithmetic / 2;
		}
		if (a << n != left || a >> n != right || (int32_t)a >> n != arithmetic)
			bench_errors++;
	}
}


uint32_t bench_counts[COUNTS];
uint32_t bench_phases[PHASES];
static clock_t phase_start;

void B_Phase(uint8_t phase)
{
	clock_t now = clock();
	bench_phases[phase] += now - phase_start;
	phase_start = now;
}


void B_FrameDone(const uint8_t *screen)
{
	static clock_t start;

	if (bench_frames > 0)
		bench_ticks += clock() - start;

	// Fletcher checksum: catches changed and swapped pixels, and is quick.
	uint24_t sum = 0, sum2 = 0;
	for (const uint24_t *p = (const uint24_t *)screen, *end = (const uint24_t *)(screen + 240 * 160); p < end; p += 4)
	{
		sum += p[0]; sum2 += sum;
		sum += p[1]; sum2 += sum;
		sum += p[2]; sum2 += sum;
		sum += p[3]; sum2 += sum;
	}
	if (bench_frames == 0)
	{
		memset(bench_phases, 0, sizeof(bench_phases));
		memset(bench_counts, 0, sizeof(bench_counts));
	}
	bench_sums[bench_frames] = sum2 * 33 + sum;

	if (++bench_frames == BENCH_FRAMES)
		for (;;)
			;

	start = phase_start = clock();
}
#endif

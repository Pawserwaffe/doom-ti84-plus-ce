/*-----------------------------------------------------------------------------
 *
 *
 *  Copyright (C) 2023-2026 Frenkel Smeijers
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
 *      Video code for the TI-84 Plus CE, 320x240 256 colors.
 *      Adapted from i_vvga13.c, video code for VGA Mode 13h.
 *      Effective resolutions  60x128
 *                            120x128
 *                            240x128
 *      The 240x160 screen is stretched to fill the LCD: 3 pixels to 4, 2 rows to 3.
 *
 *-----------------------------------------------------------------------------*/

#include <stdint.h>
#include <sys/lcd.h>

#include "compiler.h"

#include "i_system.h"
#include "i_video.h"
#include "m_random.h"
#include "r_defs.h"
#include "v_video.h"
#include "w_wad.h"
#include "z_zone.h"

#include "globdata.h"
#include "fast.h"
#include <compression.h>
#if defined BENCH
#include <time.h>
#endif
#include "i_ce.h"
#include "b_bench.h"


extern const int16_t CENTERY;

// The screen is [SCREENWIDTH * SCREENHEIGHT];
static uint8_t __far* _s_screen;
static uint8_t *rows[SCREENHEIGHT]; // start of each row of _s_screen


static int16_t palettelumpnum;


void I_ReloadPalette(void)
{
	char lumpName[8] = "PLAYPAL";
	if (_g_gamma != 0)
	{
		lumpName[7] = '0' + _g_gamma;
	}

	palettelumpnum = W_GetNumForName(lumpName);
}


#define STARTBONUSPALS 9 // as in st_pal.c
#define RADIATIONPAL   13

// The data only has the first palette. The others are that with some red (1-8), yellow (9-12) or green (13) over it.
static void I_UploadNewPalette(int8_t pal)
{
	const uint8_t* palette = (const uint8_t*)W_GetLumpByNum(palettelumpnum);

	static const uint8_t tints[3][3] = {{255, 0, 0}, {215, 186, 69}, {0, 255, 0}};
	const uint8_t *tint = tints[pal < STARTBONUSPALS ? 0 : pal < RADIATIONPAL ? 1 : 2];
	const uint8_t amount = pal == 0 ? 0 : pal < STARTBONUSPALS ? pal * 256 / 9 : pal < RADIATIONPAL ? (pal - STARTBONUSPALS + 1) * 32 : 32; // of 256

	for (int_fast16_t i = 0; i < 256; i++)
	{
		uint16_t color = 0;
		for (uint8_t c = 0; c < 3; c++)
			color = color << 5 | (uint8_t)((*palette++ * (256 - amount) + tint[c] * amount) >> 8) >> 3;
		lcd_Palette[i] = color;
	}
}


#define LCD_8BPP 0x13927


void I_InitGraphicsHardwareSpecificCode(void)
{
	memset(CE_LCD_PIXELS, 0, LCD_WIDTH * LCD_HEIGHT);
	lcd_Control = LCD_8BPP;
	I_ReloadPalette();
	I_UploadNewPalette(0);

	_s_screen = CE_BACK_BUFFER;
	for (uint8_t y = 0; y < SCREENHEIGHT; y++)
		rows[y] = _s_screen + y * SCREENWIDTH;
	memset(_s_screen, 0, SCREENWIDTH * SCREENHEIGHT);
	Z_AddScreenMemory();
}


static uint8_t statustop = SCREENHEIGHT - ST_HEIGHT, statusbottom = SCREENHEIGHT; // the rows of the status bar that changed


// Low detail: the columns of the view are drawn 2 pixels wide with a gap of 2 or 6. F_ShowWide fills the gaps
// on the LCD; only the rows above this one, that something else is drawn over, are made complete here.
static uint8_t widerows = VIEWWINDOWHEIGHT;


void I_ViewDrawn(void)
{
	widerows = lowdetail ? 0 : VIEWWINDOWHEIGHT;
}


void I_WidenRows(int16_t bottom)
{
	uint8_t end = bottom >= VIEWWINDOWHEIGHT ? VIEWWINDOWHEIGHT : bottom <= 0 ? 0 : (bottom + 3) & ~3;
	if (end <= widerows)
		return;

	if (lowdetail == 3)
		F_QuadColumns(rows[widerows], end - widerows);
	else
		F_DoubleColumns(rows[widerows], SCREENWIDTH / 4 * (end - widerows));
	widerows = end;
}


// What is behind the weapon and its flash, from some row down to the status bar.
static struct
{
	uint8_t *start;
	uint8_t width, height;
} boxes[2]; // NUMPSPRITES
static uint8_t boxcount;
static uint8_t *boxend;


void I_ForgetBoxes(void)
{
	boxcount = 0;
	boxend = CE_SAVED_VIEW;
}


boolean I_SaveBox(uint8_t x1, uint8_t x2, int16_t top)
{
	if (top < 0)
		top = 0;
	if (top >= VIEWWINDOWHEIGHT)
		return true;

	uint8_t width  = (x2 - x1 + 1) * 2;
	uint8_t height = VIEWWINDOWHEIGHT - top;
	if (boxend + (uint24_t)width * height > (uint8_t *)0xD65800)
		return false;

	uint8_t *from = rows[top] + x1 * 2;
	boxes[boxcount].start  = from;
	boxes[boxcount].width  = width;
	boxes[boxcount].height = height;
	boxcount++;
	for (; height; height--, from += SCREENWIDTH, boxend += width)
		memcpy(boxend, from, width);
	return true;
}


void I_RestoreBoxes(void)
{
	while (boxcount)
	{
		boxcount--;
		uint8_t width = boxes[boxcount].width;
		uint8_t *to   = boxes[boxcount].start + (uint24_t)SCREENWIDTH * boxes[boxcount].height;
		for (uint8_t i = boxes[boxcount].height; i; i--)
		{
			to     -= SCREENWIDTH;
			boxend -= width;
			memcpy(to, boxend, width);
		}
	}
}


// Shows the view moved to the right (or left, if negative), by reading it from that much earlier.
// That shows a part of the row before (or after) it, which is filled with the color at the edge.
// The first and last 2 rows stay as they are, since there is something else next to them.
void I_ShowMoved(int8_t columns)
{
	uint8_t n = (columns < 0 ? -columns : columns) * 2;
	uint8_t *row = rows[2];
	for (uint8_t i = VIEWWINDOWHEIGHT - 4; i; i--, row += SCREENWIDTH)
	{
		if (columns > 0)
			memset(row - n, row[0], n);
		else
			memset(row + SCREENWIDTH, row[SCREENWIDTH - 2 - 2 * lowdetail], n);
	}

	uint8_t *lcd = CE_LCD_PIXELS + 3 * LCD_WIDTH;
	const uint8_t *from = rows[2] - columns * 2;
	if (lowdetail)
		F_ShowWide(lcd, from, (VIEWWINDOWHEIGHT - 4) / 2, lowdetail == 3);
	else
		F_StretchRows(lcd, from, (VIEWWINDOWHEIGHT - 4) / 2);
}


static void I_DrawBuffer(void)
{
	if (widerows)
		F_StretchRows(CE_LCD_PIXELS, _s_screen, widerows / 2);
	if (widerows < VIEWWINDOWHEIGHT)
		F_ShowWide(CE_LCD_PIXELS + (uint24_t)widerows * 3 / 2 * LCD_WIDTH, rows[widerows], (VIEWWINDOWHEIGHT - widerows) / 2, lowdetail == 3);

	statustop &= ~1;
	if (statustop < statusbottom)
		F_StretchRows(CE_LCD_PIXELS + (uint24_t)statustop * 3 / 2 * LCD_WIDTH, rows[statustop], (statusbottom - statustop + 1) / 2);
	statustop    = SCREENHEIGHT - ST_HEIGHT;
	statusbottom = SCREENHEIGHT;
}


static int8_t newpal;


//
// I_SetPalette
//
void I_SetPalette(int8_t pal)
{
	newpal = pal;
}


//
// I_FinishUpdate
//

#define NO_PALETTE_CHANGE 100

uint16_t frames_shown; // to measure speed from outside

void I_FinishUpdate(void)
{
	frames_shown++;
#if defined BENCH
	PHASE(P_OTHER);
	if (bench_frames)
		bench_ticks += clock();
	uint8_t shown = widerows;
	I_WidenRows(VIEWWINDOWHEIGHT);
	widerows = shown;
	if (bench_frames)
		bench_ticks -= clock();
	B_FrameDone(_s_screen);
#endif

	if (newpal != NO_PALETTE_CHANGE)
	{
		I_UploadNewPalette(newpal);
		newpal = NO_PALETTE_CHANGE;
	}

	I_DrawBuffer();
	PHASE(P_STRETCH);
}


//
// A column is a vertical slice/span from a wall texture that,
//  given the DOOM style restrictions on the view orientation,
//  will always have constant z depth.
// Thus a special case loop for very fast rendering can
//  be used. It has also been used with Wolfenstein 3D.
//

#define COLEXTRABITS (8 - 1)
#define COLBITS (8 + 1)

const uint8_t* colormap;

const uint8_t __far* source;
uint8_t __far* dest;


inline static void R_DrawColumnPixel(uint8_t __far* dest, const byte __far* source, uint16_t frac)
{
#if VIEWWINDOWWIDTH == 60
	uint16_t color = colormap[source[frac>>COLBITS]];
	color = (color | (color << 8));

	uint16_t __far* d = (uint16_t __far*) dest;
	*d++ = color;
	*d   = color;
#elif VIEWWINDOWWIDTH == 120
	uint16_t color = colormap[source[frac>>COLBITS]];
	color = (color | (color << 8));

	uint16_t __far* d = (uint16_t __far*) dest;
	*d   = color;
#elif VIEWWINDOWWIDTH == 240
	*dest = colormap[source[frac>>COLBITS]];
#else
#error unsupported VIEWWINDOWWIDTH value
#endif
}


#if defined C_ONLY
static void R_DrawColumn2(uint16_t fracstep, uint16_t frac, int16_t count)
{
	int16_t l = count >> 4;
	while (l--)
	{
		R_DrawColumnPixel(dest, source, frac); dest += SCREENWIDTH; frac += fracstep;
		R_DrawColumnPixel(dest, source, frac); dest += SCREENWIDTH; frac += fracstep;
		R_DrawColumnPixel(dest, source, frac); dest += SCREENWIDTH; frac += fracstep;
		R_DrawColumnPixel(dest, source, frac); dest += SCREENWIDTH; frac += fracstep;

		R_DrawColumnPixel(dest, source, frac); dest += SCREENWIDTH; frac += fracstep;
		R_DrawColumnPixel(dest, source, frac); dest += SCREENWIDTH; frac += fracstep;
		R_DrawColumnPixel(dest, source, frac); dest += SCREENWIDTH; frac += fracstep;
		R_DrawColumnPixel(dest, source, frac); dest += SCREENWIDTH; frac += fracstep;

		R_DrawColumnPixel(dest, source, frac); dest += SCREENWIDTH; frac += fracstep;
		R_DrawColumnPixel(dest, source, frac); dest += SCREENWIDTH; frac += fracstep;
		R_DrawColumnPixel(dest, source, frac); dest += SCREENWIDTH; frac += fracstep;
		R_DrawColumnPixel(dest, source, frac); dest += SCREENWIDTH; frac += fracstep;

		R_DrawColumnPixel(dest, source, frac); dest += SCREENWIDTH; frac += fracstep;
		R_DrawColumnPixel(dest, source, frac); dest += SCREENWIDTH; frac += fracstep;
		R_DrawColumnPixel(dest, source, frac); dest += SCREENWIDTH; frac += fracstep;
		R_DrawColumnPixel(dest, source, frac); dest += SCREENWIDTH; frac += fracstep;
	}

	switch (count & 15)
	{
		case 15: R_DrawColumnPixel(dest, source, frac); dest += SCREENWIDTH; frac += fracstep;
		case 14: R_DrawColumnPixel(dest, source, frac); dest += SCREENWIDTH; frac += fracstep;
		case 13: R_DrawColumnPixel(dest, source, frac); dest += SCREENWIDTH; frac += fracstep;
		case 12: R_DrawColumnPixel(dest, source, frac); dest += SCREENWIDTH; frac += fracstep;
		case 11: R_DrawColumnPixel(dest, source, frac); dest += SCREENWIDTH; frac += fracstep;
		case 10: R_DrawColumnPixel(dest, source, frac); dest += SCREENWIDTH; frac += fracstep;
		case  9: R_DrawColumnPixel(dest, source, frac); dest += SCREENWIDTH; frac += fracstep;
		case  8: R_DrawColumnPixel(dest, source, frac); dest += SCREENWIDTH; frac += fracstep;
		case  7: R_DrawColumnPixel(dest, source, frac); dest += SCREENWIDTH; frac += fracstep;
		case  6: R_DrawColumnPixel(dest, source, frac); dest += SCREENWIDTH; frac += fracstep;
		case  5: R_DrawColumnPixel(dest, source, frac); dest += SCREENWIDTH; frac += fracstep;
		case  4: R_DrawColumnPixel(dest, source, frac); dest += SCREENWIDTH; frac += fracstep;
		case  3: R_DrawColumnPixel(dest, source, frac); dest += SCREENWIDTH; frac += fracstep;
		case  2: R_DrawColumnPixel(dest, source, frac); dest += SCREENWIDTH; frac += fracstep;
		case  1: R_DrawColumnPixel(dest, source, frac);
	}
}
#else
void R_DrawColumn2(uint16_t fracstep, uint16_t frac, int16_t count);
#endif


uint8_t *I_ColumnAddress(uint8_t x)
{
	return _s_screen + x * 2;
}


// For columns that F_DrawWall can't draw in one go.
void R_DrawColumnParts(uint8_t *dst, const uint8_t *cmap, const uint8_t *src, uint16_t frac, uint16_t fracstep, uint8_t count)
{
	if ((fracstep & 0x1ff) == 0x1ff && wall_drawer == F_DrawWall)
	{
		source   = src;
		colormap = cmap;
		dest     = dst;
		R_DrawColumn2(fracstep, frac, count);
		return;
	}

	// The texture repeats: draw up to where frac wraps, and go on from there.
	do
	{
		uint24_t part = (0xffff - (uint24_t)frac) / fracstep + 1;
		if (part > count)
			part = count;
		wall_drawer(dst, cmap, src, frac, fracstep, part);
		frac  += fracstep * (uint8_t)part;
		dst   += SCREENWIDTH * part;
		count -= part;
	} while (count > 0);
}


void R_DrawColumnSprite(const draw_column_vars_t *dcvars)
{
	uint8_t yl = dcvars->yl;
	int16_t count = (dcvars->yh - dcvars->yl) + 1;

	// Zero length, column does not exceed a pixel.
	if (count <= 0)
		return;

	uint8_t *dst = rows[yl] + (uint8_t)dcvars->x * 2;
	const uint16_t fracstep = dcvars->fracstep;

	// (uint16_t)(texturemid >> COLEXTRABITS) without a 32 bit shift
	uint24_t mid = (uint24_t)dcvars->texturemid * 2;
	uint16_t frac = *(uint16_t *)((uint8_t *)&mid + 1) + (yl - CENTERY) * fracstep;

	uint24_t last = frac + (uint24_t)fracstep * (uint8_t)(count - 1);
	if (last <= 0xffff && (fracstep & 0x1ff) != 0x1ff)
		wall_drawer(dst, dcvars->colormap, dcvars->source, frac, fracstep, count);
	else
		R_DrawColumnParts(dst, dcvars->colormap, dcvars->source, frac, fracstep, count);
}


void R_DrawColumnWall(const draw_column_vars_t *dcvars)
{
	R_DrawColumnSprite(dcvars);
}


void R_DrawColumnFlat(uint8_t col, const draw_column_vars_t *dcvars)
{
	int16_t count = (dcvars->yh - dcvars->yl) + 1;

	// Zero length, column does not exceed a pixel.
	if (count <= 0)
		return;

	F_DrawFlat(rows[(uint8_t)dcvars->yl] + (uint8_t)dcvars->x * 2, col, count);
}


#define FUZZOFF 120 /* SCREENWIDTH / 2 so it fits in an int8_t */
#define FUZZTABLE 50

static const int8_t fuzzoffset[FUZZTABLE] =
{
	FUZZOFF,-FUZZOFF,FUZZOFF,-FUZZOFF,FUZZOFF,FUZZOFF,-FUZZOFF,
	FUZZOFF,FUZZOFF,-FUZZOFF,FUZZOFF,FUZZOFF,FUZZOFF,-FUZZOFF,
	FUZZOFF,FUZZOFF,FUZZOFF,-FUZZOFF,-FUZZOFF,-FUZZOFF,-FUZZOFF,
	FUZZOFF,-FUZZOFF,-FUZZOFF,FUZZOFF,FUZZOFF,FUZZOFF,FUZZOFF,-FUZZOFF,
	FUZZOFF,-FUZZOFF,FUZZOFF,FUZZOFF,-FUZZOFF,-FUZZOFF,FUZZOFF,
	FUZZOFF,-FUZZOFF,-FUZZOFF,-FUZZOFF,-FUZZOFF,FUZZOFF,FUZZOFF,
	FUZZOFF,FUZZOFF,-FUZZOFF,FUZZOFF,FUZZOFF,-FUZZOFF,FUZZOFF
};

//
// Framebuffer postprocessing.
// Creates a fuzzy image by copying pixels
//  from adjacent ones to left and right.
// Used with an all black colormap, this
//  could create the SHADOW effect,
//  i.e. spectres and invisible players.
//
void R_DrawFuzzColumn(const draw_column_vars_t *dcvars)
{
	int16_t dc_yl = dcvars->yl;
	int16_t dc_yh = dcvars->yh;

	// Adjust borders. Low...
	if (dc_yl <= 0)
		dc_yl = 1;

	// .. and high.
	if (dc_yh >= VIEWWINDOWHEIGHT - 1)
		dc_yh = VIEWWINDOWHEIGHT - 2;

	int16_t count = (dc_yh - dc_yl) + 1;

	// Zero length, column does not exceed a pixel.
	if (count <= 0)
		return;

	colormap = &fullcolormap[6 * 256];

	uint8_t __far* dest = _s_screen + (dc_yl * SCREENWIDTH) + (dcvars->x * 4 * 60 / VIEWWINDOWWIDTH);

	static int16_t fuzzpos = 0;

	do
	{
		R_DrawColumnPixel(dest, &dest[fuzzoffset[fuzzpos] * 2], 0);
		dest += SCREENWIDTH;

		fuzzpos++;
		if (fuzzpos >= FUZZTABLE)
			fuzzpos = 0;

	} while(--count);
}


#if !defined FLAT_SPAN
inline static void R_DrawSpanPixel(uint32_t __far* dest, const byte __far* source, const byte __far* colormap, uint32_t position)
{
	uint16_t color = colormap[source[((position >> 4) & 0x0fc0) | (position >> 26)]];
	color = color | (color << 8);

	uint16_t __far* d = (uint16_t __far*) dest;
	*d++ = color;
	*d   = color;
}


void R_DrawSpan(uint16_t y, uint16_t x1, uint16_t x2, const draw_span_vars_t *dsvars)
{
	uint16_t count = (x2 - x1);

	const byte __far* source   = dsvars->source;
	const byte __far* colormap = dsvars->colormap;

	uint32_t __far* dest = (uint32_t __far*)(_s_screen + (y * SCREENWIDTH) + (x1 << 2));

	const uint32_t step = dsvars->step;
	uint32_t position = dsvars->position;

	uint16_t l = (count >> 4);

	while (l--)
	{
		R_DrawSpanPixel(dest, source, colormap, position); dest++; position+=step;
		R_DrawSpanPixel(dest, source, colormap, position); dest++; position+=step;
		R_DrawSpanPixel(dest, source, colormap, position); dest++; position+=step;
		R_DrawSpanPixel(dest, source, colormap, position); dest++; position+=step;

		R_DrawSpanPixel(dest, source, colormap, position); dest++; position+=step;
		R_DrawSpanPixel(dest, source, colormap, position); dest++; position+=step;
		R_DrawSpanPixel(dest, source, colormap, position); dest++; position+=step;
		R_DrawSpanPixel(dest, source, colormap, position); dest++; position+=step;

		R_DrawSpanPixel(dest, source, colormap, position); dest++; position+=step;
		R_DrawSpanPixel(dest, source, colormap, position); dest++; position+=step;
		R_DrawSpanPixel(dest, source, colormap, position); dest++; position+=step;
		R_DrawSpanPixel(dest, source, colormap, position); dest++; position+=step;

		R_DrawSpanPixel(dest, source, colormap, position); dest++; position+=step;
		R_DrawSpanPixel(dest, source, colormap, position); dest++; position+=step;
		R_DrawSpanPixel(dest, source, colormap, position); dest++; position+=step;
		R_DrawSpanPixel(dest, source, colormap, position); dest++; position+=step;
    }

	switch (count & 15)
	{
		case 15:    R_DrawSpanPixel(dest, source, colormap, position); dest++; position+=step;
		case 14:    R_DrawSpanPixel(dest, source, colormap, position); dest++; position+=step;
		case 13:    R_DrawSpanPixel(dest, source, colormap, position); dest++; position+=step;
		case 12:    R_DrawSpanPixel(dest, source, colormap, position); dest++; position+=step;
		case 11:    R_DrawSpanPixel(dest, source, colormap, position); dest++; position+=step;
		case 10:    R_DrawSpanPixel(dest, source, colormap, position); dest++; position+=step;
		case  9:    R_DrawSpanPixel(dest, source, colormap, position); dest++; position+=step;
		case  8:    R_DrawSpanPixel(dest, source, colormap, position); dest++; position+=step;
		case  7:    R_DrawSpanPixel(dest, source, colormap, position); dest++; position+=step;
		case  6:    R_DrawSpanPixel(dest, source, colormap, position); dest++; position+=step;
		case  5:    R_DrawSpanPixel(dest, source, colormap, position); dest++; position+=step;
		case  4:    R_DrawSpanPixel(dest, source, colormap, position); dest++; position+=step;
		case  3:    R_DrawSpanPixel(dest, source, colormap, position); dest++; position+=step;
		case  2:    R_DrawSpanPixel(dest, source, colormap, position); dest++; position+=step;
		case  1:    R_DrawSpanPixel(dest, source, colormap, position);
	}
}
#endif


//
// V_ClearViewWindow
//
void V_ClearViewWindow(void)
{
	widerows = VIEWWINDOWHEIGHT;
	_fmemset(_s_screen, 0, SCREENWIDTH * (SCREENHEIGHT - ST_HEIGHT));
}


void V_InitDrawLine(void)
{
	// Do nothing
}


void V_ShutdownDrawLine(void)
{
	// Do nothing
}


//
// V_DrawLine()
//
// Draw a line in the frame buffer.
// Classic Bresenham w/ whatever optimizations needed for speed
//
// Passed the frame coordinates of line, and the color to be drawn
// Returns nothing
//
void V_DrawLine(int16_t x0, int16_t y0, int16_t x1, int16_t y1, uint8_t color)
{
	I_WidenRows(VIEWWINDOWHEIGHT);

	int16_t dx = abs(x1 - x0);
	int16_t sx = x0 < x1 ? 1 : -1;

	int16_t dy = -abs(y1 - y0);
	int16_t sy = y0 < y1 ? 1 : -1;

	int16_t err = dx + dy;

	while (true)
	{
		_s_screen[y0 * SCREENWIDTH + x0] = color;

		if (x0 == x1 && y0 == y1)
			break;

		int16_t e2 = 2 * err;

		if (e2 >= dy)
		{
			err += dy;
			x0  += sx;
		}

		if (e2 <= dx)
		{
			err += dx;
			y0  += sy;
		}
	}
}


/*
 * V_DrawBackground tiles a 64x64 patch over the entire screen, providing the
 * background for the Help and Setup screens, and plot text between levels.
 * cphipps - used to have M_DrawBackground, but that was used the framebuffer
 * directly, so this is my code from the equivalent function in f_finale.c
 */
void V_DrawBackground(int16_t backgroundnum)
{
	/* erase the entire screen to a tiled background */
	const byte __far* src = W_GetLumpByNum(backgroundnum);
	widerows = VIEWWINDOWHEIGHT;

	for (int16_t y = 0; y < SCREENHEIGHT; y++)
	{
		for (int16_t x = 0; x < SCREENWIDTH; x += 64)
		{
			uint8_t __far* d = &_s_screen[y * SCREENWIDTH + x];
			const byte __far* s = &src[((y & 63) * 64)];

			size_t len = 64;

			if (SCREENWIDTH - x < 64)
				len = SCREENWIDTH - x;

			_fmemcpy(d, s, len);
		}
	}

	Z_ChangeTagToCache(src);
}


void V_DrawRaw(int16_t num, uint16_t offset)
{
	const uint8_t __far* lump = W_TryGetLumpByNum(num);

	if (offset < SCREENWIDTH * VIEWWINDOWHEIGHT)
		I_WidenRows(VIEWWINDOWHEIGHT);

	if (lump != NULL)
	{
		uint16_t lumpLength = W_LumpLength(num);
		_fmemcpy(&_s_screen[offset], lump, lumpLength);
		Z_ChangeTagToCache(lump);
	}
	else
		W_ReadLumpByNum(num, &_s_screen[offset]);
}


void V_DrawPacked(int16_t num)
{
	I_WidenRows(VIEWWINDOWHEIGHT);
	zx0_Decompress(_s_screen, W_GetLumpByNum(num));
}


// The first x columns of the screen show the end of picture 'left', the others the start of 'right'.
void V_DrawPackedPair(int16_t left, int16_t right, uint8_t x)
{
	static uint8_t *pictures[2]; // kept until the next level

	if (pictures[0] == NULL)
	{
		pictures[0] = Z_MallocLevel(SCREENWIDTH * SCREENHEIGHT, (void **)&pictures[0]);
		pictures[1] = Z_MallocLevel(SCREENWIDTH * SCREENHEIGHT, (void **)&pictures[1]);
		zx0_Decompress(pictures[0], W_GetLumpByNum(left));
		zx0_Decompress(pictures[1], W_GetLumpByNum(right));
	}

	I_WidenRows(VIEWWINDOWHEIGHT);
	for (uint24_t row = 0; row < SCREENWIDTH * SCREENHEIGHT; row += SCREENWIDTH)
	{
		if (x)
			memcpy(_s_screen + row, pictures[0] + row + SCREENWIDTH - x, x);
		if (x < SCREENWIDTH)
			memcpy(_s_screen + row + x, pictures[1] + row, SCREENWIDTH - x);
	}
}


// Puts the background of a part of the status bar back, before something else is drawn there.
void V_RestoreStatusBar(int16_t num, uint8_t x, uint8_t y, uint8_t width, uint8_t height)
{
	if (statustop > y)
		statustop = y;
	if (statusbottom < y + height)
		statusbottom = y + height;

	const uint8_t *from = (const uint8_t *)W_GetLumpByNum(num) + (y - (SCREENHEIGHT - ST_HEIGHT)) * SCREENWIDTH + x;
	for (uint8_t *to = rows[y] + x; height; height--, to += SCREENWIDTH, from += SCREENWIDTH)
		memcpy(to, from, width);
}


void ST_Drawer(boolean all)
{
	if (!all)
	{
		statustop    = SCREENHEIGHT;
		statusbottom = 0;
	}
	ST_doRefresh(all);
}


void V_DrawPatchNotScaled(int16_t x, int16_t y, const patch_t __far* patch)
{
	y -= patch->topoffset;
	x -= patch->leftoffset;

	if (y < VIEWWINDOWHEIGHT)
		I_WidenRows(y + patch->height);

	byte __far* desttop = _s_screen + (y * SCREENWIDTH) + x;

	int16_t width = patch->width;

	for (int16_t col = 0; col < width; col++, desttop++)
	{
		const column_t __far* column = PATCH_COLUMN(patch, col);

		// step through the posts in a column
		while (column->topdelta != 0xff)
		{
			const byte __far* source = POST_PIXELS(column);
			byte __far* dest = desttop + (column->topdelta * SCREENWIDTH);

			uint16_t count = column->length;

			if (count == 7)
			{
				*dest = *source++; dest += SCREENWIDTH;
				*dest = *source++; dest += SCREENWIDTH;
				*dest = *source++; dest += SCREENWIDTH;
				*dest = *source++; dest += SCREENWIDTH;
				*dest = *source++; dest += SCREENWIDTH;
				*dest = *source++; dest += SCREENWIDTH;
				*dest = *source++;
			}
			else if (count == 3)
			{
				*dest = *source++; dest += SCREENWIDTH;
				*dest = *source++; dest += SCREENWIDTH;
				*dest = *source++;
			}
			else if (count == 5)
			{
				*dest = *source++; dest += SCREENWIDTH;
				*dest = *source++; dest += SCREENWIDTH;
				*dest = *source++; dest += SCREENWIDTH;
				*dest = *source++; dest += SCREENWIDTH;
				*dest = *source++;
			}
			else if (count == 6)
			{
				*dest = *source++; dest += SCREENWIDTH;
				*dest = *source++; dest += SCREENWIDTH;
				*dest = *source++; dest += SCREENWIDTH;
				*dest = *source++; dest += SCREENWIDTH;
				*dest = *source++; dest += SCREENWIDTH;
				*dest = *source++;
			}
			else if (count == 2)
			{
				*dest = *source++; dest += SCREENWIDTH;
				*dest = *source++;
			}
			else
			{
				while (count--)
				{
					*dest = *source++; dest += SCREENWIDTH;
				}
			}

			column = NEXT_POST(column);
		}
	}
}


void V_DrawPatchScaled(int16_t x, int16_t y, const patch_t __far* patch)
{
	static const int32_t   DX  = (((int32_t)SCREENWIDTH)<<FRACBITS) / SCREENWIDTH_VGA;
	static const int16_t   DXI = ((((int32_t)SCREENWIDTH_VGA)<<FRACBITS) / SCREENWIDTH) >> 8;
	static const int32_t   DY  = ((((int32_t)SCREENHEIGHT)<<FRACBITS)+(FRACUNIT-1)) / SCREENHEIGHT_VGA;
	static const int16_t   DYI = ((((int32_t)SCREENHEIGHT_VGA)<<FRACBITS) / SCREENHEIGHT) >> 8;

	y -= patch->topoffset;
	x -= patch->leftoffset;

	const int16_t left   = ( x * DX ) >> FRACBITS;
	const int16_t right  = ((x + patch->width)  * DX) >> FRACBITS;
	const int16_t bottom = ((y + patch->height) * DY) >> FRACBITS;

	uint16_t   col = 0;

	I_WidenRows(bottom + 1);

	for (int16_t dc_x = left; dc_x < right; dc_x++, col += DXI)
	{
		if (dc_x < 0)
			continue;
		else if (dc_x >= SCREENWIDTH)
			break;

		const column_t __far* column = PATCH_COLUMN(patch, col >> 8);

		// step through the posts in a column
		while (column->topdelta != 0xff)
		{
			int16_t dc_yl = (((y + column->topdelta) * DY) >> FRACBITS);

			if ((dc_yl >= SCREENHEIGHT) || (dc_yl > bottom))
				break;

			int16_t dc_yh = (((y + column->topdelta + column->length) * DY) >> FRACBITS);

			byte __far* dest = _s_screen + (dc_yl * SCREENWIDTH) + dc_x;

			int16_t frac = 0;

			const byte __far* source = POST_PIXELS(column);

			int16_t count = dc_yh - dc_yl;
			while (count--)
			{
				*dest = source[frac >> 8];
				dest += SCREENWIDTH;
				frac += DYI;
			}

			column = NEXT_POST(column);
		}
	}
}


static  int16_t __far* wipe_y_lookup;


void wipe_StartScreen(void)
{
	// Do nothing
}


// The LCD shows 3 pixels of the screen as 4, see F_StretchRows.
#define WIPECOLUMNS (LCD_WIDTH / 4)

inline static void wipe_CopyPixels(uint8_t *dst, const uint8_t *src)
{
	uint24_t pixels = *(const uint24_t *)src;
	*(uint24_t *)dst       = pixels;
	*(uint24_t *)(dst + 1) = pixels;
}


static boolean wipe_ScreenWipe(int16_t ticks)
{
	boolean done = true;

	while (ticks--)
	{
		for (int8_t i = 0; i < WIPECOLUMNS; i++)
		{
			int16_t top = wipe_y_lookup[i];

			if (top < 0)
			{
				wipe_y_lookup[i]++;
				done = false;
				continue;
			}

			// scroll down columns, which are still visible
			if (top < LCD_HEIGHT)
			{
				/* cph 2001/07/29 -
				 *  The original melt rate was 8 pixels/sec, i.e. 25 frames to melt
				 *  the whole screen, so make the melt rate depend on LCD_HEIGHT
				 *  so it takes no longer in high res
				 */
				int16_t dy = (top < 16) ? top + 1 : LCD_HEIGHT / 25;
				// At most dy shall be so that the column is shifted by LCD_HEIGHT (i.e. just invisible)
				if (top + dy >= LCD_HEIGHT)
					dy = LCD_HEIGHT - top;

				uint8_t *column = CE_LCD_PIXELS + i * 4;
				uint8_t *d = column + (uint24_t)(LCD_HEIGHT - 1) * LCD_WIDTH;
				const uint8_t *s = d - (uint24_t)dy * LCD_WIDTH;

				// scroll down the column. Of course we need to copy from the bottom... up to
				// LCD_HEIGHT - yLookup - dy
				for (uint8_t j = LCD_HEIGHT - top - dy; j; j--)
				{
					wipe_CopyPixels(d, s);
					d -= LCD_WIDTH;
					s -= LCD_WIDTH;
				}

				// copy new screen. We need to copy only between y_lookup and + dy y_lookup
				d = column + (uint24_t)top * LCD_WIDTH;
				for (int16_t y = top; y < top + dy; y++)
				{
					wipe_CopyPixels(d, rows[y * 2 / 3] + i * 3);
					d += LCD_WIDTH;
				}

				wipe_y_lookup[i] += dy;
				done = false;
			}
		}
	}

	return done;
}


static void wipe_initMelt()
{
	wipe_y_lookup = Z_MallocStatic(WIPECOLUMNS * sizeof(int16_t));

	// setup initial column positions (y<0 => not ready to scroll yet)
	wipe_y_lookup[0] = -(M_Random() % 16);
	for (int8_t i = 1; i < WIPECOLUMNS; i++)
	{
		int8_t r = (M_Random() % 3) - 1;

		wipe_y_lookup[i] = wipe_y_lookup[i - 1] + r;

		if (wipe_y_lookup[i] > 0)
			wipe_y_lookup[i] = 0;
		else if (wipe_y_lookup[i] == -16)
			wipe_y_lookup[i] = -15;
	}
}


//
// D_Wipe
//
// CPhipps - moved the screen wipe code from D_Display to here
// The screens to wipe between are already stored, this just does the timing
// and screen updating

void D_Wipe(void)
{
	I_WidenRows(VIEWWINDOWHEIGHT);

	wipe_initMelt();

	boolean done;
	int32_t wipestart = I_GetTime() - 1;

	do
	{
		int32_t nowtime;
		int16_t tics;
		do
		{
			nowtime = I_GetTime();
			tics = nowtime - wipestart;
		} while (!tics);

		wipestart = nowtime;
		done = wipe_ScreenWipe(tics);

		M_Drawer();                   // menu is drawn even on top of wipes

	} while (!done);

	Z_Free(wipe_y_lookup);
}

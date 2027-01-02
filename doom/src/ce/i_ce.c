/* Doom8088's system layer on the TI-84 Plus CE: startup, timer, keys, errors. No sound hardware. */
#include <intce.h>
#include <stdarg.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <sys/lcd.h>
#include <ti/error.h>
#include <ti/getkey.h>
#include <ti/screen.h>
#include <ti/vars.h>
#include <time.h>

// Doom defines its own true and false.
#undef true
#undef false

#include "compiler.h"
#include "d_main.h"
#include "b_bench.h"
#include "doomdef.h"
#include "fast.h"
#include "g_game.h"
#include "i_sound.h"
#include "i_system.h"
#include "i_video.h"
#include "w_wad.h"

#define KBD_MODE (*(volatile uint8_t *)0xF50000)
#define KBD_ROW  ((volatile uint16_t *)0xF50010)

static const struct { uint8_t row, mask, key; } keymap[] =
{
	{ 7, 1 << 3, KEYD_UP },
	{ 7, 1 << 0, KEYD_DOWN },
	{ 7, 1 << 1, KEYD_LEFT },
	{ 7, 1 << 2, KEYD_RIGHT },
	{ 1, 1 << 5, KEYD_B },             // 2nd: fire
	{ 2, 1 << 7, KEYD_A },             // alpha: use, menu choice
	{ 6, 1 << 0, KEYD_A },             // enter
	{ 1, 1 << 6, KEYD_START },         // mode: menu
	{ 1, 1 << 7, KEYD_STRAFE },        // del
	{ 4, 1 << 7, KEYD_L },             // stat: strafe left
	{ 5, 1 << 6, KEYD_R },             // vars: strafe right
	{ 3, 1 << 7, KEYD_SPEED },         // X,T,theta,n: run
	{ 1, 1 << 4, KEYD_BRACKET_LEFT },  // y=: previous weapon
	{ 1, 1 << 0, KEYD_BRACKET_RIGHT }, // graph: next weapon
	{ 1, 1 << 1, KEYD_SELECT },        // trace: map
	{ 6, 1 << 1, KEYD_PLUS },
	{ 6, 1 << 2, KEYD_MINUS },
};

#define NUMKEYS (sizeof(keymap) / sizeof(*keymap))

static uint24_t oldcontrol;
static uint8_t oldkbdmode;


static void I_Shutdown(void)
{
	if (oldkbdmode)
		KBD_MODE = oldkbdmode;
	if (oldcontrol)
		lcd_Control = oldcontrol;
	int_Enable();
	os_ClrHome();
}


#define SAVED_NAME (_g_gameepisode == 1 ? "DOOMSAV" : _g_gameepisode == 2 ? "DOOMSAV2" : "DOOMSAV3")

boolean I_ReadSaved(void *data, uint16_t size)
{
	const var_t *var = os_GetAppVarData(SAVED_NAME, NULL);
	if (var == NULL || var->size != size)
		return false;

	memcpy(data, var->data, size);
	return true;
}


void F_Archive(const char *name); // moves an appvar from RAM to the archive or back, in ce/math.s


// Only when the game is over: it uses the memory that the zone has taken.
void I_WriteSaved(const void *data, uint16_t size)
{
	if (os_PushErrorHandler() != 0)
		return; // no room: the appvar is where it was, and is read from there

	int archived;
	if (os_GetAppVarData(SAVED_NAME, &archived) != NULL)
	{
		if (archived)
			F_Archive(SAVED_NAME); // only appvars in RAM can be deleted
		os_DelAppVar(SAVED_NAME);
	}

	var_t *var = os_CreateAppVar(SAVED_NAME, size);
	if (var != NULL)
	{
		memcpy(var->data, data, size);
		F_Archive(SAVED_NAME);
	}
	os_PopErrorHandler();
}


void I_Quit(void)
{
	I_Shutdown();
	G_WriteSaved();
	exit(0);
}


void I_Error(const char *error, ...)
{
	char text[128];
	va_list argptr;

	I_Shutdown();

	va_start(argptr, error);
	vsnprintf(text, sizeof(text), error, argptr);
	va_end(argptr);

	printf("%s", text);
	os_GetKey();
	G_WriteSaved();
	os_ClrHome();
	exit(1);
}


void I_InitGraphics(void)
{
	oldcontrol = lcd_Control;
	I_InitGraphicsHardwareSpecificCode();
}


void I_InitTimer(void)
{
}


int32_t I_GetTime(void)
{
	// clock() * TICRATE / CLOCKS_PER_SEC without 64 bits
	_Static_assert(CLOCKS_PER_SEC == 32768, "the shifts below divide by this");
	uint32_t ticks = clock();
	return (ticks >> 15) * TICRATE + (((ticks & 32767) * TICRATE) >> 15);
}


void I_InitKeyboard(void)
{
	oldkbdmode = KBD_MODE;
	int_Disable();
	KBD_MODE = (oldkbdmode & ~3) | 3; // scan continuously
}


void I_StartTic(void)
{
	static boolean isdown[NUMKEYS];
	static boolean wasdetail;

	if (KBD_ROW[6] & (1 << 6)) // clear
		I_Quit();

	boolean isdetail = (KBD_ROW[1] & (1 << 2)) != 0; // zoom
	if (isdetail && !wasdetail)
		lowdetail = lowdetail == 3 ? 0 : lowdetail * 2 + 1;
	wasdetail = isdetail;

	for (uint8_t i = 0; i < NUMKEYS; i++)
	{
		boolean down = (KBD_ROW[keymap[i].row] & keymap[i].mask) != 0;
		if (down != isdown[i])
		{
			isdown[i] = down;
			event_t ev;
			ev.type  = down ? ev_keydown : ev_keyup;
			ev.data1 = keymap[i].key;
			D_PostEvent(&ev);
		}
	}
}


void I_InitSound(void)
{
}


void I_InitSound2(void)
{
}


int16_t I_StartSound(sfxenum_t id, int16_t channel, int16_t vol, int16_t sep)
{
	UNUSED(id); UNUSED(vol); UNUSED(sep);
	return channel;
}


int main(void)
{
#if defined BENCH
	static const char * const argv[] = { "DOOM", "-timedemo", "demo3" };
#else
	static const char * const argv[] = { "DOOM" };
#endif

#if defined BENCH
	B_CheckMath();
#endif

	os_ClrHome();
	D_DoomMain(sizeof(argv) / sizeof(*argv), argv);
}

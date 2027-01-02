/* Doom8088's w_wad.h on the TI-84 Plus CE.
 *
 * Lumps live in archived appvars (see tools/convert.py) and are read directly from flash:
 * nothing is copied to RAM, so freeing or purging a lump does nothing (see z_zone.c).
 */
#include <stdint.h>
#include <ti/vars.h>

// Doom defines its own true and false.
#undef true
#undef false

#include "compiler.h"
#include "doomdef.h"
#include "doomtype.h"
#include "i_system.h"
#include "w_wad.h"

#define MAXVARS 48

typedef struct
{
	char     name[8];
	uint8_t  var;
	uint16_t offset;
	uint16_t size;
} __attribute__((packed)) filelump_t;

static const uint8_t *vardata[MAXVARS];
static const filelump_t *fileinfo;
static int16_t numlumps;

int8_t _g_gameepisode;


static const uint8_t *W_FindVar(int16_t num)
{
	char name[9];
	uint8_t *data;

	int16_t len = sprintf(name, "DOOMD%d", num);
	if (!os_ChkFindSym(OS_TYPE_APPVAR, name, NULL, (void **)&data))
		return NULL;

	// Archived variables start with a 10 byte header and the name. RAM copies could move or change.
	if (data >= (uint8_t *)0xD00000)
		I_Error("%s must be archived", name);

	return data + 10 + len + 2;
}


void W_Init(void)
{
	vardata[0] = W_FindVar(0);
	if (vardata[0] == NULL || memcmp(vardata[0], "DM89", 4) != 0)
		I_Error("DOOMD0 is missing");

	numlumps = *(const int16_t *)(vardata[0] + 4);
	fileinfo = (const filelump_t *)(vardata[0] + 6);

	for (int16_t i = 0; i < numlumps; i++)
	{
		uint8_t var = fileinfo[i].var;
		if (var >= MAXVARS)
			I_Error("DOOMD0 is damaged");
		if (vardata[var] == NULL && (vardata[var] = W_FindVar(var)) == NULL)
			I_Error("DOOMD%d is missing", var);

		const char *name = fileinfo[i].name;
		if (name[0] == 'E' && name[2] == 'M' && name[4] == 0)
			_g_gameepisode = name[1] - '0';
	}
}


void W_Shutdown(void)
{
}


const char *W_GetNameForNum(int16_t num)
{
	return fileinfo[num].name;
}


uint16_t W_LumpLength(int16_t num)
{
	return fileinfo[num].size;
}


int16_t W_GetNumForName(const char *name)
{
	char name8[8];
	strncpy(name8, name, sizeof(name8));

	for (int16_t i = 0; i < numlumps; i++)
		if (fileinfo[i].name[0] == name8[0] && Z_EqualNames(fileinfo[i].name, name8))
			return i;

	I_Error("W_GetNumForName: %.8s not found", name);
	return -1;
}


const void *W_GetLumpByNum(int16_t num)
{
	return vardata[fileinfo[num].var] + fileinfo[num].offset;
}


const void *W_TryGetLumpByNum(int16_t num)
{
	return W_GetLumpByNum(num);
}


const void *W_GetLumpByNumAutoFree(int16_t num)
{
	return W_GetLumpByNum(num);
}


boolean W_IsLumpCached(int16_t num)
{
	UNUSED(num);
	return true;
}


int16_t W_GetFirstInt16(int16_t num)
{
	return *(const int16_t *)W_GetLumpByNum(num);
}


void W_ReadLumpByNum(int16_t num, void *ptr)
{
	memcpy(ptr, W_GetLumpByNum(num), fileinfo[num].size);
}

#include "gamePalette.h"
#include <string.h>

#ifdef __CC65__
#pragma rodata-name (push, "BANKRAM0F")
#pragma code-name (push, "BANKRAM0F")
#endif

/* Palette values from ScummVM engines/agi/palette.h in VERA 0xRGB format. */
static const unsigned int paletteAmigaV1[GAME_PALETTE_COLOUR_COUNT] = {
	0x000, 0x00F, 0x080, 0x0DB, 0xC00, 0xB7D, 0x850, 0xBBB,
	0x777, 0x0BF, 0x0E0, 0x0FD, 0xF98, 0xF70, 0xEE0, 0xFFF
};

static const unsigned int paletteAmigaV2[GAME_PALETTE_COLOUR_COUNT] = {
	0x000, 0x00F, 0x080, 0x0DB, 0xC00, 0xB7D, 0x850, 0xBBB,
	0x777, 0x0BF, 0x0E0, 0x0FD, 0xF98, 0xD0F, 0xEE0, 0xFFF
};

static const unsigned int paletteAmigaV3[GAME_PALETTE_COLOUR_COUNT] = {
	0x000, 0x00B, 0x0B0, 0x0BB, 0xB00, 0xB0B, 0xC70, 0xBBB,
	0x777, 0x00F, 0x0F0, 0x0FF, 0xF00, 0xF0F, 0xFF0, 0xFFF
};

static const unsigned int paletteAppleIIgs[GAME_PALETTE_COLOUR_COUNT] = {
	0x000, 0x00F, 0x080, 0x0DB, 0xC00, 0xB7D, 0x850, 0xBBB,
	0x777, 0x0BF, 0x0E0, 0x0FD, 0xF98, 0xD9F, 0xEE0, 0xFFF
};

static const unsigned int paletteEga[GAME_PALETTE_COLOUR_COUNT] = {
	0x000, 0x00A, 0x0A0, 0x0AA, 0xA00, 0xA0A, 0xA50, 0xAAA,
	0x555, 0x55F, 0x5F5, 0x5FF, 0xF55, 0xF5F, 0xFF5, 0xFFF
};

typedef struct {
	const char* gameId;
	const unsigned int* palette;
} GamePaletteMapping;

#ifdef __CC65__
#include <ascii_charmap.h>
#endif

static const GamePaletteMapping gamePaletteMappings[] = {
	{ "KQ1", paletteAmigaV1 },
	{ "KQ2", paletteAmigaV1 },
	{ "KQ3", paletteAmigaV1 },
	{ "KQ4", paletteAppleIIgs },
	{ "SQ1", paletteAmigaV1 },
	{ "SQ2", paletteAmigaV2 },
	{ "LSL1", paletteAmigaV1 },
	{ "LLLLL", paletteAmigaV1 },
	{ "PQ", paletteAmigaV3 },
	{ "PQ1", paletteAmigaV3 },
	{ "GR", paletteAmigaV3 },
	{ "MH1", paletteAmigaV3 },
	{ "MH2", paletteAmigaV3 },
	{ "BC", paletteAmigaV1 },
	{ "MG", paletteAppleIIgs },
	{ "MUMG", paletteAppleIIgs },
	{ "DD", paletteAmigaV1 },
	{ "DDP", paletteAmigaV1 }
};

#ifdef __CC65__
#include <cbm_petscii_charmap.h>
#endif

const unsigned int* gamePaletteForId(const char* gameId)
{
	byte i;

	if (gameId == 0)
	{
		return paletteEga;
	}

	for (i = 0; i < sizeof(gamePaletteMappings) / sizeof(gamePaletteMappings[0]); i++)
	{
		if (strcmp(gameId, gamePaletteMappings[i].gameId) == 0)
		{
			return gamePaletteMappings[i].palette;
		}
	}

	return paletteEga;
}

#ifdef __CC65__
#pragma code-name (pop)
#pragma rodata-name (pop)
#endif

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

#ifdef __CC65__
#include <ascii_charmap.h>
#endif

/*
 * Raw set.game.id values from logic 0 of every Sierra AGI release.
 * PC-only releases (AGID, DEMO, XMAS, XM86) intentionally keep the EGA
 * fallback, as do unknown and fan-made game IDs.
 */
const unsigned int* gamePaletteForId(const char* gameId)
{
	const unsigned int* palette = paletteEga;

	if (gameId == 0)
	{
		return paletteEga;
	}

	switch (gameId[0])
	{
		case 'B':
			if (strcmp(gameId, "BC") == 0) palette = paletteAmigaV1;
			break;
		case 'D':
			if (strcmp(gameId, "DD") == 0 || strcmp(gameId, "DDP") == 0) palette = paletteAmigaV1;
			break;
		case 'G':
			if (strcmp(gameId, "GR") == 0) palette = paletteAmigaV3;
			break;
		case 'K':
			if (strcmp(gameId, "KQ1") == 0 || strcmp(gameId, "KQ2") == 0 || strcmp(gameId, "KQ3") == 0)
			{
				palette = paletteAmigaV1;
			}
			else if (strcmp(gameId, "KQ4") == 0 || strcmp(gameId, "KQ4D") == 0)
			{
				palette = paletteAppleIIgs;
			}
			break;
		case 'L':
			if (strcmp(gameId, "LSL1") == 0 || strcmp(gameId, "LLLLL") == 0) palette = paletteAmigaV1;
			break;
		case 'M':
			if (strcmp(gameId, "MG") == 0 || strcmp(gameId, "MUMG") == 0)
			{
				palette = paletteAppleIIgs;
			}
			else if (strcmp(gameId, "MH1") == 0 || strcmp(gameId, "MH2") == 0)
			{
				palette = paletteAmigaV3;
			}
			break;
		case 'P':
			if (strcmp(gameId, "PQ") == 0 || strcmp(gameId, "PQ1") == 0) palette = paletteAmigaV3;
			break;
		case 'S':
			if (strcmp(gameId, "SQ1") == 0)
			{
				palette = paletteAmigaV1;
			}
			else if (strcmp(gameId, "SQ2") == 0)
			{
				palette = paletteAmigaV2;
			}
			break;
	}

	return palette;
}

#ifdef __CC65__
#include <cbm_petscii_charmap.h>
#endif

#ifdef __CC65__
#pragma code-name (pop)
#pragma rodata-name (pop)
#endif

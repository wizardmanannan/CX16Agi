#include <assert.h>
#include <stdio.h>
#include <string.h>

#include "gamePalette.h"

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

static void assertPalette(const char* gameId, const unsigned int* expected)
{
	const unsigned int* actual = gamePaletteForId(gameId);
	int i;

	assert(actual != 0);
	for (i = 0; i < GAME_PALETTE_COLOUR_COUNT; i++)
	{
		if (actual[i] != expected[i])
		{
			printf("palette mismatch for %s at %d: got %04X expected %04X\n",
				gameId != 0 ? gameId : "(null)", i, actual[i], expected[i]);
			assert(actual[i] == expected[i]);
		}
	}
}

int main(void)
{
	assertPalette("KQ1", paletteAmigaV1);
	assertPalette("KQ2", paletteAmigaV1);
	assertPalette("KQ3", paletteAmigaV1);
	assertPalette("KQ4", paletteAppleIIgs);
	assertPalette("KQ4D", paletteAppleIIgs);
	assertPalette("SQ1", paletteAmigaV1);
	assertPalette("SQ2", paletteAmigaV2);
	assertPalette("LSL1", paletteAmigaV1);
	assertPalette("LLLLL", paletteAmigaV1);
	assertPalette("PQ", paletteAmigaV3);
	assertPalette("PQ1", paletteAmigaV3);
	assertPalette("GR", paletteAmigaV3);
	assertPalette("MH1", paletteAmigaV3);
	assertPalette("MH2", paletteAmigaV3);
	assertPalette("BC", paletteAmigaV1);
	assertPalette("MG", paletteAppleIIgs);
	assertPalette("MUMG", paletteAppleIIgs);
	assertPalette("DD", paletteAmigaV1);
	assertPalette("DDP", paletteAmigaV1);
	/* PC-only releases and unknown or fan-made IDs keep EGA. */
	assertPalette("AGID", paletteEga);
	assertPalette("DEMO", paletteEga);
	assertPalette("XMAS", paletteEga);
	assertPalette("XM86", paletteEga);
	assertPalette("UNKNOWN", paletteEga);
	assertPalette("", paletteEga);
	assertPalette(0, paletteEga);
	assertPalette("KQ", paletteEga);
	assertPalette("KQ1X", paletteEga);
	assertPalette("kq1", paletteEga);

	printf("Game palette tests passed\n");
	return 0;
}

#include "paletteManager.h"
#include "gamePalette.h"
#include "graphics.h"

#pragma bss-name (push, "BANKRAM0F")
int allocatedPaletteOwners[NO_MANAGED_PALETTES];
byte palettesAllocated;
const unsigned int* activeGamePalette;
#pragma bss-name (pop)

//#define VERBOSE_PALETTE_MANAGER

#pragma code-name (push, "BANKRAM0F")
byte bFInitPaletteManager()
{
	memset(allocatedPaletteOwners, 0, NO_MANAGED_PALETTES);
	palettesAllocated = 0;
}

byte bFGetPalette(int id, PaletteGetResult* result)
{
	byte i;
	byte allocatedPalette;

#ifdef VERBOSE_PALETTE_MANAGER
	printf("gp1. the id is %d\n", id);
#endif // VERBOSE_PALETTE_MANAGER


	if(id == 0)
	{
		*result = AlreadyAllocated; //Palette 0 is a special case it is always there as the first palette entry, because it needs to be used by the background
		return 0;
	}

	if (palettesAllocated == NO_MANAGED_PALETTES)
	{
		*result = FailToAllocate;

		return 0;
	}

#ifdef VERBOSE_PALETTE_MANAGER
	printf("gp2. the number of available palettes are %d\n", NO_MANAGED_PALETTES - palettesAllocated);
#endif // VERBOSE_PALETTE_MANAGER


	for (i = 0; i < palettesAllocated; i++)
	{
		if (allocatedPaletteOwners[i] == id)
		{
#ifdef VERBOSE_PALETTE_MANAGER
			printf("gp3. we are now returning %d\n",i);
#endif // VERBOSE_PALETTE_MANAGER

			*result = AlreadyAllocated;
			return i + BASE_MANAGED_PALETTE;
		}
	}
	
	*result = Allocated;

#ifdef VERBOSE_PALETTE_MANAGER
	printf("gp4. allocating %d\n", palettesAllocated);
#endif

	allocatedPalette = palettesAllocated++;
	allocatedPaletteOwners[i] = id;

	return allocatedPalette + BASE_MANAGED_PALETTE;
}

void bFRemoveLastPalette()
{
	if(palettesAllocated)
	{
		allocatedPaletteOwners[--palettesAllocated] = 0;
	}
}

void bFSetGamePalette(const char* gameId)
{
	const unsigned int* palette;
	unsigned int colour;
	byte i;

	palette = gamePaletteForId(gameId);
	/* Slot 0 already holds the EGA palette after b6InitGraphics. */
	if (activeGamePalette == palette ||
		(activeGamePalette == 0 && palette == gamePaletteForId(0)))
	{
		return;
	}
	activeGamePalette = palette;

	asm("sei");
	SET_VERA_ADDRESS(PALETTE_START, 0, 1);

	for (i = 0; i < COLOURS_PER_PALETTE; i++)
	{
		colour = palette[i];
		WRITE_BYTE_VAR_TO_ASSM(colour, VERA_data0);
		WRITE_BYTE_VAR_TO_ASSM(colour >> 8, VERA_data0);
	}

	REENABLE_INTERRUPTS();
}

#pragma code-name (pop)

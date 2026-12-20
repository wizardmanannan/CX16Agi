#ifndef _PALETTE_MANAGER_H_
#define _PALETTE_MANAGER_H_


#include "general.h"
#ifdef __CX16__
#include "memoryManager.h"
#endif

#define BASE_SPRITE_ID 0
#define BASE_TEXT_ID 16

#define BASE_MANAGED_PALETTE 4 //First 4 entries 0, 1,2 and 3 are hard coded
#define NO_PALETTES 16
#define COLOURS_PER_PALETTE 16
#define NO_MANAGED_PALETTES (NO_PALETTES - BASE_MANAGED_PALETTE)
#define BYTES_PER_PALETTE_COLOUR 2


/* One result byte is written by the assembly allocator. */
typedef byte PaletteGetResult;
enum
{
	Allocated = 0,
	AlreadyAllocated = 1,
	FailToAllocate = 2
};

#ifdef __CX16__
#pragma wrapped-call (push, trampoline, PALETTE_MANAGER_BANK)
#endif
void bFInitPaletteManager();
byte bFGetPalette(int id, PaletteGetResult* result);
void bFSetGamePalette(const char* gameId);
void bFRemoveLastPalette();
void bFScene(byte picture);
void bFNextMode(void);
void bFBeforeOverlay(void);
void bFAfterOverlay(void);
#ifdef __CX16__
#pragma wrapped-call (pop)
#endif

#endif


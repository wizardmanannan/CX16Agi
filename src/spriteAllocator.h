#ifndef _SPRITEALLOCATOR_H_
#define _SPRITEALLOCATOR_H_

#include "memoryManager.h"
#include "graphics.h"

#define VRAM_START 0xEA00 //Base VRAM address
#define VRAM_SIZE 69120 //Total available VRAM for sprites
#define BLOCK_SIZE 32 //8x8 block size at 4 bits per pixel

#define TOTAL_REAL_BLOCKS (VRAM_SIZE / BLOCK_SIZE)
#define TOTAL_BLOCKS 2304
#define SPRITE_ALLOC_TERMINATOR 0xFF
#define FAST_LOOKUP_SIZE 130

/* Keep this build-time override consistent with spriteAllocatorAsm.s. */
#ifndef SPRITE_MEMORY_LOW_BLOCKS
#define SPRITE_MEMORY_LOW_BLOCKS 512 /* 16 KiB of free 32-byte blocks */
#endif

/* Unbanked DATA: these remain readable while another RAM bank is selected. */
extern volatile unsigned int spriteFreeBlocks;
extern volatile boolean spriteMemoryLow;

typedef enum {
	SPR_SIZE_8 = 8,
	SPR_SIZE_16 = 16,
	SPR_SIZE_32 = 32, //Out of order on purpose so as not to break memory allocator. Will change this again
	SPR_SIZE_64 = 64
} SpriteAllocationSize;

#pragma wrapped-call (push, trampoline, SPRITE_MEMORY_MANAGER_BANK)
void bDInitSpriteMemoryManager();
VeraSpriteAddress bDFindFreeVramBlock(SpriteAllocationSize width, SpriteAllocationSize height);
extern void bDDeleteAllocation(VeraSpriteAddress address, SpriteAllocationSize width, SpriteAllocationSize height);
extern void bDResetSpriteMemoryManager();
extern void bDMarkForDeletion(SpriteAllocationSize width, SpriteAllocationSize height, VeraSpriteAddress addr);
extern void bDRunSpriteGarbageCollector();
//Warning must pop return addresses of system stack after call. The number of return addresses will be 2 * number. 
//The first value popped off will be the middle byte of the first result, and the second the high byte of the first result and so on until the last result
//The low byte of the result is always zero and is therefore omitted from the stack
#pragma wrapped-call (pop)

/* Unbanked; retains discarded images still displayed or queued for display. */
extern void collectUnreferencedSpriteGarbage(void);

extern boolean bEAllocateSpriteMemoryBulk(SpriteAllocationSize width, SpriteAllocationSize height, byte number);

#define MAX_BULK_ALLOCATED_SIZE 256
#define MAX_BULK_ALLOCATED_SPRITES (MAX_BULK_ALLOCATED_SIZE / sizeof(VeraSpriteAddress))

#endif

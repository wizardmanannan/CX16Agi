/**************************************************************************
** VIEW.H
**************************************************************************/

#ifndef _VIEW_H_
#define _VIEW_H_

#include "general.h"
#include "stub.h"
#include "memoryManager.h"
#include "agifiles.h"
#include "picture.h"
#include "spriteAllocator.h"
#include "paletteManager.h"
#include "helpers.h"
#include "irq.h"
#include "celToVeraZp.h"
#include "fixed.h"
#include <limits.h>
#include "movement.h"

#define MAX_JOINED_SPRITES 6
// Same-bank split pointer tables hold 16 row-major pieces.
#define MAX_SPLIT_PIECES 16
#define PALETTE_NOT_SET 255

extern byte* var;

#define DRAWN         0x0001
#define IGNOREBLOCKS  0x0002
#define FIXEDPRIORITY 0x0004
#define IGNOREHORIZON 0x0008
#define UPDATE        0x0010
#define CYCLING       0x0020
#define ANIMATED      0x0040
#define MOTION        0x0080
#define ONWATER       0x0100
#define IGNOREOBJECTS 0x0200
#define ONLAND        0x0800
#define FIXLOOP       0x2000

#define MAX_SPRITES_SLOTS_PER_VIEW_TAB 6
extern BITMAP* spriteScreen;

extern void getViewTab(ViewTable* returnedViewTab, byte viewTabNumber);
extern void setViewTab(ViewTable* viewTab, byte viewTabNumber);

extern void getLoadedView(View* returnedLoadedView, byte loadedViewNumber);
extern void setLoadedView(View* loadedView, byte loadedViewNumber);

void getLoadedLoop(View* loadedView, Loop* returnedLocalLoop, byte localLoopNumber);
void getLoadedCel(Loop* loadedLoop, Cel* localCell, byte localCellNumber);

#pragma wrapped-call (push, trampoline, VIEW_CODE_BANK_1)
PaletteGetResult b9LoadViewFile(byte viewNum);
void b9DiscardView(byte viewNum);
void b9SetView(byte viewNum, byte entryNum);
extern void b9SetCel(ViewTable* localViewTab, byte entryNum, byte celNum);
extern void b9SetLoop(ViewTable* localViewTab, byte entryNum, byte loopNum);
extern void b9AddToPic(int vNum, int lNum, int cNum, int x, int y, int pNum, int bCol);
extern void b9CelToVera(Cel* localCel, byte celBank, long veraAddress, byte bCol, byte drawingAreaWidth, byte x, byte y, byte pNum, byte noVeraSlots);
#pragma wrapped-call (pop)

/* localCel is in unbanked RAM; x/y are AGI coordinates with y at the base.
** Uses the shared picture work buffer. The wrapped call restores the caller's
** RAM bank; nonempty cels leave VERA CTRL and FX_CTRL at zero.
*/
#pragma wrapped-call (push, trampoline, PICTURE_CEL_CODE_BANK)
void bEDrawCelToPicture(Cel* localCel, int x, int y, byte priority, byte border);
#pragma wrapped-call (pop)

#pragma wrapped-call (push, trampoline, VIEW_CODE_BANK_2)
extern void bAPopulatePrecomputedPriorityTable();
extern void bAResetSpriteMemory(boolean clearBuffer);
extern void bAInitViews();
extern void bAInitObjects();
extern void bAWander(ViewTable* localViewTab, byte entryNum);
extern void bBUpdateObj(int entryNum);
extern void bAResetViews();
#pragma wrapped-call (pop)

#pragma wrapped-call (push, trampoline, VIEW_CODE_BANK_3)
extern void bBUpdateObjects();
#pragma wrapped-call (pop)

#pragma wrapped-call (push, trampoline, VIEW_CODE_BANK_4)
extern void bCCalcObjMotion();
#pragma wrapped-call (pop)

#pragma wrapped-call (push, trampoline, SPRITE_UPDATED_BANK)
extern void bEClearMetadata(byte entryNum);
extern void bEClearSpriteAttributes();
extern void bEInvalidateSpriteImage(byte entryNum);
extern void bEInvalidateSpriteImages(void);
SpriteAllocationSize bEGetSpriteAllocateSize(SpriteAttributeSize spriteAttributeSize);
extern void bEClearVeraSprite(byte celWidth, byte celHeight);
#pragma wrapped-call (pop)

extern byte priorityBase;

#define MIN_PRIORITY 4
#define MAX_PRIORITY 15

#define SET_VERA_ADDRESS_ZP(loopVeraAddress, VERA_ADDRESS, VERA_ADDRESS_HIGH) \
    do { \
        _assmULong = loopVeraAddress; \
		asm("lda %v", _assmULong); \
		asm("sta %w", VERA_ADDRESS); \
        asm("lda %v + 1", _assmULong); \
        asm("sta %w + 1", VERA_ADDRESS); \
        asm("lda %v + 2", _assmULong); \
        asm("sta %w", VERA_ADDRESS_HIGH); \
    } while (0)


#endif   /* _VIEW_H_ */


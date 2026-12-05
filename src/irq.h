#ifndef _IRQ_H_
#define _IRQ_H_

#include "general.h"
#include "memoryManager.h"
#include "helpers.h"

typedef enum {
    DONT_CHANGE = 0,
    BLANK_SCREEN = 1,
    TEXT_ONLY = 2,
    NORMAL = 3,
    DISPLAY_TEXT = 4,
    L0_L1_ONLY = 5,
    CLEAR = 6,
    DISPLAY_GRAPHICS = 7, //Used to handle the 'graphics' command
    SHOW_OBJ = 8,
    CLEAR_OBJ = 9,
    SET_BACKGROUND = 10,
    HIGHLIGHT_INVENTORY_ROW = 11
} IRQ_COMMAND;

extern unsigned int vSyncCounter; //Updated by the 60 Hz VSYNC IRQ.
extern volatile byte lastMainLoopCounter; //Acknowledged by the ordinary graphics IRQ.

/* Unbanked, nestable picture-update guard. begin returns the incoming I-bit
** and leaves interrupts in that state. Pass its token to end after all VERA
** work is complete. While guarded, IRQs service sound/time but defer graphics,
** pending display commands and the KERNAL mouse/cursor handler.
*/
extern byte beginPictureUpdate(void);
extern void endPictureUpdate(byte previousInterruptState);
extern volatile unsigned int pictureIrqDepth;

//Only to be called directly by bank 6
extern void b6SetAndWaitForIrqStateAsm(IRQ_COMMAND state);

#pragma wrapped-call (push, trampoline, IRQ_BANK)
extern void b6SetAndWaitForIrqState(IRQ_COMMAND state);
#pragma wrapped-call (pop)

#define VSYNC_BIT 1
#define VERA_ISR 0x9F27

#define REENABLE_INTERRUPTS() \
do { \
    asm("lda #%w", VSYNC_BIT); \
    asm("sta %w", VERA_ISR); \
    asm("cli"); \
  \
} while (0);

#endif

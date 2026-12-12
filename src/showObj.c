#include "showObj.h"
#include <string.h>

extern unsigned int b11ShowObjSpriteAddressShifted[MAX_SPLIT_PIECES];
extern byte b11ShowObjSprAttr7;
extern int b11ShowObjX;
extern byte b11ShowObjY;
extern byte b11VeraSlots;
extern byte b11ShowObjColumns;
extern byte b11ShowObjFlip;


#pragma code-name (push, "BANKRAM11")
/* AGI show.obj close-up.
 *
 * Loads view objNum, allocates VERA sprite VRAM for loop 0 / cel 0
 * (one block per Vera slot if the cel is split), blits the pixel data,
 * then asks the IRQ to program the last 16 sprite attributes. Pieces are
 * in row-major source order, with horizontal mirroring applied by VERA.
 * The full image is parked at the bottom centre of the picture area.
 *
 * After the description box and Enter/Esc, CLEAR_OBJ deactivates those
 * sprite slots; allocations, view, and any extra palette are then released.
 */
void b11ShowObj(byte objNum)
{
   View localView;
   Loop localLoop;
   Cel localCel;
   SpriteAllocationSize spriteAllocationWidth, spriteAllocationHeight;
   VeraSpriteAddress spriteAddress[MAX_SPLIT_PIECES];
   PaletteGetResult paletteGetResult;
   byte palette = 0, i, ch;
   byte pieces, previousInterruptState;
   boolean outOfSpriteMemory = FALSE;


   /* May claim a free palette; see the Allocated check at the end. */
   paletteGetResult = b9LoadViewFile(objNum);

   getLoadedView(&localView, objNum);
   getLoadedLoop(&localView, &localLoop, 0);   /* show.obj always uses loop 0 */
   getLoadedCel(&localLoop, &localCel, 0);     /* and cel 0 */
   pieces = localCel.splitSegments;
   memset(spriteAddress, 0, sizeof(spriteAddress));

   /* AGI allocation size -> VERA sprite size enum for the allocator. */
   spriteAllocationWidth = bEGetSpriteAllocateSize(localLoop.allocationWidth);
   spriteAllocationHeight = bEGetSpriteAllocateSize(localLoop.allocationHeight);

   /* One VRAM block per Vera slot. Raw address is kept for free;
    * >>5 form is what the IRQ writes into sprite attrs 0–1.
    * A failed alloc sets outOfSpriteMemory and leaves later entries 0.
    */
   previousInterruptState = beginPictureUpdate();
   for (i = 0; i < pieces && !outOfSpriteMemory; i++)
   {
      spriteAddress[i] = bDFindFreeVramBlock(spriteAllocationWidth, spriteAllocationHeight);
      b11ShowObjSpriteAddressShifted[i] = spriteAddress[i] >> 5;

      outOfSpriteMemory = !spriteAddress[i];

   }

   if (!outOfSpriteMemory)
   {
      for (i = 0; i < pieces; i++)
      {
         *((byte*)SPLIT_COUNTER) = i + 1;

         /* Clear this slot's VRAM before writing the cel pixels. */
         SET_VERA_ADDRESS_ZP(spriteAddress[i], VERA_ADDRESS, VERA_ADDRESS_HIGH);
         bEClearVeraSprite(localLoop.allocationWidth, localLoop.allocationHeight);

         if (pieces > 1)
         {
            /* Bank + segment table for the current slice of a split cel. */
            *((byte*)(SPLIT_CEL_BANK)) = localCel.splitCelBank;
            *((byte***)(SPLIT_CEL_SEGMENTS)) = localCel.splitCelPointers;
         }

         /* Blit this slot into the VRAM just reserved.
          * MAX_PRIORITY so the close-up sits above the picture.
          */
         b9CelToVera(&localCel, localLoop.celsBank, spriteAddress[i], MAX_PRIORITY, spriteAllocationWidth / 2, 0, 0, MAX_PRIORITY, pieces);
      }

      /* Position of the first source piece; the IRQ advances columns and
       * starts a new row every veraSlotsWidth pieces. */
      b11ShowObjX = PICTURE_WIDTH - localCel.width;
      if (localCel.flipped)
         b11ShowObjX += localCel.width * 2 - spriteAllocationWidth;
      b11ShowObjY = 204 - localCel.height;
      b11ShowObjColumns = localCel.veraSlotsWidth;
      b11ShowObjFlip = localCel.flipped;

      /* Attr 7 written by the IRQ: H-size << 6 | W-size << 4 | palette. */
      b11ShowObjSprAttr7 = localLoop.allocationHeight << 6 | localLoop.allocationWidth << 4 | localLoop.palette;

      /* Slot count. The IRQ ASLs this so it can CPY against a byte index
       * into the 16-bit _b11ShowObjSpriteAddressShifted table.
       */
      b11VeraSlots = pieces;
   }
   endPictureUpdate(previousInterruptState);
   if (!outOfSpriteMemory)
      b6SetAndWaitForIrqState(SHOW_OBJ);

   /* Shown even if sprite allocation failed. */
   b3DisplayMessageBox(localView.description, localView.codeBlockBank, AUTO_CALC_ROW, AUTO_CALC_COLUMN, TEXTBOX_PALETTE_NUMBER, DEFAULT_BOX_WIDTH, TRUE, FIRST_TEXT_ROW);

   do
   {
      GET_IN(ch);                     // Get keyboard input

   } while (ch != KEY_ESC && ch != KEY_ENTER);

   b3ClearLastPlacedText();
   /* Zeros the enable byte of up to MAX_SHOW_OBJ_SPLIT_SPRITES
    * reserved attributes. Harmless if they were never programmed.
    */
   b6SetAndWaitForIrqState(CLEAR_OBJ); //Doesn't matter is we clear the sprite attributes if we didn't display anything due to out of memory; this just deactivates sprites, which will have no effect if they were never displayed


   /* Free any slot that actually received an address.
    * Outside the success path: a multi-slot object can allocate some
    * blocks and then fail.
    */
   for (i = 0; i < pieces; i++)  //A failed allocation may leave a partial group to free.
   {
      if (spriteAddress[i])
      {
         bDDeleteAllocation(spriteAddress[i], spriteAllocationWidth, spriteAllocationHeight);
      }
   }

   /* Give back a palette claimed only for this view. */
   if (paletteGetResult == Allocated) //We only have so many palettes, if we allocate a palette which is not in used by one of the game sprites we should dispose it of
   {
      bFRemoveLastPalette();
   }

   b9DiscardView(objNum);
}

#pragma code-name (pop)

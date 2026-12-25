#include "view.h"

/* add.to.pic paints permanent picture pixels. Hardware sprite transparency
** remapping and sprite-sized split buffers do not apply to this operation.
** Read the original, unsplit RLE data so large cels follow the same path.
**
** Keep the whole file in bank $0E, matching PICTURE_CEL_CODE_BANK in
** the wrapped declaration. This includes helpers added after the painter.
** Like picture.c, read banked resource data through BufferStatus and the
** shared Golden RAM work buffer. Refills switch banks in the existing copy
** helper, then return here with this code bank selected again.
** The caller supplies an unbanked Cel structure so metadata stays accessible.
*/
#pragma code-name ("BANKRAM0E")

#define PICTURE_VERA_BYTE(address) (*(volatile byte*)(address))
#define PICTURE_CTRL PICTURE_VERA_BYTE(VERA_ctrl)
#define PICTURE_ADDR_LOW PICTURE_VERA_BYTE(VERA_addr_low)
#define PICTURE_ADDR_HIGH PICTURE_VERA_BYTE(VERA_addr_high)
#define PICTURE_ADDR_BANK PICTURE_VERA_BYTE(VERA_addr_bank)
#define PICTURE_DATA1 PICTURE_VERA_BYTE(VERA_data1)
#define PICTURE_FX_CTRL PICTURE_VERA_BYTE(0x9f29) /* FX_CTRL with DCSEL = 2. */
/* The priority map packs two AGI pixels per byte. The visual map instead
** uses a whole byte per AGI pixel, duplicating its color horizontally.
*/
#define PRIORITY_ROW_BYTES (PICTURE_WIDTH / 2)

extern byte b9PreComputedPriority[CHAR_MAX];

/* Same-bank helper in pictureCelAsm.s. The two starting addresses are
** for column zero of the top row. [first, limit) is in source columns.
*/
extern void bEDrawPictureRows(BufferStatus* bufferStatus, int top, byte height,
    unsigned int visualRow, unsigned int priorityRow, byte first, byte limit,
    byte origin, byte flipped, byte transparency, byte priority);

/* Port 1 is used for priority reads and writes. ADDR_BANK = 0 selects the
** low 64 KiB of VRAM with auto-increment off, so a read leaves the address
** in place for a later write of the updated packed byte.
*/
static byte picturePriorityByte(unsigned int address)
{
    PICTURE_CTRL = 1;
    PICTURE_ADDR_LOW = (byte)address;
    PICTURE_ADDR_HIGH = (byte)(address >> 8);
    PICTURE_ADDR_BANK = 0;
    return PICTURE_DATA1;
}

/* Write one control-border pixel without changing the neighboring pixel
** in the same byte. Border edges may be off-screen, so clip each write.
*/
static void picturePutPriority(int x, int y, byte priority)
{
    unsigned int address;
    byte packed;

    if (x < 0 || x >= PICTURE_WIDTH || y < 0 || y >= PICTURE_HEIGHT)
        return;

    address = (unsigned int)PRIORITY_START + (unsigned int)y * PRIORITY_ROW_BYTES + (x >> 1);
    packed = picturePriorityByte(address);
    if (x & 1)
        packed = (packed & 0xf0) | priority;
    else
        packed = (packed & 0x0f) | (priority << 4);
    PICTURE_DATA1 = packed;
}

/* Paint a cel into the permanent picture and its priority map.
** x is the left edge; y is the inclusive bottom row (the AGI baseline).
** priority = 0 chooses the baseline's normal priority. border = 0..3 adds
** a control rectangle to the priority map; larger values omit the border.
**
** A nonempty cel uses both VERA address ports as scratch state and returns
** with CTRL = 0 and FX_CTRL = 0. Callers must set up their next VERA access;
** their old address pointers and increment settings are not restored.
** Empty cels return without touching VERA or the picture-update guard.
**
** The main steps are: guard the update, resolve the banked priority table,
** decode and priority-test each buffered RLE pixel, add the optional control
** border, then invalidate sprite masks and restore the interrupt state.
** The normal wrapped-call trampoline restores the caller's RAM bank.
*/
void bEDrawCelToPicture(Cel* cel, int x, int y, byte priority, byte border)
{
    byte previousInterruptState;
    BufferStatus localBufferStatus;
    byte first, limit, origin, leftClip, rightClip;
    int top, boxTop, boxX, boxY, baseline;

    if (cel->width == 0 || cel->height == 0)
        return;

    /* Defer graphics IRQ work while these ports and the picture are in use.
    ** IRQ sound playback and timekeeping can continue if interrupts were
    ** enabled on entry.
    ** Keep the returned token so nested callers retain their original IRQ
    ** state when this update ends.
    */
    previousInterruptState = beginPictureUpdate();
    /* The guarded IRQ saves and restores the current VERA state around its
    ** sound work, allowing these accesses to resume where they stopped.
    ** We do not also save the caller's old pointers: DATA0 is workspace for
    ** visual pixels and DATA1 for packed priorities throughout this call.
    ** CTRL = 4 selects DCSEL = 2, exposing FX_CTRL at $9f29. Disable FX for
    ** ordinary byte accesses and leave it disabled on return.
    */
    PICTURE_CTRL = 4;
    PICTURE_FX_CTRL = 0;

    /* Borrow the work buffer for the priority table before filling it with
    ** cel bytes. Resolve both automatic priority and border height now, so
    ** painting never needs to select the table's bank over its own code.
    */
    if (priority == 0 || (border <= 3 && y >= 0 && y < PICTURE_HEIGHT)) {
        memCpyBanked(GOLDEN_RAM_WORK_AREA, b9PreComputedPriority,
                    VIEW_CODE_BANK_1, PICTURE_HEIGHT);

        /* Automatic priority uses the bottom of the whole cel. Clamp only
        ** this lookup; pixel clipping still uses the original coordinates.
        */
        if (priority == 0) {
            baseline = y;
            if (baseline < 0)
                baseline = 0;
            else if (baseline >= PICTURE_HEIGHT)
                baseline = PICTURE_HEIGHT - 1;
            priority = GOLDEN_RAM_WORK_AREA[baseline];
        }

        if (border <= 3 && y >= 0 && y < PICTURE_HEIGHT) {
            boxTop = y;
            while (boxTop > 0 && y - boxTop + 1 < cel->height &&
                   GOLDEN_RAM_WORK_AREA[boxTop - 1] == GOLDEN_RAM_WORK_AREA[y])
                boxTop--;
        }
    }
    priority &= 15; /* The priority map stores four bits per pixel. */

    /* Clip just once. Convert the visible interval back to source order
    ** for mirrored cels. The origin is x for forward runs, or the exclusive
    ** right edge for mirrored runs. Only the low byte is needed because
    ** adding/subtracting a clipped column always gives a visible screen x.
    */
    first = limit = 0;
    origin = (byte)x;
    if (x < PICTURE_WIDTH && x > -(int)cel->width) {
        leftClip = x < 0 ? -x : 0;
        rightClip = x + cel->width > PICTURE_WIDTH ? x + cel->width - PICTURE_WIDTH : 0;
        if (cel->flipped) {
            origin = (byte)(x + cel->width);
            first = rightClip;
            limit = cel->width - leftClip;
        } else {
            first = leftClip;
            limit = cel->width - rightClip;
        }
    }

    /* Start at the top of the cel, even when that row is clipped. The
    ** assembly loop consumes every row in order, advancing both addresses
    ** by one row stride. It never uses a clipped address to access VRAM.
    ** GET_NEXT_ABS shares picture.c's 500-byte Golden RAM reader. The
    ** BufferStatus must remain on the unbanked stack during refills.
    */
    localBufferStatus.bankedData = cel->bmp;
    localBufferStatus.bank = cel->bitmapBank;
    localBufferStatus.bufferCounter = 0;
    b5RefreshBuffer(&localBufferStatus);
    top = y - cel->height + 1;
    bEDrawPictureRows(&localBufferStatus, top, cel->height,
        (unsigned int)(top + STARTING_ROW) * BYTES_PER_ROW,
        (unsigned int)PRIORITY_START + (unsigned int)top * PRIORITY_ROW_BYTES,
        first, limit, origin, cel->flipped, cel->transparency, priority);

    /* The optional border changes only the priority map, not visible color.
    ** Its top was resolved from the baseline's priority band before the
    ** work buffer was reused for RLE, bounded by cel height and screen top.
    ** This is a hollow rectangle around that band, not an outline of the
    ** whole cel image.
    ** Values 4..15 request no border.
    */
    if (border <= 3 && y >= 0 && y < PICTURE_HEIGHT) {
        /* Draw the bottom/top edges, then the sides without their corners.
        ** picturePutPriority clips any horizontally off-screen edges.
        */
        for (boxX = x; boxX < x + cel->width; boxX++) {
            picturePutPriority(boxX, y, border);
            if (boxTop != y)
                picturePutPriority(boxX, boxTop, border);
        }
        for (boxY = boxTop + 1; boxY < y; boxY++) {
            picturePutPriority(x, boxY, border);
            picturePutPriority(x + cel->width - 1, boxY, border);
        }
    }

    /* Permanent priority changes invalidate masks baked into sprite images.
    ** Mark the cached images stale so later sprite draws rebuild their masks
    ** against the new picture. This does not free their VRAM allocations.
    ** Keep the invalidation inside this picture-update guard.
    */
    bEInvalidateSpriteImages();

    /* Leave the ordinary VERA register bank and address port 0 selected.
    ** FX remains disabled; the address pointers are deliberately unspecified.
    ** Finish all VERA work before releasing the picture-update guard.
    ** The enclosing wrapped call restores RAM_BANK after this function returns.
    */
    PICTURE_CTRL = 0;
    endPictureUpdate(previousInterruptState);
}

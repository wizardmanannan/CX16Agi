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
#define PICTURE_DATA0 PICTURE_VERA_BYTE(VERA_data0)
#define PICTURE_DATA1 PICTURE_VERA_BYTE(VERA_data1)
#define PICTURE_FX_CTRL PICTURE_VERA_BYTE(0x9f29) /* FX_CTRL with DCSEL = 2. */
/* The priority map packs two AGI pixels per byte. The visual map instead
** uses a whole byte per AGI pixel, duplicating its color horizontally.
*/
#define PRIORITY_ROW_BYTES (PICTURE_WIDTH / 2)

extern byte b9PreComputedPriority[CHAR_MAX];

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

static byte picturePriorityNibble(byte packed, byte odd)
{
    /* Even x occupies the high nibble; odd x occupies the low nibble. */
    return odd ? (packed & 15) : (packed >> 4);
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
    byte* nextByte;
    byte** data = &nextByte;
    BufferStatus localBufferStatus;
    BufferStatus* bufferStatus = &localBufferStatus;
    byte row, chunk, run, color, odd, packed, originalPriority, effectivePriority;
    unsigned int column, priorityAddress, scanAddress, pictureAddress;
    int screenX, screenY, scanY, boxTop, boxX, boxY, baseline;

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

    /* Use the same 500-byte buffered reader as picture.c. The stream stays
    ** in cel->bitmapBank; GET_NEXT refills the shared work area as needed,
    ** including when a run or row terminator falls on a buffer boundary.
    */
    localBufferStatus.bankedData = cel->bmp;
    localBufferStatus.bank = cel->bitmapBank;
    localBufferStatus.bufferCounter = 0;
    *data = GOLDEN_RAM_WORK_AREA;
    b5RefreshBuffer(bufferStatus);

    /* RLE rows are stored top-to-bottom, while y names the bottom row. */
    screenY = y - cel->height + 1;
    for (row = 0; row < cel->height; row++, screenY++) {
        column = 0;
        /* Each nonzero byte is [4-bit color | 4-bit run length]; zero ends
        ** the row. A row need not describe its full width: an omitted tail
        ** leaves the existing picture untouched.
        */
        while (TRUE) {
            GET_NEXT(chunk);
            if (chunk == 0)
                break;
            run = chunk & 15;
            color = chunk >> 4;
            while (run--) {
                /* Mirror the destination x, keeping the source stream in
                ** its original order. x remains the cel's left edge.
                */
                screenX = cel->flipped ? x + cel->width - 1 - column : x + column;
                /* Skip writes for transparent or clipped pixels, but keep
                ** consuming the run so later pixels and rows stay aligned.
                */
                if (column < cel->width && color != cel->transparency &&
                    screenX >= 0 && screenX < PICTURE_WIDTH &&
                    screenY >= 0 && screenY < PICTURE_HEIGHT) {
                    odd = (byte)screenX & 1;
                    priorityAddress = (unsigned int)PRIORITY_START +
                        (unsigned int)screenY * PRIORITY_ROW_BYTES + (screenX >> 1);
                    packed = picturePriorityByte(priorityAddress);
                    originalPriority = picturePriorityNibble(packed, odd);
                    effectivePriority = originalPriority;

                    /* Preserve existing control values 0..2 while painting
                    ** the cel; the optional border is a separate step below.
                    ** For visibility only, look down this same x column
                    ** until finding a value above 2. Keep the original
                    ** value separate from this effective display priority.
                    ** Value 3 is not part of this scan/preservation rule.
                    */
                    scanY = screenY;
                    scanAddress = priorityAddress;
                    while (effectivePriority <= 2 && ++scanY < PICTURE_HEIGHT) {
                        scanAddress += PRIORITY_ROW_BYTES;
                        effectivePriority = picturePriorityNibble(picturePriorityByte(scanAddress), odd);
                    }

                    /* Larger priorities are in front; equal priorities
                    ** allow this new pixel to replace the old one. If the
                    ** scan reached the bottom with only control values,
                    ** there is no display priority to block this pixel.
                    */
                    if (effectivePriority <= 2 || effectivePriority <= priority) {
                        if (originalPriority > 2) {
                            /* Replace just this pixel's priority nibble,
                            ** preserving its neighbor in the packed byte.
                            */
                            if (odd)
                                packed = (packed & 0xf0) | priority;
                            else
                                packed = (packed & 0x0f) | (priority << 4);
                            PICTURE_CTRL = 1;
                            PICTURE_ADDR_LOW = (byte)priorityAddress;
                            PICTURE_ADDR_HIGH = (byte)(priorityAddress >> 8);
                            PICTURE_ADDR_BANK = 0;
                            PICTURE_DATA1 = packed;
                        }

                        /* The visual picture is vertically offset within
                        ** the bitmap. One AGI pixel covers two 4-bit screen
                        ** pixels, so both nibbles receive the original cel
                        ** color, with no sprite transparency remapping.
                        */
                        pictureAddress = (unsigned int)(screenY + STARTING_ROW) * BYTES_PER_ROW + screenX;
                        PICTURE_CTRL = 0;
                        PICTURE_ADDR_LOW = (byte)pictureAddress;
                        PICTURE_ADDR_HIGH = (byte)(pictureAddress >> 8);
                        PICTURE_ADDR_BANK = 0;
                        PICTURE_DATA0 = (color << 4) | color;
                    }
                }
                column++;
            }
        }
    }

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

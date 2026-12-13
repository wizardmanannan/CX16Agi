#include "view.h"

/* add.to.pic paints permanent picture pixels. Hardware sprite transparency
** remapping and sprite-sized split buffers do not apply to this operation.
** Read the original, unsplit RLE data so large cels follow the same path.
**
** Keep this code and its helpers unbanked: changing RAM_BANK to read the cel
** must not bank out the instructions we are executing. The caller also
** supplies an unbanked Cel structure, so its metadata stays accessible.
*/
#pragma code-name (push, "CODE")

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
** The main steps are: save shared hardware state, decode and priority-test
** each opaque pixel, add the optional control border, then invalidate
** sprite masks and restore the caller's state.
*/
void drawCelToPicture(Cel* cel, int x, int y, byte priority, byte border)
{
    byte previousBank, savedControl, savedFx, previousInterruptState;
    byte port0Low, port0High, port0Bank, port1Low, port1High, port1Bank;
    byte* data;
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
    previousBank = RAM_BANK;
    savedControl = PICTURE_CTRL;
    /* CTRL bit 0 selects which address registers we are accessing. Save
    ** both ports, including their increment settings, before reusing them.
    ** DATA0 will paint visual pixels; DATA1 will access packed priorities.
    */
    PICTURE_CTRL = 0;
    port0Low = PICTURE_ADDR_LOW;
    port0High = PICTURE_ADDR_HIGH;
    port0Bank = PICTURE_ADDR_BANK;
    PICTURE_CTRL = 1;
    port1Low = PICTURE_ADDR_LOW;
    port1High = PICTURE_ADDR_HIGH;
    port1Bank = PICTURE_ADDR_BANK;
    /* CTRL = 4 selects DCSEL = 2, exposing FX_CTRL at $9f29. Disable FX
    ** behavior for ordinary byte accesses, then restore it on exit.
    */
    PICTURE_CTRL = 4;
    savedFx = PICTURE_FX_CTRL;
    PICTURE_FX_CTRL = 0;

    /* Automatic priority uses the bottom of the whole cel, not the current
    ** row being painted. Clamp only the table lookup; drawing below still
    ** uses the original coordinates and clips pixels against the screen.
    */
    if (priority == 0) {
        baseline = y;
        if (baseline < 0)
            baseline = 0;
        else if (baseline >= PICTURE_HEIGHT)
            baseline = PICTURE_HEIGHT - 1;
        RAM_BANK = VIEW_CODE_BANK_1;
        priority = b9PreComputedPriority[baseline];
    }
    priority &= 15; /* The priority map stores four bits per pixel. */

    data = cel->bmp;
    /* RLE rows are stored top-to-bottom, while y names the bottom row. */
    screenY = y - cel->height + 1;
    RAM_BANK = cel->bitmapBank;
    for (row = 0; row < cel->height; row++, screenY++) {
        column = 0;
        /* Each nonzero byte is [4-bit color | 4-bit run length]; zero ends
        ** the row. A row need not describe its full width: an omitted tail
        ** leaves the existing picture untouched.
        */
        while ((chunk = *data++) != 0) {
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
    ** Find its top by walking upward within the baseline's computed priority
    ** band, stopping at the cel's height or screen top. This is a hollow
    ** rectangle around that band, not an outline of the whole cel image.
    ** Values 4..15 request no border.
    */
    if (border <= 3 && y >= 0 && y < PICTURE_HEIGHT) {
        boxTop = y;
        RAM_BANK = VIEW_CODE_BANK_1;
        while (boxTop > 0 && y - boxTop + 1 < cel->height &&
               b9PreComputedPriority[boxTop - 1] == b9PreComputedPriority[y])
            boxTop--;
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

    /* Restore both VERA ports, FX mode and the original RAM bank before
    ** releasing the guard, so resumed graphics IRQ work sees caller state.
    */
    PICTURE_CTRL = 0;
    PICTURE_ADDR_LOW = port0Low;
    PICTURE_ADDR_HIGH = port0High;
    PICTURE_ADDR_BANK = port0Bank;
    PICTURE_CTRL = 1;
    PICTURE_ADDR_LOW = port1Low;
    PICTURE_ADDR_HIGH = port1High;
    PICTURE_ADDR_BANK = port1Bank;
    PICTURE_CTRL = 4;
    PICTURE_FX_CTRL = savedFx;
    PICTURE_CTRL = savedControl;
    RAM_BANK = previousBank;
    endPictureUpdate(previousInterruptState);
}

#pragma code-name (pop)

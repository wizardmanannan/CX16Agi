#include "view.h"

/* add.to.pic paints permanent picture pixels. Hardware sprite transparency
** remapping and sprite-sized split buffers do not apply to this operation.
** Keep this code unbanked while reading the original cel's banked RLE data.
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
#define PRIORITY_ROW_BYTES (PICTURE_WIDTH / 2)

extern byte b9PreComputedPriority[CHAR_MAX];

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
    return odd ? (packed & 15) : (packed >> 4);
}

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

    previousInterruptState = beginPictureUpdate();
    previousBank = RAM_BANK;
    savedControl = PICTURE_CTRL;
    PICTURE_CTRL = 0;
    port0Low = PICTURE_ADDR_LOW;
    port0High = PICTURE_ADDR_HIGH;
    port0Bank = PICTURE_ADDR_BANK;
    PICTURE_CTRL = 1;
    port1Low = PICTURE_ADDR_LOW;
    port1High = PICTURE_ADDR_HIGH;
    port1Bank = PICTURE_ADDR_BANK;
    PICTURE_CTRL = 4;
    savedFx = PICTURE_FX_CTRL;
    PICTURE_FX_CTRL = 0;

    if (priority == 0) {
        baseline = y;
        if (baseline < 0)
            baseline = 0;
        else if (baseline >= PICTURE_HEIGHT)
            baseline = PICTURE_HEIGHT - 1;
        RAM_BANK = VIEW_CODE_BANK_1;
        priority = b9PreComputedPriority[baseline];
    }
    priority &= 15;

    data = cel->bmp;
    screenY = y - cel->height + 1;
    RAM_BANK = cel->bitmapBank;
    for (row = 0; row < cel->height; row++, screenY++) {
        column = 0;
        while ((chunk = *data++) != 0) {
            run = chunk & 15;
            color = chunk >> 4;
            while (run--) {
                screenX = cel->flipped ? x + cel->width - 1 - column : x + column;
                if (column < cel->width && color != cel->transparency &&
                    screenX >= 0 && screenX < PICTURE_WIDTH &&
                    screenY >= 0 && screenY < PICTURE_HEIGHT) {
                    odd = (byte)screenX & 1;
                    priorityAddress = (unsigned int)PRIORITY_START +
                        (unsigned int)screenY * PRIORITY_ROW_BYTES + (screenX >> 1);
                    packed = picturePriorityByte(priorityAddress);
                    originalPriority = picturePriorityNibble(packed, odd);
                    effectivePriority = originalPriority;

                    /* Control pixels retain their original value. Resolve
                    ** their display priority by looking down the column.
                    */
                    scanY = screenY;
                    scanAddress = priorityAddress;
                    while (effectivePriority <= 2 && ++scanY < PICTURE_HEIGHT) {
                        scanAddress += PRIORITY_ROW_BYTES;
                        effectivePriority = picturePriorityNibble(picturePriorityByte(scanAddress), odd);
                    }

                    if (effectivePriority <= 2 || effectivePriority <= priority) {
                        if (originalPriority > 2) {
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

    /* A control border occupies the base's priority band, bounded by the
    ** cel height. Values 4..15 request no border.
    */
    if (border <= 3 && y >= 0 && y < PICTURE_HEIGHT) {
        boxTop = y;
        RAM_BANK = VIEW_CODE_BANK_1;
        while (boxTop > 0 && y - boxTop + 1 < cel->height &&
               b9PreComputedPriority[boxTop - 1] == b9PreComputedPriority[y])
            boxTop--;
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
    ** Keep the invalidation inside this picture-update guard.
    */
    bEInvalidateSpriteImages();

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

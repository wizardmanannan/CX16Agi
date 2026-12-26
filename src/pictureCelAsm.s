; Inner loop for add.to.pic. The caller in pictureCel.c owns the picture
; IRQ guard, the priority table lookup, control border and cache invalidation.
; Keep the code and its private state in bank E. The guarded IRQ saves both
; VERA ports and never calls this painter. Reuse existing scratch ZP only.
.segment "BANKRAM0E"
.export _bEDrawPictureRows

; C-style pseudocode for the assembly below (names are illustrative).
; The caller has already clipped the horizontal source interval [first, limit),
; loaded the first RLE buffer and entered the picture IRQ guard.
; visualRow and priorityRow are the VRAM addresses for column zero.
; origin is the left edge, or the exclusive right edge if flipped.
;
; setIncrement(DATA0, 1);                // One byte per AGI pixel
; setIncrement(DATA1, 0);                // Read/modify/write packed priority
; for (int screenY = top; height != 0; --height, ++screenY) {
;     int columnLimit = (screenY >= 0 && screenY < PICTURE_HEIGHT) ? limit : 0;
;     int column = 0;
;     int nextX = 255;                    // No current visual address yet
;
;     while ((chunk = getNextRLEByte()) != 0) { // GET_NEXT_ABS refills as needed
;         int run = chunk & 15;
;         int color = chunk >> 4;
;         if (column >= columnLimit || run == 0)
;             continue;                 // Still consume to the row terminator
;         int start = max(column, first);
;         column = min(column + run, columnLimit); // Exclusive end of this run
;         if (start >= column || color == transparency)
;             continue;
;
;         int count = column - start;
;         // A run is one color, so paint left to right even if mirrored.
;         byte x = flipped ? origin - column : origin + start;
;         if (x != nextX)
;             setAddress(DATA0, visualRow + x);
;
;         while (count > 0) {           // nextPair
;             setAddress(DATA1, priorityRow + (x >> 1));
;             byte original = read(DATA1);
;             byte packed = original;
;             do {                      // One or two pixels in this byte
;                 int shift = (x & 1) ? 0 : 4;
;                 int p = (packed >> shift) & 15;
;                 bool visible = (p >= 3) ? p <= priority
;                                         : checkBelow(screenY, x, priority);
;                 if (visible) {
;                     if (p >= 3)       // Preserve control values 0..2
;                         packed = (packed & ~(15 << shift)) | (priority << shift);
;                     write(DATA0, (color << 4) | color);
;                 } else {
;                     read(DATA0);      // Skip pixel while advancing the address
;                 }
;                 ++x;
;                 --count;
;             } while (count > 0 && (x & 1)); // Finish the low nibble if needed
;             if (packed != original)
;                 write(DATA1, packed); // Do not rewrite unchanged priorities
;         }
;         nextX = x;                   // Reuse DATA0 for the next adjacent run
;     }
;     visualRow += BYTES_PER_ROW;
;     priorityRow += PRIORITY_WIDTH;
; }
;
; checkBelow(screenY, x, priority):
;     // For a control pixel, find the first non-control priority beneath it.
;     // The assembly saves DATA1, scans with increment 80 and restores
;     // its address and increment before returning to the packed-byte loop.
;     for (int y = screenY + 1; y < PICTURE_HEIGHT; ++y) {
;         int p = readPriorityNibble(x, y);
;         if (p >= 3)
;             return p <= priority;
;     }
;     return true;                     // Only control pixels down to the bottom
;
; The C caller draws the optional control border and invalidates the
; sprite image cache after this routine returns.
;
;void bEDrawPictureRows(BufferStatus* bufferStatus, int top, byte height,
;    unsigned int visualRow, unsigned int priorityRow, byte first, byte limit,
;    byte origin, byte flipped, byte transparency, byte priority);
.proc _bEDrawPictureRows
    stream = ZP_TMP_23              ; Same reader as fillAsm.s
    packed = ZP_TMP_2
    colour = ZP_TMP_2 + 1
    column = ZP_TMP_3
    columnLimit = ZP_TMP_3 + 1
    visualRow = ZP_TMP_4
    priorityRow = ZP_TMP_5
    priority = ZP_TMP_6
    priorityHigh = ZP_TMP_6 + 1
    runStart = ZP_TMP_7
    original = ZP_TMP_7 + 1
    nextX = ZP_TMP_8
    transparentHigh = ZP_TMP_8 + 1
    first = ZP_TMP_9
    origin = ZP_TMP_9 + 1

    ; cc65 fastcall. Pop the arguments in reverse declaration order.
    sta priority
    asl
    asl
    asl
    asl
    sta priorityHigh
    jsr popa
    asl
    asl
    asl
    asl
    sta transparentHigh
    jsr popa
    sta flipped
    jsr popa
    sta origin
    jsr popa
    sta limit
    jsr popa
    sta first
    jsr popax
    sta priorityRow
    stx priorityRow + 1
    jsr popax
    sta visualRow
    stx visualRow + 1
    jsr popa
    sta rowsLeft
    jsr popax
    sta screenY
    stx screenY + 1
    jsr popax
    sta bufferStatus
    stx bufferStatus + 1
    lda #<GOLDEN_RAM_WORK_AREA
    sta stream
    lda #>GOLDEN_RAM_WORK_AREA
    sta stream + 1

    ; DATA0 advances one AGI pixel per access. DATA1 stays on the same
    ; packed byte for a read and a possible write to either or both halves.
    stz VERA_ctrl
    lda #$10
    sta VERA_addr_bank
    lda #1
    sta VERA_ctrl
    stz VERA_addr_bank

nextRow:
    stz column
    stz columnLimit
    lda screenY + 1
    bne nextRun
    lda screenY
    cmp #PICTURE_HEIGHT
    bcs nextRun
    lda limit
    sta columnLimit
    lda #$ff
    sta nextX

nextRun:
    GET_NEXT_ABS stream, bufferStatus, #1
    tax                             ; GET_NEXT_ABS changes the zero flag
    bne :+
    jmp endRow
:
    ; Consume through the row terminator even for an entirely clipped row.
    ; Clamp the exclusive end before adding another run can wrap the column.
    lda column
    cmp columnLimit
    bcs nextRun
    tay
    txa
    and #$0f
    beq nextRun
    clc
    adc column
    bcs clampEnd
    cmp columnLimit
    bcc haveEnd
clampEnd:
    lda columnLimit
haveEnd:
    sta column
    cmp first
    bcc nextRun
    beq nextRun
    txa
    and #$f0
    cmp transparentHigh
    beq nextRun                     ; Transparent runs need no VERA access
    sta colour
    lsr
    lsr
    lsr
    lsr
    ora colour
    sta colour                      ; Original picture colour in both nibbles

    cpy first
    bcs :+
    ldy first
:
    ; Every run has a single colour, so even a mirrored run can be written
    ; left to right. X counts visible pixels and Y is the destination x.
    sty runStart
    lda column
    sec
    sbc runStart
    tax
    lda origin
    ldy flipped
    bne mirror
    clc
    adc runStart
    bra startRun
mirror:
    sec
    sbc column
startRun:
    ; Consecutive opaque runs can share DATA0 even when the colour
    ; changes on every pixel. A gap or a reversed run needs a new address.
    tay
    cpy nextX
    beq nextPair
    stz VERA_ctrl
    clc
    adc visualRow
    sta VERA_addr_low
    lda visualRow + 1
    adc #0
    sta VERA_addr_high
    lda #1
    sta VERA_ctrl

    ; Priority 3 and above is an ordinary display priority. For 0..2,
    ; check visibility below the control pixel but preserve its value.
    ; A rejected pixel still advances DATA0 by reading instead of writing.
.macro paintNibble mask, newPriority, controlLimit
    .local control, visible, hidden, done
    lda packed
    and #mask
    cmp #controlLimit
    bcc control
    cmp newPriority
    beq visible
    bcs hidden
    lda packed
    and #($ff ^ mask)
    ora newPriority
    sta packed
    bra visible
control:
    jsr checkBelow
    bcc hidden
visible:
    lda colour
    sta VERA_data0
    bra done
hidden:
    lda VERA_data0
done:
    iny
    dex
.endmacro

nextPair:
    tya
    lsr
    clc
    adc priorityRow
    sta VERA_addr_low
    lda priorityRow + 1
    adc #0
    sta VERA_addr_high
    lda VERA_data1
    sta original
    sta packed
    tya
    and #1
    bne oddPixel
    paintNibble $f0, priorityHigh, $30
    beq finishPair
oddPixel:
    paintNibble $0f, priority, $03
finishPair:
    lda packed
    cmp original
    beq :+
    sta VERA_data1
:
    cpx #0
    bne nextPair
    sty nextX
    jmp nextRun
.delmacro paintNibble

endRow:
    dec rowsLeft
    beq done
    inc screenY
    bne :+
    inc screenY + 1
:
    clc
    lda visualRow
    adc #BYTES_PER_ROW
    sta visualRow
    bcc :+
    inc visualRow + 1
:
    clc
    lda priorityRow
    adc #PRIORITY_WIDTH
    sta priorityRow
    bcc :+
    inc priorityRow + 1
:
    jmp nextRow
done:
    rts

; Return carry set if the first display priority below this control pixel
; is <= the cel's priority, or if the column ends in controls. Preserve X,
; Y and the DATA1 address for the pending packed write.
checkBelow:
    lda VERA_addr_low
    pha
    lda VERA_addr_high
    pha
    lda #$c0                        ; Auto-increment by 80 bytes (one row)
    sta VERA_addr_bank
    lda VERA_data1                  ; Advance past the current control pixel
    lda screenY
    sta scanY
scan:
    inc scanY
    lda scanY
    cmp #PICTURE_HEIGHT
    bcs restore
    tya
    and #1
    bne readOdd
    lda VERA_data1
    lsr
    lsr
    lsr
    lsr
    bra compare
readOdd:
    lda VERA_data1
    and #$0f
compare:
    cmp #3
    bcc scan
    sta scanPriority
    lda priority
    cmp scanPriority
restore:
    pla
    sta VERA_addr_high
    pla
    sta VERA_addr_low
    stz VERA_addr_bank
    rts

bufferStatus:    .word 0
screenY:         .word 0
rowsLeft:        .byte 0
limit:           .byte 0
flipped:         .byte 0
scanY:           .byte 0
scanPriority:    .byte 0
.endproc

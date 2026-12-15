.include "goldenRamWorkArea.s"

.import incsp2, popax, pushax
.export b6ReadFrame, b6WriteFrame
.importzp c_sp, ptr1, ptr2, ptr3
.import _b6RefillCompressedByte, _b6FlushBankedOutput, _b6V3DecodeOutputBuffer
.export _b6ReadCompressedByte, _b6WriteBankedByte

.importzp ptr4
.segment "BANKRAM06"

; Both decoder frames store context then callback. Only the built-in pair
; can use register arguments. Other consumers keep the original cc65 ABI.
frameContext:
    lda (c_sp),y
    sta ptr1
    iny
    lda (c_sp),y
    sta ptr1+1
    iny
    lda (c_sp),y
    sta ptr4
    iny
    lda (c_sp),y
    sta ptr4+1
    rts

pushContext:
    lda ptr1
    ldx ptr1+1
    jmp pushax

; A = byte offset in the decoder frame, Y = context offset.
b6ReadFrame:
    clc
    adc c_sp
    sta ptr3
    lda c_sp+1
    adc #0
    sta ptr3+1
    jsr frameContext
    cmp #>_b6ReadCompressedByte
    bne generic
    lda ptr4
    cmp #<_b6ReadCompressedByte
    beq readCursor
generic:
    jsr pushContext
    lda ptr3
    ldx ptr3+1
    jmp b6CallDecodeCallback

; A = output byte, Y = context offset.
b6WriteFrame:
    pha
    jsr frameContext
    cmp #>_b6WriteBankedByte
    bne :+
    lda ptr4
    cmp #<_b6WriteBankedByte
    beq writeCursor
:
    jsr pushContext
    pla
    jmp b6CallDecodeCallback

; cc65 field offsets in B6CompressedInput and B6BankedOutput.
INPUT_NEXT = 2
INPUT_END = 4
OUTPUT_REMAINING = 3
OUTPUT_NEXT = 5
OUTPUT_END = _b6V3DecodeOutputBuffer + LOCAL_WORK_AREA_SIZE

; Load a two-byte context pointer field, leaving Y on its high byte.
.macro loadCursor field, cursor
    ldy #field
    lda (ptr1),y
    sta cursor
    iny
    lda (ptr1),y
    sta cursor+1
.endmacro

; Y is on the high byte. Advance the cursor and leave Y on its low byte.
.macro advanceCursor cursor
    .local low
    inc cursor
    bne low
    inc cursor+1
    lda cursor+1
    sta (ptr1),y
low:
    dey
    lda cursor
    sta (ptr1),y
.endmacro

; Public cc65 entry takes the same cursor path as the frame reader.
.proc _b6ReadCompressedByte
    sta ptr3
    stx ptr3+1
    lda (c_sp)
    sta ptr1
    ldy #1
    lda (c_sp),y
    sta ptr1+1
    jsr readCursor
    jmp incsp2
.endproc

readCursor:
    loadCursor INPUT_NEXT, ptr2
    ldy #INPUT_END+1
    cmp (ptr1),y
    bne takeByte
    dey
    lda ptr2
    cmp (ptr1),y
    beq refill
takeByte:
    lda (ptr2)
    sta (ptr3)
    ldy #INPUT_NEXT+1
    advanceCursor ptr2
    ldx #0
    lda #1
    rts
refill:
    jsr pushContext
    lda ptr3
    ldx ptr3+1
    jsr _b6RefillCompressedByte
    cmp #0
    rts

.proc _b6WriteBankedByte
    pha
    jsr popax
    sta ptr1
    stx ptr1+1
.endproc
writeCursor:
    ldy #OUTPUT_REMAINING
    lda (ptr1),y
    bne countByte
    iny
    lda (ptr1),y
    beq full
    dec a
    sta (ptr1),y
    dey
    lda #0
countByte:
    dec a
    sta (ptr1),y
    loadCursor OUTPUT_NEXT, ptr2
    pla
    sta (ptr2)
    advanceCursor ptr2
    cmp #<OUTPUT_END
    bne checkRemaining
    lda ptr2+1
    cmp #>OUTPUT_END
    beq flush
checkRemaining:
    ldy #OUTPUT_REMAINING
    lda (ptr1),y
    iny
    ora (ptr1),y
    beq flush
    ldx #0
    lda #1
    rts
full:
    pla
    ldx #0
    txa
    rts
flush:
    lda ptr1
    ldx ptr1+1
    jsr _b6FlushBankedOutput
    cmp #0
    rts

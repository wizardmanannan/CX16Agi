.setcpu "65C02"
.include "load/codec/lzw/Frame.s"

.import b6CallDecodeCallback, pushax
.importzp c_sp, ptr2, ptr4, tmp1
.export lzwReadCode

.segment "BANKRAM06"

; Read one code into the frame and return A=1, or A=0 on input failure.
.proc lzwReadCode
    jsr readByte
    bcc fail
    sta ptr2

    ; A 9–12 bit code needs one or two fresh bytes after the saved bits.
    ldy #LZW_BIT_COUNT
    lda (c_sp),y
    clc
    adc #8
    ldy #LZW_WIDTH
    cmp (c_sp),y
    bcs oneByte
    lda ptr2
    pha
    jsr readByte
    bcs secondByte
    pla
fail:
    lda #0
    rts
secondByte:
    tax
    pla
    sta ptr2
    bra alignBytes
oneByte:
    ldx #0
alignBytes:
    ; Shift the fresh bytes above the saved bits in the A:ptr2+1:ptr2 window.
    stx ptr2+1
    ldy #LZW_BIT_COUNT
    lda (c_sp),y
    tay
    lda #0
    cpy #0
    beq aligned
shiftBytes:
    asl ptr2
    rol ptr2+1
    rol a
    dey
    bne shiftBytes
aligned:
    tax
    ldy #LZW_REMAINING_BITS
    lda (c_sp),y
    ora ptr2
    sta ptr2

    ldy #LZW_WIDTH
    lda (c_sp),y
    sec
    sbc #8
    tay
    lda ptr2+1
    and highMasks-1,y
    sta tmp1

    ; The low byte is all code bits. Split the upper word at width minus 8.
    txa
shiftCarry:
    lsr a
    ror ptr2+1
    dey
    bne shiftCarry
    ldy #LZW_REMAINING_BITS
    lda ptr2+1
    sta (c_sp),y
    ; Whole input bytes add zero modulo eight.
    ldy #LZW_WIDTH
    lda (c_sp),y
    ldy #LZW_BIT_COUNT
    eor #$ff
    sec
    adc (c_sp),y
    and #7
    sta (c_sp),y

    ldy #LZW_CODE
    lda ptr2
    sta (c_sp),y
    iny
    lda tmp1
    sta (c_sp),y
    lda #1
    rts

; Return the byte in A with carry set, or clear carry on failure.
readByte:
    ldy #LZW_INPUT_LEFT
    lda (c_sp),y
    iny
    ora (c_sp),y
    beq readFailed

    ; The callback takes the context on the C stack and the byte pointer in A/X.
    lda (c_sp)
    sta ptr4
    ldy #LZW_READ_FN+1
    lda (c_sp),y
    sta ptr4+1
    loadWord LZW_READ_CONTEXT
    jsr pushax
    frameAddress LZW_VALUE+2
    jsr b6CallDecodeCallback
    beq readFailed

    ; The callback pops its context and may clobber cc65 scratch registers.
    ldy #LZW_INPUT_LEFT
    lda (c_sp),y
    bne decrementLow
    iny
    lda (c_sp),y
    dec a
    sta (c_sp),y
    dey
    lda #0
decrementLow:
    dec a
    sta (c_sp),y
    ldy #LZW_VALUE
    lda (c_sp),y
    sec
    rts
readFailed:
    clc
    rts

highMasks:
    .byte $01, $03, $07, $0f
.endproc

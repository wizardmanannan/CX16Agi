.setcpu "65C02"
.macpack longbranch
.include "load/codec/lzw/Frame.s"

.import addysp, subysp, pushax, lzwReadCode, b6CallDecodeCallback
.import lzwAllocate, lzwFree, lzwBuildString, lzwAddEntry, lzwPopSuffix
.importzp c_sp, ptr1, ptr4, tmp1, tmp2
.export _b6ExpandAGIv3LZW

.segment "BANKRAM06"

.proc _b6ExpandAGIv3LZW
    php
    cld
    jsr pushax
    ldy #LZW_NO_MEMORY
    jsr subysp
    lda #0
    jsr setNoMemory

    ; Move the incoming arguments into the bit reader's layout.
    loadWord LZW_INPUT_ARGS+4
    storeWord LZW_READ_FN
    loadWord LZW_INPUT_ARGS+2
    storeWord LZW_READ_CONTEXT
    loadWord LZW_INPUT_ARGS
    storeWord LZW_INPUT_LEFT

    ldy #LZW_REMAINING_BITS
    lda #0
    sta (c_sp),y
    iny
    sta (c_sp),y
    ldy #LZW_READ_FN
    jsr nonzeroWord
    beq invalidArguments
    ldy #LZW_INPUT_LEFT
    jsr nonzeroWord
    beq invalidArguments
    ldy #LZW_WRITE_FN
    jsr nonzeroWord
    beq invalidArguments
    ldy #LZW_OUTPUT_LEFT
    jsr nonzeroWord
    beq invalidArguments
    jsr lzwAllocate
    bcs start
    lda #1
    jsr setNoMemory
    jmp fail
invalidArguments:
    lda #0
    jmp finish

start:
    jsr resetDictionary
    jsr lzwReadCode
    jeq fail
    loadWord LZW_CODE
    storeWord LZW_OLD
    jsr lzwReadCode
    jeq fail
    loadWord LZW_OLD
    cpx #0
    beq initialLiteral
    cpx #1
    jne fail
    cmp #0
    jne fail
    ; A leading clear may be followed by one further clear.
    loadWord LZW_CODE
    cpx #1
    bne firstAfterClear
    cmp #0
    beq readFirstAfterClear
    jmp fail
initialLiteral:
    loadWord LZW_CODE
    cpx #1
    bne writeInitial
    cmp #0
    beq readFirstAfterClear      ; Sierra's dummy literal and clear.
writeInitial:
    ldy #LZW_OLD
    lda (c_sp),y
    jsr emitLiteral
    bne process
    bra fail

clear:
    jsr resetDictionary
    jsr lzwReadCode
    beq fail
    loadWord LZW_CODE
    cpx #1
    bne firstAfterClear
    cmp #0
    beq clear
    bra fail
readFirstAfterClear:
    jsr lzwReadCode
    beq fail
    loadWord LZW_CODE
firstAfterClear:
    cpx #0
    bne fail
    storeWord LZW_OLD
    ldy #LZW_OLD
    lda (c_sp),y
    jsr emitLiteral
    beq fail
readNext:
    jsr lzwReadCode
    beq fail
process:
    loadWord LZW_CODE
    cpx #1
    bne string
    cmp #0
    beq clear
    cmp #1
    bne string
    ldy #LZW_OUTPUT_LEFT
    jsr nonzeroWord
    bne fail
    ldy #LZW_INPUT_LEFT
    jsr nonzeroWord
    bne fail
    lda #1
    bra cleanup
fail:
    lda #0
cleanup:
    pha
    jsr lzwFree
    pla
finish:
    ldx #0
    ldy #LZW_FRAME_SIZE
    jsr addysp
    plp
    rts

string:
    ldy #LZW_EXTRA
    sta tmp1
    lda #0
    sta (c_sp),y
    lda tmp1
    cpx #0
    beq literal
    txa
    ldy #LZW_NEXT+1
    cmp (c_sp),y
    bcc knownCode
    bne fail
    dey
    lda tmp1
    cmp (c_sp),y
    bcc buildString
    bne fail
    ; KwKwK represents the previous string followed by its first byte.
    ldy #LZW_EXTRA
    lda #1
    sta (c_sp),y
    loadWord LZW_OLD
    cpx #0
    beq literal
    bra buildString
knownCode:
    lda tmp1
buildString:
    jsr lzwBuildString
    bra writeString
literal:
    ldy #LZW_FIRST
    sta (c_sp),y
    lda #0
    ldy #LZW_LENGTH
    sta (c_sp),y
    iny
    sta (c_sp),y
writeString:
    jsr reserveOutput
    bcc fail
    ldy #LZW_FIRST
    lda (c_sp),y
    jsr emitByte
    beq fail
writeSuffixes:
    ldy #LZW_LENGTH
    jsr nonzeroWord
    beq writeExtra
    jsr lzwPopSuffix
    jsr emitByte
    bne writeSuffixes
    bra fail
writeExtra:
    ldy #LZW_EXTRA
    lda (c_sp),y
    beq updateDictionary
    ldy #LZW_FIRST
    lda (c_sp),y
    jsr emitByte
    jeq fail
updateDictionary:
    ldy #LZW_NEXT+1
    lda (c_sp),y
    cmp #>LZW_LIMIT
    beq rememberCode
    jsr lzwAddEntry
    ldy #LZW_NEXT
    lda (c_sp),y
    inc a
    sta (c_sp),y
    bne rememberCode
    iny
    lda (c_sp),y
    inc a
    sta (c_sp),y
    ; Width rises after assigning 511, 1023, and 2047.
    cmp #2
    beq widen
    cmp #4
    beq widen
    cmp #8
    bne rememberCode
widen:
    ldy #LZW_WIDTH
    lda (c_sp),y
    inc a
    sta (c_sp),y
rememberCode:
    loadWord LZW_CODE
    storeWord LZW_OLD
    jmp readNext
.endproc

nonzeroWord:
    lda (c_sp),y
    iny
    ora (c_sp),y
    rts

setNoMemory:
    pha
    loadWord LZW_NO_MEMORY
    sta ptr1
    stx ptr1+1
    ora ptr1+1
    beq :+
    pla
    sta (ptr1)
    rts
:
    pla
    rts

resetDictionary:
    lda #9
    ldy #LZW_WIDTH
    sta (c_sp),y
    lda #<LZW_FIRST_ENTRY
    ldx #>LZW_FIRST_ENTRY
    storeWord LZW_NEXT
    rts

emitLiteral:
    pha
    ldy #LZW_OUTPUT_LEFT
    lda (c_sp),y
    bne :+
    iny
    lda (c_sp),y
    beq literalOverflow
    dec a
    sta (c_sp),y
    dey
    lda #0
:
    dec a
    sta (c_sp),y
    pla
    bra emitByte
literalOverflow:
    pla
    lda #0
    rts

emitByte:
    pha
    loadWord LZW_WRITE_FN
    sta ptr4
    stx ptr4+1
    loadWord LZW_WRITE_CONTEXT
    jsr pushax
    pla
    jsr b6CallDecodeCallback
    rts

; Subtract the whole string before any write, including the root and any extra
; byte. Tracking the remaining capacity avoids unsigned written+length wrap.
reserveOutput:
    ldy #LZW_EXTRA
    lda (c_sp),y
    sec
    iny
    adc (c_sp),y
    sta tmp1
    iny
    lda (c_sp),y
    adc #0
    sta tmp2
    ldy #LZW_OUTPUT_LEFT
    lda (c_sp),y
    sec
    sbc tmp1
    tax
    iny
    lda (c_sp),y
    sbc tmp2
    bcc :+
    sta (c_sp),y
    dey
    txa
    sta (c_sp),y
:
    rts

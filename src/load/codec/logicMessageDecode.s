.setcpu "65C02"
.include "goldenRamWorkArea.s"

.segment "CODE"
.import _avisDurgan, popa
.export _b6DecryptLogicMessageSpan
.export _b6StagedLogicTerminatorEnd

.assert LOCAL_WORK_AREA_SIZE < 512, error, "LOGIC decoder supports at most two staged pages"

.macro decodePage base, endOffset
    .local decode, advance
decode:
    lda base,y
    eor _avisDurgan,x
    sta base,y
    inx
    cpx #11
    bne advance
    ldx #0
advance:
    iny
    cpy endOffset
    bne decode
.endmacro

; A/X = nonzero staged span length, stack = key index. Return promoted next index.
.proc _b6DecryptLogicMessageSpan
    sta tailEnd
    stz firstEnd
    cpx #0
    bne setup
    sta firstEnd
setup:
    phx
    jsr popa
    tax
    ldy #0
    decodePage GOLDEN_RAM_WORK_AREA, firstEnd
    pla
    beq done
    lda tailEnd
    beq done
    decodePage GOLDEN_RAM_WORK_AREA + 256, tailEnd
done:
    txa
    ldx #0
    ora #0                      ; Keep N and Z set from the phase.
    rts
firstEnd: .byte 0
tailEnd: .byte 0
.endproc

; A/X = nonzero staged span length. Return one past its last NUL, or zero.
.proc _b6StagedLogicTerminatorEnd
    tay
    cpx #0
    beq firstPage
    tya
    beq firstPageFull
secondPage:
    dey
    lda GOLDEN_RAM_WORK_AREA + 256,y
    beq found
    tya
    bne secondPage
firstPageFull:
    dex
firstPage:
    dey
    lda GOLDEN_RAM_WORK_AREA,y
    beq found
    tya
    bne firstPage
done:
    rts
found:
    iny
    tya
    bne done
    inx                         ; The NUL ended the first page at byte 256.
    rts
.endproc

.import popax
.importzp ptr1, ptr2, ptr3, ptr4, tmp1, tmp2
.export _b6ResolveStagedLogicOffsets

; A = staged count (nonzero). Stack = allocated table, first and last valid disk offsets.
; Uses foreground cc65 scratch and leaves RAM_BANK and IRQ state alone.
.proc _b6ResolveStagedLogicOffsets
    pha
    jsr popax
    sta ptr3
    stx ptr3+1
    jsr popax
    sta ptr4
    stx ptr4+1
    jsr popax
    ; Disk offsets start at the size word, two bytes before the table.
    sec
    sbc #2
    sta ptr2
    txa
    sbc #0
    sta ptr2+1
    lda #<GOLDEN_RAM_WORK_AREA
    sta ptr1
    lda #>GOLDEN_RAM_WORK_AREA
    sta ptr1+1
    pla
    tax
    ldy #0
next:
    lda (ptr1),y
    sta tmp1
    iny
    lda (ptr1),y
    sta tmp2
    ora tmp1
    beq advance

    lda tmp1
    cmp ptr4
    lda tmp2
    sbc ptr4+1
    bcc invalid
    lda ptr3
    cmp tmp1
    lda ptr3+1
    sbc tmp2
    bcc invalid

    dey
    lda tmp1
    clc
    adc ptr2
    sta (ptr1),y
    iny
    lda tmp2
    adc ptr2+1
    sta (ptr1),y
advance:
    iny
    bne :+
    inc ptr1+1
:
    dex
    bne next
    lda #1
    rts
invalid:
    ldx #0
    txa
    rts
.endproc

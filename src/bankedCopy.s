.setcpu "65C02"
.include "x16.inc"

.export _memCpyBanked, _memCpyBankedBetween
.import memcpy_upwards, pushax, subysp, addysp, incsp5, incsp6
.importzp c_sp, ptr1, ptr2, ptr3, tmp1, tmp2

.ifdef VERBOSE_CPY_CHECK
.import _bankedCopyVerbose, _enableHelpersDebugging, pusha
.endif

BANK_WINDOW_HI = $A0
CHUNK_SIZE = 50

.assert ptr2 = ptr1 + 2, lderror, "banked copy pointer layout"

.segment "CODE"

; Both fastcall signatures put source at offset 1. Y selects destination.
loadCopyPointers:
    phy
    ldy #1
    jsr loadSource
    ply
loadDestination:
    ldx #2
    bra fetchPointer
loadSource:
    ldx #0
fetchPointer:
    lda (c_sp),y
    sta ptr1,x
    iny
    lda (c_sp),y
    sta ptr1+1,x
    rts

; cc65 fastcall: length in A/X, then bank, source, destination on c_sp.
.proc _memCpyBanked
    sta ptr3
    stx ptr3+1
    lda RAM_BANK
    pha
    lda (c_sp)
    sta RAM_BANK
    ldy #3
    jsr loadCopyPointers
    jsr copyChunk
    ply
    sty RAM_BANK
    jmp incsp5
.endproc

; Stacked arguments: source bank, source, destination bank, destination.
.proc _memCpyBankedBetween
    ; Bounce frame: the buffer, remaining length, and original arguments.
    remaining = CHUNK_SIZE
    sourceBank = remaining+2
    source = sourceBank+1
    destinationBank = source+2
    destination = destinationBank+1

    sta ptr3
    stx ptr3+1
    ora ptr3+1
    bne :+
    jmp incsp6
:
    lda RAM_BANK
    pha
    ldy #4
    jsr loadCopyPointers

    ; A span wholly below the bank window can use the other span's bank.
    lda ptr1+1
    cmp #BANK_WINDOW_HI
    bcs @sourceHigh
    lda ptr2+1
    cmp #BANK_WINDOW_HI
    bcc @bounce
    ldy #3
    ldx #0
    bra @lowEnd
@sourceHigh:
    lda ptr2+1
    cmp #BANK_WINDOW_HI
    bcc @destinationLow
    ldy #3
    lda (c_sp),y
    cmp (c_sp)
    bne @bounce
.ifdef VERBOSE_CPY_CHECK
    lda _enableHelpersDebugging
    bne @bounce                 ; Preserve the two per-chunk diagnostic records.
.endif
    ; Both spans start above $9fff in the same bank. A forward copy is safe
    ; for a lower destination or when a higher destination clears the source.
    sec
    lda ptr2
    sbc ptr1
    tax
    lda ptr2+1
    sbc ptr1+1
    bcc @sourceLast
    cmp ptr3+1
    bcc @bounce
    bne :+
    cpx ptr3
    bcc @bounce
:
    ldx #2                      ; ptr2 is the higher address.
    bra @bankEnd
@sourceLast:
    ldx #0                      ; ptr1 is the higher address.
@bankEnd:
    lda #$c0                    ; Exclusive end of bank RAM.
    bra @checkEnd
@destinationLow:
    ldy #0
    ldx #2
@lowEnd:
    lda #BANK_WINDOW_HI         ; Exclusive end of unbanked RAM.
@checkEnd:
    sta tmp2
    clc
    lda ptr1,x
    adc ptr3
    sta tmp1
    lda ptr1+1,x
    adc ptr3+1
    bcs @bounce
    cmp tmp2
    bcc @direct
    bne @bounce
    lda tmp1
    bne @bounce
@direct:
    lda (c_sp),y
    sta RAM_BANK
    jsr copyChunk
    pla
    sta RAM_BANK
    jmp incsp6

    ; Keep 50-byte boundaries so overlapping copies retain their old order.
@bounce:
    lda ptr3
    ldx ptr3+1
    jsr pushax
    ldy #CHUNK_SIZE
    jsr subysp
@nextChunk:
    ldy #remaining+1
    lda (c_sp),y
    bne @fullChunk
    dey
    lda (c_sp),y
    cmp #CHUNK_SIZE
    bcc @copy
@fullChunk:
    lda #CHUNK_SIZE
@copy:
    pha
    sta ptr3
    stz ptr3+1
    ldy #sourceBank
    lda (c_sp),y
    sta RAM_BANK
    iny                         ; source immediately follows sourceBank.
    jsr loadSource
    lda c_sp
    sta ptr2
    lda c_sp+1
    sta ptr2+1
    jsr copyChunk

    pla
    pha
    sta ptr3
    stz ptr3+1
    ldy #destinationBank
    lda (c_sp),y
    sta RAM_BANK
    iny
    jsr loadDestination
    lda c_sp
    sta ptr1
    lda c_sp+1
    sta ptr1+1
    jsr copyChunk

    pla
    tax
    ldy #remaining
    lda (c_sp),y
    stx tmp1
    sec
    sbc tmp1
    sta (c_sp),y
    iny
    lda (c_sp),y
    sbc #0
    sta (c_sp),y
    dey
    ora (c_sp),y
    beq @done
    ldy #source
    jsr advancePointer
    ldy #destination
    jsr advancePointer
    bra @nextChunk
@done:
    pla
    sta RAM_BANK
    ldy #destination+2
    jmp addysp
.endproc

; Advance the pointer at stack offset Y by X.
.proc advancePointer
    txa
    clc
    adc (c_sp),y
    sta (c_sp),y
    bcc :+
    iny
    lda (c_sp),y
    ina
    sta (c_sp),y
:
    rts
.endproc

; cc65 memcpy's forward entry takes ptr1=source, ptr2=destination,
; ptr3=length, Y=0 and pops the destination into A/X on return.
.proc copyChunk
.ifdef VERBOSE_CPY_CHECK
    lda _enableHelpersDebugging
    beq @copy
    lda ptr3
    ora ptr3+1
    beq @copy
    lda ptr2
    ldx ptr2+1
    pha
    phx
    jsr pushax
    lda ptr1
    ldx ptr1+1
    jsr pushax
    lda RAM_BANK
    jsr pusha
    lda ptr3
    pha
    lda ptr3+1
    pha
    jsr @copy
    plx
    pla
    jsr _bankedCopyVerbose
    plx
    pla
    rts
@copy:
.endif
    lda ptr2
    ldx ptr2+1
    jsr pushax
    ldy #0
    jmp memcpy_upwards
.endproc

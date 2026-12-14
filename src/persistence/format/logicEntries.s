.segment "CODE"
.export _b6ApplySaveLogicEntries

; A/X = resident packed words, C stack = first of 16 LOGICEntry records in bank 5.
_b6PackSaveLogicEntries:
    ldy #0
    bra copyLogicEntries
_b6ApplySaveLogicEntries:
    ldy #$80
.proc copyLogicEntries
    phy
    sta ptr1
    stx ptr1+1
    jsr popax
    sta ptr2
    stx ptr2+1
    ply
    sty tmp1
    lda RAM_BANK
    pha
    lda #5
    sta RAM_BANK
    ldx #16
entry:
    ldy #1                      ; entryPoint is a little-endian word at offset 1.
    bit tmp1
    bmi apply
    lda (ptr2),y
    sta (ptr1)
    iny
    lda (ptr2),y
    dey
    sta (ptr1),y
    bra advance
apply:
    lda (ptr1)
    sta (ptr2),y
    lda (ptr1),y
    iny
    sta (ptr2),y
advance:
    clc
    lda ptr1
    adc #2
    sta ptr1
    bcc nextSource
    inc ptr1+1
nextSource:
    clc
    lda ptr2
    adc #9
    sta ptr2
    bcc nextEntry
    inc ptr2+1
nextEntry:
    dex
    bne entry
    pla
    sta RAM_BANK
    rts
.endproc

; Only nonzero resume offsets need a lookup. Read the two bytes in place
; while bank 5 is mapped. Carry set means valid. On carry clear A=0
; requests a disk lookup and A=1 rejects an out-of-range offset.
.import _logics
.proc checkLoadedLogic
    tya
    lsr
    ora (c_sp)
    sta ptr2
    stz ptr2+1
    .repeat 3
        asl
        rol ptr2+1
    .endrepeat
    clc
    adc ptr2
    bcc :+
    inc ptr2+1
:
    clc
    adc #<_logics
    sta ptr2
    lda ptr2+1
    adc #>_logics
    sta ptr2+1
    ldx RAM_BANK
    lda #5
    sta RAM_BANK
    clc
    lda (ptr2)
    beq miss
    ldy #5
    lda (ptr2),y
    sta ptr3
    iny
    lda (ptr2),y
    sta ptr3+1
    ldy #1
    lda (ptr3),y
    sta tmp1
    ldy tmp2
    dey
    lda (ptr3)
    cmp (ptr1),y
    iny
    lda tmp1
    sbc (ptr1),y
    lda #1
miss:
    stx RAM_BANK
    rts
.endproc

.segment "BANKRAM0A"
.export _b6ValidateSaveLogicBlock
.import _b6ValidateUncachedLogic, pusha, incsp1

; A/X = packed words, C stack = first LOGIC number (a multiple of 16).
.proc _b6ValidateSaveLogicBlock
    php
    sta ptr1
    stx ptr1+1
    ldy #0
entry:
    lda (ptr1),y
    iny
    ora (ptr1),y
    bne validate
advance:
    iny
    cpy #32
    bne entry
    lda #1
done:
    ldx #0
    plp
    jmp incsp1

validate:
    sty tmp2
    jsr checkLoadedLogic
    bcs advance
    tax
    beq uncached
    lda #0
    bra done
uncached:
    ; The wrapped validator can clobber ptr1 and Y and consumes its index.
    lda ptr1
    pha
    lda ptr1+1
    pha
    phy
    lda (ptr1),y
    tax
    dey
    lda (ptr1),y
    pha
    tya
    lsr
    ora (c_sp)
    jsr pusha
    ldy #<_b6ValidateUncachedLogic
    sty ptr4
    ldy #>_b6ValidateUncachedLogic
    sty ptr4+1
    ldy #<.bank(_b6ValidateUncachedLogic)
    sty tmp4
    pla
    jsr _trampoline
    ply
    plx
    stx ptr1+1
    plx
    stx ptr1
    cmp #0
    bne advance
    bra done
.endproc

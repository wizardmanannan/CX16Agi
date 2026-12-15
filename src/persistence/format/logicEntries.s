.segment "CODE"
.export _b6ApplySaveLogicEntries

; A/X = resident packed words, C stack = first LOGICEntry in bank 5.
; Y starts as the packed byte count. Select the direction once per block.
_b6PackSaveLogicEntries:
    ldy #0                      ; 128 entries, end on index wrap
    bra copyLogicEntries
_b6ApplySaveLogicEntries:
    ldy #32                     ; 16 validated entries
.proc copyLogicEntries
    phy
    sta ptr1
    stx ptr1+1
    jsr popax
    clc
    adc #1                      ; LOGICEntry.entryPoint
    sta ptr2
    bcc :+
    inx
:
    stx ptr2+1
    ldx RAM_BANK
    lda #5
    sta RAM_BANK
    ply
    ; Y walks the packed bytes. Advance the live base by the remaining
    ; seven bytes of each nine-byte record.
    .macro transferEntries source, dest, limit
        .local entry
entry:
        lda (source),y
        sta (dest),y
        iny
        lda (source),y
        sta (dest),y
        iny
        .if limit
            cpy #limit          ; carry clear while inside the block
        .endif
        beq done
        lda ptr2
        adc #7
        sta ptr2
        bcc entry
        inc ptr2+1
        .if !limit
            clc                 ; Only a page crossing leaves ADC carry set.
        .endif
        bra entry
    .endmacro
    bne apply                   ; packed page already starts with Y = 0
    clc                         ; BCC preserves carry clear between records.
    transferEntries ptr2, ptr1, 0
apply:
    ldy #0
    transferEntries ptr1, ptr2, 32
done:
    stx RAM_BANK
    rts
.endproc

; Check cached resume offsets in place. Only misses require a disk lookup.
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

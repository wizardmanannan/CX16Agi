.setcpu "65C02"
.importzp ptr1, ptr2, ptr3, tmp1, tmp2, tmp3
.import popax, __memoryAreas
.export _b10TryBankedAlloc

.segment "BANKRAM10"

; fastcall: bank output in A/X, signed size on the software stack.
; The five MemoryArea descriptors end at $BFFE. Scan allocation flags
; directly, then compute the address only for the selected slot.
.proc _b10TryBankedAlloc
    sta ptr1
    stx ptr1+1
    jsr popax
    sta tmp1
    stx tmp2
    txa
    bmi fail
    ora tmp1
    beq fail
    lda ptr1
    ora ptr1+1
    beq fail
    lda __memoryAreas
    sta ptr2
    lda __memoryAreas+1
    sta ptr2+1
    ora ptr2
    beq fail
    ldx #5
area:
    ldy #2
    lda (ptr2),y
    cmp tmp1
    iny
    lda (ptr2),y
    sbc tmp2
    bcc next
    ldy #5
    lda (ptr2),y
    sta ptr3
    iny
    lda (ptr2),y
    sta ptr3+1
    ldy #4
    lda (ptr2),y
    sta tmp3
    ldy #0
scan:
    lda (ptr3),y
    beq claim
    iny
    cpy tmp3
    bne scan
next:
    clc
    lda ptr2
    adc #7
    sta ptr2
    dex
    bne area
fail:
    lda #0
    tax
    rts
claim:
    lda #1
    sta (ptr3),y
    tya
    tax
    lda (ptr2)
    sta (ptr1)
    lda #0
    sta ptr3
    sta ptr3+1
    cpx #0
    beq done
    ; Every size divides 8000. Carry the offset into the next bank
    ; without a 32-bit product, quotient or remainder.
    ldy #2
    lda (ptr2),y
    sta tmp1
    iny
    lda (ptr2),y
    sta tmp2
advance:
    clc
    lda ptr3
    adc tmp1
    sta ptr3
    lda ptr3+1
    adc tmp2
    sta ptr3+1
    cmp #>8000
    bne step
    lda ptr3
    cmp #<8000
    bne step
    stz ptr3
    stz ptr3+1
    lda (ptr1)
    ina
    sta (ptr1)
step:
    dex
    bne advance
done:
    lda ptr3+1
    clc
    adc #$a0
    tax
    lda ptr3
    rts
.endproc

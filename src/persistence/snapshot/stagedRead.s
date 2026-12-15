.segment "BANKRAM0C"

; ptr3 = stream, ptr2 = destination, tmp3 = nonzero requested count.
; Return the copied byte count in A, or zero without advancing on an invalid span.
.proc readStagedBuffer
    ldy #17
    lda (ptr3),y
    sta ptr1
    iny
    lda (ptr3),y
    sta ptr1+1

    ; Check the requested count before clipping it to a bank boundary.
    ldy #15
    jsr remaining
    bcc fail
    bne firstBank
    cpx tmp3
    bcs firstBank
fail:
    lda #0
    rts

firstBank:
    ldy #4
    lda (ptr3),y
    beq secondBank
    sta tmp4
    ldy #11
    jsr clip
    bcc secondBank
base1:
    ldy #2
    bra source

secondBank:
    ldy #7
    lda (ptr3),y
    beq thirdBank
    sta tmp4
    ldy #13
    jsr clip
    bcc thirdBank
    ldy #11
    ldx #5
    bra offset

thirdBank:
    ldy #10
    lda (ptr3),y
    bne thirdMapped
    lda RAM_BANK
    sta tmp4
    bra base1
thirdMapped:
    sta tmp4
    ldy #13
    ldx #8
offset:
    ; An earlier bank can be disabled. Preserve modulo-16-bit addressing.
    sec
    lda ptr1
    sbc (ptr3),y
    sta ptr1
    iny
    lda ptr1+1
    sbc (ptr3),y
    sta ptr1+1
    txa
    tay
source:
    clc
    lda ptr1
    adc (ptr3),y
    sta ptr1
    iny
    lda ptr1+1
    adc (ptr3),y
    sta ptr1+1
    sty tmp2                    ; Copy from the selected bank into the C buffer.
    ldx #0
    ldy tmp4
    jsr copy_bank_chunk

advancePosition:
    ; Copy before advancing: a custom flat source can include the stream.
    ldy #17
    clc
    lda (ptr3),y
    adc tmp3
    sta (ptr3),y
    bcc done
    iny
    lda (ptr3),y
    ina
    sta (ptr3),y
done:
    lda tmp3
    rts

; Subtract the position from the limit at Y. A/X = high/low, carry = no borrow.
remaining:
    sec
    lda (ptr3),y
    sbc ptr1
    tax
    iny
    lda (ptr3),y
    sbc ptr1+1
    rts

; Clip only for a position strictly below this split, returning carry set.
clip:
    jsr remaining
    bcc splitResult
    bne splitResult
    cpx tmp3
    bcs splitResult
    txa
    beq splitResult
    sta tmp3
    sec
splitResult:
    rts
.endproc

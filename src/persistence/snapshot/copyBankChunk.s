.segment "CODE"

; Run outside the bank window. X is the page count, tmp3 the tail count,
; and Y selects the snapshot bank. Return Y at the end of the tail.
.proc copy_bank_chunk
    lda RAM_BANK
    pha
    lda tmp2
    bne @linear
    ; A write from the RAM window reads bank zero before storing in the snapshot.
    clc
    lda ptr1
    adc tmp3
    txa
    adc ptr1+1
    cmp #$a0
    bcs @banked_write

@linear:
    sty RAM_BANK
    ldy #0
    cpx #0
    beq @tail
@page:
    .repeat 8
        lda (ptr1),y
        sta (ptr2),y
        iny
    .endrepeat
    bne @page
    inc ptr1+1
    inc ptr2+1
    dex
    bne @page
@tail:
    ldx tmp3
    beq @restore
@byte:
    lda (ptr1),y
    sta (ptr2),y
    iny
    dex
    bne @byte
@restore:
    pla
    sta RAM_BANK
    rts

@banked_write:
    jsr copy_between_banks
    bra @restore
.endproc

; Copy pairs from bank zero to the snapshot. Handle an odd byte first.
.proc copy_between_banks
    stx tmp4
    tya
    tax
    ldy #0
    ; The span offset in ptr3 is dead. Address the first byte of each
    ; pair from the second index so Y advances only once per byte.
    lda tmp1
    pha
    sec
    lda ptr2
    sbc #1
    sta ptr3
    lda ptr2+1
    sbc #0
    sta ptr3+1
    .macro transfer_pair
    stz RAM_BANK
    lda (ptr1),y
    sta tmp1
    iny
    lda (ptr1),y
    stx RAM_BANK
    sta (ptr2),y
    lda tmp1
    sta (ptr3),y
    iny
    .endmacro
    lda tmp4
    beq @banked_tail
@banked_page:
    transfer_pair
    bne @banked_page
    inc ptr1+1
    inc ptr2+1
    inc ptr3+1
    dec tmp4
    bne @banked_page
@banked_tail:
    lda tmp3
    lsr
    bcc @even
    stz RAM_BANK
    lda (ptr1),y
    stx RAM_BANK
    sta (ptr2),y
    iny
@even:
    cpy tmp3
    beq @done
@pair:
    transfer_pair
    cpy tmp3
    bne @pair
@done:
    pla
    sta tmp1
    rts
    .delmacro transfer_pair
.endproc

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
    ; Keep the destination bank in X so the byte can stay in A.
    stx tmp4
    tya
    tax
    ldy #0
    lda tmp4
    beq @banked_tail
@banked_page:
    .repeat 2
        stz RAM_BANK
        lda (ptr1),y
        stx RAM_BANK
        sta (ptr2),y
        iny
    .endrepeat
    bne @banked_page
    inc ptr1+1
    inc ptr2+1
    dec tmp4
    bne @banked_page
@banked_tail:
    cpy tmp3
    beq @restore
@banked_byte:
    stz RAM_BANK
    lda (ptr1),y
    stx RAM_BANK
    sta (ptr2),y
    iny
    cpy tmp3
    bne @banked_byte
    bra @restore
.endproc

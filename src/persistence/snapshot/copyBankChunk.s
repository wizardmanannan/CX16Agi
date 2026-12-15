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
    jsr copy_snapshot_linear
@restore:
    pla
    sta RAM_BANK
    rts

@banked_write:
    jsr copy_between_banks
    bra @restore
.endproc

; Dispatch once per span. Ordinary reads and writes use the linear copier.
.proc copy_snapshot_chunk
    bit tmp2
    bmi copy_bank_chunk_digest
    bvc copy_bank_chunk
    ; During apply the destination bank is still at stack offset 1.
    ; Restore the copy mode before advancing to a second snapshot span.
    lda RAM_BANK
    pha
    sty tmp2
    ldy #1
    lda (c_sp),y
    tay
    jsr copy_between_banks
    lda #SNAPSHOT_TABLE_READ
    sta tmp2
    pla
    sta RAM_BANK
    rts
.endproc

; X indexes the resident CRC tables. Banked copies need X for the
; destination bank and must scrub VIEW pointers before hashing instead.
.import crcLow, crcHigh
.macro copyFoldByte
    lda (ptr1),y
    sta (ptr2),y
    eor tmp2
    tax
    lda crcHigh,x
    eor tmp1
    sta tmp2
    lda crcLow,x
    sta tmp1
    iny
.endmacro
.proc copy_bank_chunk_digest
    lda RAM_BANK
    pha
    lda sreg
    pha
    lda tmp1
    pha
    lda (c_sp)
    bne @banked
    ; Resident input can be hashed directly from A at the store.
    sty RAM_BANK
    jsr @load
    txa
    sta sreg
    beq @partial
    ; Y wraps to zero on full pages. Enter the same loop partway
    ; through for the tail so the final group ends at tmp4.
    stz tmp4
@pair:
    copyFoldByte
@last:
    copyFoldByte
    cpy tmp4
    bne @pair
    tya
    bne @store
    inc ptr1+1
    inc ptr2+1
    dec sreg
    bne @pair
@partial:
    lda tmp3
    sta tmp4
    beq @store
    and #1
    beq @pair
    bra @last
@banked:
    lda ptr2+1
    pha
    phx
    phy
    ldy #1                      ; source bank
    lda (c_sp),y
    sta tmp2
    ply
    jsr copy_between_banks

    plx                         ; Full pages copied.
    pla
    sta ptr2+1                 ; CRC begins at the original snapshot address.
    lda ptr1
    pha
    lda ptr1+1
    pha
    lda tmp3
    sta tmp4                    ; Preserve the tail even with the scalar CRC's tmp3 scratch.
    lda ptr2
    sta ptr1
    lda ptr2+1
    sta ptr1+1
    lda (c_sp)
    cmp #VIEW_WRITE
    bne @hash
    ; Only complete tables in span one use this mode. Zero both saved
    ; pointers per row before hashing. ptr1 retains the start of the span.
    phx
    ldx #viewCount
@row:
    clearViewPointers ptr2
    clc
    lda ptr2
    adc #viewRow
    sta ptr2
    bcc :+
    inc ptr2+1
:
    dex
    bne @row
    plx
@hash:
    jsr @load
    cpx #0
    beq @tail
    jsr crcPages
@tail:
    ldx tmp4
    beq @restore
    jsr crcSpan
@restore:
    pla
    sta ptr1+1
    pla
    sta ptr1
@store:
    ldy #19
    lda tmp1
    sta (ptr4),y
    iny
    lda tmp2
    sta (ptr4),y

    pla
    sta tmp1
    pla
    sta sreg
    lda #SNAPSHOT_COPY_DIGEST
    sta tmp2
    pla
    sta RAM_BANK
    ldy tmp4
    rts
@load:
    ldy #19
    lda (ptr4),y
    sta tmp1
    iny
    lda (ptr4),y
    sta tmp2
    ldy #0
    rts
.endproc

; The caller holds the selected RAM bank until the transfer is finished.
.proc copy_snapshot_linear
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
    beq @done
    cpx #4
    bcc @byte
    txa
    lsr
    lsr
    tax
@tail_group:
    .repeat 4
        lda (ptr1),y
        sta (ptr2),y
        iny
    .endrepeat
    dex
    bne @tail_group
    lda tmp3
    and #3
    tax
    beq @done
@byte:
    lda (ptr1),y
    sta (ptr2),y
    iny
    dex
    bne @byte
@done:
    rts
.endproc

; tmp2 selects the source bank, Y the destination. Leave the latter
; mapped so a writer can digest the exact bytes it just stored.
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
    lda tmp2
    sta RAM_BANK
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
    lda tmp2
    sta RAM_BANK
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

.segment "BANKRAM0C"

; cc65 fastcall passes length in A/X. The stack holds offset then destination
; for reads, and source then offset for writes. Y selects the linear pointer.
_b6SaveSnapshotRead:
    ldy #2
    bra snapshot_copy
_b6SaveSnapshotWrite:
    stz _b6CrcVerifiedStream
    stz _b6CrcVerifiedStream+1
    ldy #0

.proc snapshot_copy
    sta sreg
    stx sreg+1
    txa
    ora sreg
    bne @arguments
    jmp incsp4

@arguments:
    sty tmp2
    tya
    tax
    lda (c_sp),y
    sta ptr1,x
    iny
    lda (c_sp),y
    sta ptr1+1,x
    txa
    eor #2
    tay
    lda (c_sp),y
    sta ptr3
    iny
    lda (c_sp),y
    sta ptr3+1

copy_prepared:                    ; ptr3 = offset, sreg = length, tmp2 = pointer slot and copy flags.
    ldx #0
@find_bank:
    sec
    lda ptr3
    sbc size_low,x
    tay
    lda ptr3+1
    sbc size_high,x
    bcc @chunk
    sty ptr3
    sta ptr3+1
    inx
    cpx #2
    bne @find_bank

@chunk:
    stx tmp1
    txa
    tay
    lda tmp2
    and #2
    eor #2
    tax
    clc
    lda ptr3
    adc address_low,y
    sta ptr1,x
    lda ptr3+1
    adc address_high,y
    sta ptr1+1,x

    cpy #2
    beq @last_chunk
    ; Copy at most the bytes left in this bank, retaining the rest in sreg.
    sec
    lda size_low,y
    sbc ptr3
    sta tmp3
    lda size_high,y
    sbc ptr3+1
    sta ptr3+1
    sec
    lda sreg
    sbc tmp3
    tax
    lda sreg+1
    sbc ptr3+1
    bcc @last_chunk
    stx sreg
    sta sreg+1
    ldx ptr3+1
    bra @copy

@last_chunk:
    lda sreg
    sta tmp3
    ldx sreg+1
    stz sreg
    stz sreg+1
@copy:
    lda banks,y
    tay
    jsr copy_snapshot_chunk
    lda sreg
    ora sreg+1
    bne @advance
    jmp incsp4

@advance:
    ; The copy already advanced both pointers by the full pages in the chunk.
    lda tmp2
    and #2
    tax
    tya
    clc
    adc ptr1,x
    sta ptr1,x
    bcc :+
    inc ptr1+1,x
:
    stz ptr3
    stz ptr3+1
    ldx tmp1
    inx
    bra @chunk
.endproc

.segment "RODATA"

size_low:     .lobytes FIRST_SIZE, SECOND_SIZE, THIRD_SIZE
size_high:    .hibytes FIRST_SIZE, SECOND_SIZE, THIRD_SIZE
address_low:  .lobytes _saveSnapshot, _saveSnapshot2, _saveSnapshot3
address_high: .hibytes _saveSnapshot, _saveSnapshot2, _saveSnapshot3
banks:        .byte FIRST_BANK, SECOND_BANK, THIRD_BANK

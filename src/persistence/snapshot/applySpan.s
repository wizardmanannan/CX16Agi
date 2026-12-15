.segment "BANKRAM0C"

; A = copyRead. Stacked arguments, nearest first: banked, bank, length,
; destination, stream. Keep the staged path for other layouts and for
; truncated requests, which can apply complete chunks before failing.
.proc _b6TransferSaveData
    cmp #0
    beq @staged
    ldy #6
    lda (c_sp),y
    sta ptr1
    iny
    lda (c_sp),y
    sta ptr1+1
    ldy #24
    lda (ptr1),y                ; Applying.
    beq @copy_staged
    dey
    lda (ptr1),y                ; Writing.
    ora (c_sp)                  ; Banked destination.
    bne @copy_staged
    ldy #14
@layout:
    lda (ptr1),y
    cmp snapshotLayout,y
    bne @copy_staged
    dey
    bpl @layout

    ldy #2
    lda (c_sp),y
    sta sreg
    iny
    lda (c_sp),y
    sta sreg+1
    ora sreg
    beq @copy_staged
    iny
    lda (c_sp),y
    sta ptr2
    iny
    lda (c_sp),y
    cmp #$02                    ; Leave zero page and the hardware stack alone.
    bcc @copy_staged
    sta ptr2+1
    clc
    lda ptr2
    adc sreg
    sta ptr3
    lda ptr2+1
    adc sreg+1
    bcs @copy_staged
    sta ptr3+1
    cmp #$9f                    ; Exclusive end of resident RAM.
    bcc @disjoint
    bne @copy_staged
    lda ptr3
    beq @disjoint
@copy_staged:
    lda #1
@staged:
    jmp _b6TransferStagedSaveData

@disjoint:
    ; Compare destination end to stream start, then destination start to
    ; stream end. The copy must leave the stream record untouched.
    lda ptr1
    cmp ptr3
    lda ptr1+1
    sbc ptr3+1
    bcs @bounds
    sec
    lda ptr2
    sbc ptr1
    tax
    lda ptr2+1
    sbc ptr1+1
    bcc @copy_staged
    bne @bounds
    cpx #31
    bcc @copy_staged
@bounds:
    ldy #15
    lda (ptr1),y
    cmp #<(SNAPSHOT_CAPACITY + 1)
    iny
    lda (ptr1),y
    sbc #>(SNAPSHOT_CAPACITY + 1)
    bcs @copy_staged
    iny
    lda (ptr1),y
    sta ptr3
    adc sreg
    sta tmp1
    iny
    lda (ptr1),y
    sta ptr3+1
    adc sreg+1
    bcs @copy_staged
    sta tmp2
    ldy #15
    lda (ptr1),y
    cmp tmp1
    iny
    lda (ptr1),y
    sbc tmp2
    bcc @copy_staged

    ; Commit the new position, then run the reader with its scratch prepared.
    iny
    lda tmp1
    sta (ptr1),y
    iny
    lda tmp2
    sta (ptr1),y
    ldy #2
    sty tmp2
    jsr snapshot_copy::copy_prepared ; Consumes four of our eight stack bytes.
    lda #1
    ldx #0
    jmp incsp4
.endproc

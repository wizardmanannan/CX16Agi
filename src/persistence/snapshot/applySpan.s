.segment "BANKRAM0C"

; A = copyRead. Stacked arguments, nearest first: banked, bank, length,
; address, stream. Return the stream in ptr1 and its writing flag in A.
.proc transferMode
    tax                         ; Keep copyRead until the transfer mode is known.
    ldy #6
    lda (c_sp),y
    sta ptr1
    iny
    lda (c_sp),y
    sta ptr1+1
    ldy #23
    lda (ptr1),y
    rts
.endproc

; Private banked mode for a complete pointer-bearing table in span one.
VIEW_WRITE = 2

; Only the fixed game tables are guaranteed disjoint from the snapshot.
; Only apply may write to live tables. Inspection retains its verified skip.
.proc _b6TransferBankedSaveData
    jsr transferMode
    bne checkLayout
    txa
    beq inspect
    ldy #24
    lda (ptr1),y
    bne checkLayout
    txa
inspect:
    jmp stageTable

resident:
    jsr transferMode
    bne checkBank
    txa
    beq staged
    ldy #24
    lda (ptr1),y
    bne checkBank
    ; The inspector already checked this exact snapshot's disk CRC.
    ; Read into its local validation records without a second stack copy.
    lda ptr1
    cmp _b6CrcVerifiedStream
    bne copyStaged
    lda ptr1+1
    cmp _b6CrcVerifiedStream+1
    bne copyStaged
checkBank:
    lda (c_sp)                  ; Arbitrary banked spans may alias the snapshot.
    bne copyStaged
checkLayout:
    ldy #14
layout:
    lda (ptr1),y
    cmp snapshotLayout,y
    bne copyStaged
    dey
    bpl layout

    ldy #2
    lda (c_sp),y
    sta sreg
    iny
    lda (c_sp),y
    sta sreg+1
    ora sreg
    beq copyStaged
    iny
    lda (c_sp),y
    sta ptr2
    iny
    lda (c_sp),y
    sta ptr2+1
    lda (c_sp)
    bne bounds                 ; Game tables are not resident pointers.
    lda ptr2+1
    cmp #$02                    ; Leave zero page and the hardware stack alone.
    bcc copyStaged
    clc
    lda ptr2
    adc sreg
    sta ptr3
    lda ptr2+1
    adc sreg+1
    bcs copyStaged
    sta ptr3+1
    cmp #$9f                    ; Exclusive end of resident RAM.
    bcc disjoint
    bne copyStaged
    lda ptr3
    beq disjoint
copyStaged:
    lda (c_sp)
    cmp #VIEW_WRITE
    bne :+
    ldx #viewRow
    lda #0
    jmp stageRows
:
    lda #1
staged:
    jmp _b6TransferStagedSaveData

disjoint:
    ; Compare destination end to stream start, then destination start to
    ; stream end. The copy must leave the stream record untouched.
    lda ptr1
    cmp ptr3
    lda ptr1+1
    sbc ptr3+1
    bcs bounds
    sec
    lda ptr2
    sbc ptr1
    tax
    lda ptr2+1
    sbc ptr1+1
    bcc copyStaged
    bne bounds
    cpx #31
    bcc copyStaged
bounds:
    ldy #15
    lda (ptr1),y
    cmp #<(SNAPSHOT_CAPACITY + 1)
    iny
    lda (ptr1),y
    sbc #>(SNAPSHOT_CAPACITY + 1)
    bcs copyStaged
    iny
    lda (ptr1),y
    sta ptr3
    adc sreg
    sta tmp1
    iny
    lda (ptr1),y
    sta ptr3+1
    adc sreg+1
    bcs copyStaged
    sta tmp2
    ldy #15
    lda (ptr1),y
    cmp tmp1
    iny
    lda (ptr1),y
    sbc tmp2
    bcc copyStaged

    lda (c_sp)
    cmp #VIEW_WRITE
    bne :+
    lda tmp1
    cmp #<(FIRST_SIZE+1)
    lda tmp2
    sbc #>(FIRST_SIZE+1)
    bcs copyStaged
:
    ; Commit the new position, then run the reader with its scratch prepared.
    iny
    lda tmp1
    sta (ptr1),y
    iny
    lda tmp2
    sta (ptr1),y
    ldy #23
    lda (ptr1),y
    bne write
    lda (c_sp)
    beq :+
    lda #SNAPSHOT_TABLE_READ
    bra copy
:
    lda #2
copy:
    sta tmp2
    jsr snapshot_copy::copy_prepared ; Consumes four of our eight stack bytes.
    lda #1
    ldx #0
    jmp incsp4

write:
    stz _b6CrcVerifiedStream
    stz _b6CrcVerifiedStream+1
    ; Keep the stream live across the copier. Hash the stored bytes so an IRQ
    ; can update the live variables without making the saved CRC inconsistent.
    lda ptr1
    sta ptr4
    lda ptr1+1
    sta ptr4+1
    lda ptr2
    sta ptr1
    lda ptr2+1
    sta ptr1+1
    lda #SNAPSHOT_COPY_DIGEST
    bra copy
.endproc

_b6TransferSaveData = _b6TransferBankedSaveData::resident

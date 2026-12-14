.segment "BANKRAM0C"

; Fastcall A/X = payload size. The caller owns the stacked FILE pointer.
.proc _b6WriteSavePayload
    remaining = 0
    count = 2
    file = 4

    pha
    jsr decsp2
    pla
    jsr pushax
    ldx #0

nextSpan:
    ldy #remaining+1
    lda (c_sp),y
    ora (c_sp)
    bne spanReady

done:
    ldy #file+1
    jsr ldaxysp
    jsr _ferror
    cmp #0
    bne failed
    ina                         ; ferror returns zero in X.
    jmp incsp6
failed:
    ldx #0
    txa
    jmp incsp6

spanReady:
    cpx #3
    beq failed                  ; Refuse to read beyond snapshot storage.
    lda (c_sp)
    cmp size_low,x
    lda (c_sp),y
    sbc size_high,x
    bcc lastSpan
    lda size_low,x
    ldy size_high,x
    bra haveCount
lastSpan:
    lda (c_sp),y
    tay
    lda (c_sp)
haveCount:
    phy
    ldy #count
    sta (c_sp),y
    iny
    pla
    sta (c_sp),y

    phx                         ; Save the span index across fwrite.
    txa
    tay
    lda banks,y
    pha
    ldx address_high,y
    lda address_low,y
    jsr pushax
    lda #1
    jsr pusha0
    ldy #count+7
    jsr pushwysp
    ldy #file+7
    jsr ldaxysp
    ply
    jsr fwriteSnapshotSpan

    ldy #count
    cmp (c_sp),y
    bne shortWrite
    sta tmp1
    iny
    txa
    cmp (c_sp),y
    bne shortWrite

    lda (c_sp)
    sbc tmp1
    sta (c_sp)
    ldy #remaining+1
    txa
    eor #$ff                    ; Subtract the high byte with the low-byte borrow.
    adc (c_sp),y
    sta (c_sp),y
    plx
    inx
    jmp nextSpan
shortWrite:
    plx
    bra failed
.endproc

.segment "CODE"

; Called from bank 0C with Y selecting the snapshot and A/X holding FILE*.
.proc fwriteSnapshotSpan
    sty RAM_BANK
    jsr _fwrite
    ldy #$0c
    sty RAM_BANK
    rts
.endproc

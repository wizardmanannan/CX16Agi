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
    jsr writeSnapshotBytes

    ldy #$0c
    sty RAM_BANK
    rts
.endproc

; Same ABI as fwrite(source, 1, count, file). The successful header
; write established a writable, unbuffered cc65 file. Keep its arguments
; intact for devices without MCIOUT. Never replay a partial write.
.proc writeSnapshotBytes
    MCIOUT = $feb1
    sta ptr4
    stx ptr4+1
    lda MCIOUT
    cmp #$4c                    ; KERNAL jump table
    bne stdio
    lda (ptr4)
    clc
    adc #3                      ; filedes.inc LFN_OFFS
    tax
    jsr CHKOUT
    bcs error
    ldy #5
    jsr ldaxysp
    sta ptr2
    stx ptr2+1
    ldy #1
    jsr ldaxysp
    sta ptr1
    stx ptr1+1
next:
    lda ptr1
    ldx ptr1+1
    beq :+
    lda #255                    ; A=0 permits a device-defined block size.
:
    ldx ptr2
    ldy ptr2+1
    clc
    jsr MCIOUT
    bcs unsupported
    tya
    bne error
    txa
    beq error
    adc ptr2                    ; carry clear on supported writes
    sta ptr2
    bcc :+
    inc ptr2+1
:
    txa
    eor #$ff
    sec
    adc ptr1
    sta ptr1
    lda ptr1+1
    sbc #0
    bcc error
    sta ptr1+1
    jsr READST                  ; A failed last byte can still count.
    bne error
    lda ptr1
    ora ptr1+1
    bne next
    jsr CLRCHN
    ldy #1
    jsr ldaxysp
    jmp incsp6
unsupported:
    jsr READST
    bne error
    lda ptr1
    cmp (c_sp)
    bne error
    ldy #1
    lda ptr1+1
    cmp (c_sp),y
    bne error
    jsr CLRCHN
stdio:
    lda ptr4
    ldx ptr4+1
    jmp _fwrite
error:
    jsr CLRCHN
    ldy #_FILE::f_flags
    lda (ptr4),y
    ora #_FERROR
    sta (ptr4),y
    lda #0
    tax
    jmp incsp6
.endproc

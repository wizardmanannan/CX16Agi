; One tag and seven command bytes per operation. The caller's row is
; unbanked (a local on the cc65 stack). Only the journal is banked.
.import _b10TryBankedAlloc
.importzp ptr1, ptr2
.import popa, popax, pushax
.export _b6PictureHistoryIsCurrent, _b6InitPictureHistory, _b6InvalidatePictureHistory
.export _b6GetPictureOperation, _b6SetPictureOperation, _b6RecordPictureOperation
.export _b6PictureOperationStorage, _b6PictureOperationStorageBank
.export _b6PictureOperationCount, _b6PictureOperationOverflow
.export _b6PictureBaseValid, _b6PictureReplay

.pushseg
.bss
_b6PictureOperationStorage:     .res 2
_b6PictureOperationStorageBank: .res 1
_b6PictureOperationCount:       .res 1
_b6PictureOperationOverflow:    .res 1
_b6PictureBaseValid:            .res 1
_b6PictureReplay:               .res 1

.code
; Invalidate once at allocator reset, before the slot can be reused.
_b6InvalidatePictureHistory:
    stz _b6PictureOperationStorage
    stz _b6PictureOperationStorage+1
    stz _b6PictureOperationStorageBank
    stz _b6PictureOperationCount
    stz _b6PictureBaseValid
historyFull:
    lda #1
    sta _b6PictureOperationOverflow
historyFalse:
    lda #0
    tax
    rts

_b6PictureHistoryIsCurrent:
    lda _b6PictureOperationStorageBank
    bne historyTrue
    lda _b6PictureOperationCount
    bne _b6InvalidatePictureHistory
historyTrue:
    lda #1
    ldx #0
    rts

_b6InitPictureHistory:
    lda _b6PictureOperationStorageBank
    bne historyTrue
    lda #<(255*8)
    ldx #>(255*8)
    jsr pushax
    lda RAM_BANK
    pha
    lda #$10
    sta RAM_BANK
    lda #<_b6PictureOperationStorageBank
    ldx #>_b6PictureOperationStorageBank
    jsr _b10TryBankedAlloc
    sta _b6PictureOperationStorage
    stx _b6PictureOperationStorage+1
    pla
    sta RAM_BANK
    lda _b6PictureOperationStorageBank
    beq _b6InvalidatePictureHistory
    stz _b6PictureOperationOverflow
    stz _b6PictureOperationCount
    stz _b6PictureBaseValid
    rts

; A = record index. Compute base + 8*index without a multiply.
; X holds the caller bank until the last byte is transferred.
.proc mapHistoryRow
    stz ptr2+1
    .repeat 3
        asl
        rol ptr2+1
    .endrepeat
    clc
    adc _b6PictureOperationStorage
    sta ptr2
    lda ptr2+1
    adc _b6PictureOperationStorage+1
    sta ptr2+1
    ldx RAM_BANK
    lda _b6PictureOperationStorageBank
    sta RAM_BANK
    ldy #7
    rts
.endproc

_b6RecordPictureOperation:
    sta ptr1
    stx ptr1+1
    jsr popa
    pha
    lda _b6PictureOperationStorageBank
    beq @reject
    lda _b6PictureOperationCount
    cmp #255
    beq @reject
    jsr mapHistoryRow
    ; Bias by one so the argument and record use the same index.
    lda ptr1
    bne :+
    dec ptr1+1
:
    dec ptr1
@args:
    lda (ptr1),y
    sta (ptr2),y
    dey
    bne @args
    pla
    sta (ptr2)
    inc _b6PictureOperationCount
    bra historyDone
@reject:
    pla
    jmp historyFull

; Read at most eight operations in one bank visit. A short final batch
; ends exactly at the published count, even when all 255 rows are used.
.export _b6ReadPictureBatch
.proc _b6ReadPictureBatch
    sta ptr1
    stx ptr1+1
    jsr popa
    tax
    lda _b6PictureOperationStorageBank
    beq empty
    txa
    cmp _b6PictureOperationCount
    bcs empty
    eor #$ff
    sec
    adc _b6PictureOperationCount
    cmp #8
    bcc :+
    lda #8
:
    pha
    asl
    asl
    asl
    dec a
    pha
    txa
    jsr mapHistoryRow
    ply
copy:
    lda (ptr2),y
    sta (ptr1),y
    dey
    bpl copy
    stx RAM_BANK
    pla
    ldx #0
    rts
empty:
    lda #0
    tax
    rts
.endproc

_b6GetPictureOperation:
    jsr historyIndex
    bcs historyReject
    cmp _b6PictureOperationCount
    bcs historyReject
    jsr mapHistoryRow
@copy:
    lda (ptr2),y
    sta (ptr1),y
    dey
    bpl @copy
    bra historyDone

_b6SetPictureOperation:
    jsr historyIndex
    bcs historyReject
    cmp #255
    bcs historyReject
    jsr mapHistoryRow
@copy:
    lda (ptr1),y
    sta (ptr2),y
    dey
    bpl @copy
historyDone:
    stx RAM_BANK
    jmp historyTrue
historyReject:
    jmp historyFalse

.proc historyIndex
    sta ptr1
    stx ptr1+1
    jsr popax
    cpx #1
    bcs @done
    ldx _b6PictureOperationStorageBank
    beq @bad
    ldx ptr1
    bne @done
    ldx ptr1+1
    bne @done
@bad:
    sec
@done:
    rts
.endproc
.popseg

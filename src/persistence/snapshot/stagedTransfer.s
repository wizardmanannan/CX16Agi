.segment "BANKRAM0C"

.import _viewtab
.export _b6WriteSaveViews
viewRow = 39
viewBatch = 4 * viewRow

; The writer owns the address, count and bank. Use whole rows even when
; a custom stream needs the original one-record transfer boundary.
.proc _b6WriteSaveViews
    jsr pushax
    lda #<_viewtab
    ldx #>_viewtab
    jsr pushax
    lda #<(20 * viewRow)
    ldx #>(20 * viewRow)
    jsr pushax
    lda #1
    ldx #9
    jsr pushax
    lda #0
    ldx #viewBatch
    jmp writeViews
.endproc

; Fastcall A/X = stream. The payload's history check precedes all writes.
.proc _b6WriteSavePictureOperations
    jsr pushax
    lda _b6PictureOperationStorage
    ldx _b6PictureOperationStorage+1
    jsr pushax
    lda _b6PictureOperationCount
    ldx #0
    jsr aslax3
    jsr pushax
    lda #1                      ; Banked, followed by the bank on the stack.
    ldx _b6PictureOperationStorageBank
    jsr pushax
    dec a                       ; pushax preserves A = 1. Fall through with copyRead = 0.
.endproc

; Fastcall A = copyRead. The caller's arguments immediately follow our frame.
.proc _b6TransferStagedSaveData
    chunkSize = 40
    bulkSize = 160
    .assert viewBatch <= bulkSize, error, "VIEW batch exceeds transfer buffer"
    .assert viewBatch <> bulkSize && viewRow <> chunkSize, error, "VIEW limits must be distinct"
    amount = bulkSize
    chunkLimit = amount + 1
    copyRead = chunkLimit + 1
    banked = copyRead + 1
    bank = banked + 1
    remaining = bank + 1
    address = remaining + 2
    stream = address + 2
    frameSize = stream + 2

    ldx #chunkSize
    ldy _b6CrcVerifiedStream+1  ; No inspector active during capture or apply.
    beq :+
    cmp #0
    beq checkSpan
:
    jmp prepare

; Only the production banked tables may use larger chunks.
bankedBulk:
    ldx #bulkSize
checkSpan:
    pha
    ldy #6
    lda (c_sp),y
    sta ptr3
    iny
    lda (c_sp),y
    sta ptr3+1
    ldy #14
:
    lda (ptr3),y
    cmp snapshotLayout,y
    bne smallChunks
    dey
    bpl :-
    ldy #15
    lda (ptr3),y
    cmp #<(SNAPSHOT_CAPACITY + 1)
    iny
    lda (ptr3),y
    sbc #>(SNAPSHOT_CAPACITY + 1)
    bcs smallChunks
    ldy #2
    lda (c_sp),y
    ldy #17
    adc (ptr3),y
    sta tmp1
    ldy #3
    lda (c_sp),y
    ldy #18
    adc (ptr3),y
    bcs smallChunks
    sta tmp2
    ldy #15
    lda (ptr3),y
    cmp tmp1
    iny
    lda (ptr3),y
    sbc tmp2
    bcc smallChunks

    ; Only the inspector owns a verified reader. For a discarded read,
    ; advance over the checked span without copying it to the C stack.
    pla
    bne prepare
    lda ptr3
    cmp _b6CrcVerifiedStream
    bne stageZero
    lda ptr3+1
    cmp _b6CrcVerifiedStream+1
    bne stageZero
    ldy #23
    lda (ptr3),y
    bne stageZero
    ldy #17
    lda tmp1
    sta (ptr3),y
    iny
    lda tmp2
    sta (ptr3),y
    lda #1
    ldx #0
    ldy #8
    jmp addysp
stageZero:
    lda #0
    bra prepare
smallChunks:
    cpx #viewBatch
    bne :+
    ldx #viewRow
    bra restoreMode
:
    ldx #chunkSize
restoreMode:
    pla
prepare:
    pha
    ldy #banked
    jsr subysp
    txa
    ldy #chunkLimit
    sta (c_sp),y
    pla
    iny
    sta (c_sp),y
nextChunk:
    ldy #remaining+1
    lda (c_sp),y
    bne fullChunk
    dey
    lda (c_sp),y
    beq success
    ldy #chunkLimit
    cmp (c_sp),y
    bcc haveAmount
fullChunk:
    ldy #chunkLimit
    lda (c_sp),y
haveAmount:
    ldy #amount
    sta (c_sp),y
    sta tmp3
    lda c_sp
    sta ptr2
    lda c_sp+1
    sta ptr2+1
    jsr loadStream
    ldy #23
    lda (ptr3),y
    bne stageWrite
    jsr hasBuffer
    beq stageFile
    jsr readStagedBuffer
    beq failed
    ldy #amount
    sta (c_sp),y
    ldy #24
    lda (ptr3),y
    bne verified
    lda ptr3
    cmp _b6CrcVerifiedStream
    bne digest
    lda ptr3+1
    cmp _b6CrcVerifiedStream+1
    bne digest
verified:
    jmp applyRead               ; The buffered payload was already checksummed.
stageFile:
    jsr hasFile
    beq failed
    jsr fileArgs
    jsr _fread
    jsr fileCount
    bne failed
    jsr loadStream
    bra digest
success:
    lda #1
    bra finish
failed:
    lda #0
finish:
    ldx #0
    ldy #frameSize
    jmp addysp

stageWrite:
    ldy #address+1
    jsr ldaxysp
    sta ptr1
    stx ptr1+1
    jsr copyLinear
    ; Only the VIEW writer selects a 39- or 156-byte chunk limit.
    ; Clear the two pointers in the temporary copy before hashing it.
    ldy #chunkLimit
    lda (c_sp),y
    cmp #viewBatch
    beq scrubViews
    cmp #viewRow
    bne digest
scrubViews:
    ldy #10
scrubRow:
    lda #0
    sta (c_sp),y
    iny
    sta (c_sp),y
    iny
    iny
    iny
    sta (c_sp),y
    iny
    sta (c_sp),y
    tya
    clc
    adc #(viewRow - 5)
    tay
    cpy tmp3
    bcc scrubRow

digest:
    ldy #19
    lda (ptr3),y
    sta tmp1
    iny
    lda (ptr3),y
    sta tmp2
    lda c_sp
    sta ptr1
    lda c_sp+1
    sta ptr1+1
    ldy #amount
    lda (c_sp),y
    tax
    ldy #0
    jsr crcSpan                 ; Resident CRC consumes X bytes and preserves ptr3.
    ldy #19
    lda tmp1
    sta (ptr3),y
    iny
    lda tmp2
    sta (ptr3),y

    ldy #23
    lda (ptr3),y
    beq applyRead
    jsr hasFile
    bne writeFile
    jsr hasBuffer
    beq apply

    stz _b6CrcVerifiedStream
    stz _b6CrcVerifiedStream+1
    ldy #17
    lda (ptr3),y
    pha
    iny
    lda (ptr3),y
    sta ptr3+1
    pla
    sta ptr3
    lda c_sp
    sta ptr1
    lda c_sp+1
    sta ptr1+1
    ldy #amount
    lda (c_sp),y
    sta sreg
    stz sreg+1
    stz tmp2                    ; The linear pointer is the source for writes.
    jsr decsp4                  ; copy_prepared drops the reader/writer argument slots.
    jsr snapshot_copy::copy_prepared
    jsr loadStream
    ldy #amount
    lda (c_sp),y
    sta tmp3
    jsr readStagedBuffer::advancePosition
    bra apply

writeFile:
    jsr fileArgs
    jsr _fwrite
    jsr fileCount
    beq fileWritten
    jmp failed
fileWritten:
    jsr loadStream

apply:
    ldy #23
    lda (ptr3),y
    bne advance
applyRead:
    ldy #copyRead
    lda (c_sp),y
    beq advance
    ldy #address+1
    jsr ldaxysp
    sta ptr2
    stx ptr2+1
    lda c_sp
    sta ptr1
    lda c_sp+1
    sta ptr1+1
    ldy #amount
    lda (c_sp),y
    sta tmp3
    jsr copyLinear

advance:
    ldy #amount
    lda (c_sp),y
    sta tmp1
    ldy #address
    clc
    adc (c_sp),y
    sta (c_sp),y
    bcc :+
    iny
    lda (c_sp),y
    ina
    sta (c_sp),y
:
    ldy #remaining
    sec
    lda (c_sp),y
    sbc tmp1
    sta (c_sp),y
    iny
    lda (c_sp),y
    sbc #0
    sta (c_sp),y
    jmp nextChunk

loadStream:
    ldy #stream+1
    jsr ldaxysp
    sta ptr3
    stx ptr3+1
    rts

hasBuffer:
    ldy #2
    lda (ptr3),y
    iny
    ora (ptr3),y
    rts

hasFile:
    ldy #1
    lda (ptr3),y
    ora (ptr3)
    rts

fileArgs:
    lda c_sp
    ldx c_sp+1
    jsr pushax
    lda #1
    jsr pusha0
    ldy #amount+4
    lda (c_sp),y
    jsr pusha0
    ldy #1
    lda (ptr3),y
    tax
    lda (ptr3)
    rts

fileCount:
    cpx #0
    bne :+
    ldy #amount
    cmp (c_sp),y
:
    rts

copyLinear:
    ; The bounce is below the bank window. Select the caller's data bank.
    ldy #banked
    lda (c_sp),y
    beq flatAddress
    iny
    lda (c_sp),y
    bra selectedBank
flatAddress:
    lda RAM_BANK
selectedBank:
    sty tmp2                    ; Either argument offset is nonzero.
    tay
    ldx #0
    jmp copy_bank_chunk
.endproc

stageTable = _b6TransferStagedSaveData::bankedBulk
writeViews = _b6TransferStagedSaveData::checkSpan

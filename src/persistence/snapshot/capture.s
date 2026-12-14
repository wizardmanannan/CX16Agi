.segment "CODE"

; Fastcall A is a validated byte object count. The resident path is stacked.
.proc _b6CaptureSaveSnapshot
    fixedPayloadSize = 4065
    objectCount = 0             ; Reuse this byte for the header prefix.
    stream = 1
    position = stream + 17
    size = stream + 31
    path = size + 2
    frameEnd = path + 2
    initArg = 2

    tax
    lda RAM_BANK
    pha
    ldy #frameEnd+initArg-2      ; The caller supplied the path.
    jsr subysp
    txa
    ldy #objectCount+initArg
    sta (c_sp),y

    ; Freeze the IRQ clock from phase sampling through the in-memory copy.
    lda _timerEnabled
    pha
    stz _timerEnabled

    ; Two byte counts bound the sum by the 6360-byte snapshot capacity.
    stz tmp1
    lda _b6PictureOperationCount
    .repeat 3
        asl
        rol tmp1
    .endrepeat
    adc (c_sp),y                ; The last ROL shifted out a zero from tmp1.
    bcc :+
    inc tmp1
:
    clc
    adc #<fixedPayloadSize
    sta (c_sp)
    ldy #size+initArg
    sta (c_sp),y
    lda tmp1
    adc #>fixedPayloadSize
    iny
    sta (c_sp),y
    ldy #1
    sta (c_sp),y
    lda #3
    jsr leaa0sp
    jsr _b6InitSnapshotWriter

    lda #stream
    jsr leaa0sp
    jsr pushax
    ldy #objectCount+2
    lda (c_sp),y
    ldx #0
    ldy #$08
    sty RAM_BANK
    jsr _b6TransferSavePayload
    tax
    pla
    sta _timerEnabled           ; Resume before opening the snapshot file.
    txa
    cmp #0
    beq failed

    ldy #position
    lda (c_sp),y
    ldy #size
    cmp (c_sp),y
    bne failed
    ldy #position+1
    lda (c_sp),y
    ldy #size+1
    cmp (c_sp),y
    bne failed

    ; Put the header one byte before the dead stream to reuse position and CRC.
    lda (c_sp)
    ldy #16
    sta (c_sp),y
    iny
    lda #0
    sta (c_sp),y
    ldy #$03
    sty RAM_BANK
    lda c_sp
    ldx c_sp+1
    jsr _b6FinishSaveHeader

    ldy #path+3                 ; pushwysp indexes after reserving two bytes.
    jsr pushwysp
    lda #2
    jsr leaa0sp
    jsr pushax
    ldy #size+5
    jsr ldaxysp
    jsr _b6WriteSaveSnapshot
    bra finish
failed:
    lda #0
finish:
    tax
    pla
    sta RAM_BANK
    txa
    ldx #0
    ldy #frameEnd
    jmp addysp
.endproc

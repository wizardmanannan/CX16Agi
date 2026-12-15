.segment "BANKRAM0A"

; ptr1 = stream, ptr2 = destination, ptr3 = current offset then source.
; Compare the 16-bit position to each exclusive limit with carry.
.proc _b6TransferSaveByte
    sta ptr2
    stx ptr2+1
    jsr loadStream
transfer:                       ; ptr1 and the stacked argument both name the stream.
    ldy #23
    lda (ptr1),y
    bne write
    ldy #2
    jsr hasPointer
    bne buffered
    ldy #0
    jsr hasPointer
    beq fail
    jsr saveValue
    jsr filePointer
    jsr _fgetc
    cpx #$ff                    ; fgetc/fputc return an unsigned byte or EOF.
    beq ioFail
    pha
    jsr reload
    pla
    sta (ptr2)
    jmp checksum
write:
    ldy #0
    jsr hasPointer
    beq memoryWrite
    jsr saveValue
    lda (ptr2)
    ldx #0
    jsr pushax
    jsr filePointer
    jsr _fputc
    cpx #$ff
    beq ioFail
    jsr reload
hashOnly:
    jmp checksum
memoryWrite:
    ldy #2
    jsr hasPointer
    beq hashOnly
    jsr saveValue
    ldy #18
    lda (ptr1),y
    tax
    dey
    lda (ptr1),y
    jsr pushax
    lda ptr2
    ldx ptr2+1
    jsr pushax
    lda #<_b6SaveSnapshotWrite
    sta ptr4
    lda #>_b6SaveSnapshotWrite
    sta ptr4+1
    lda #$0c
    sta tmp4
    lda #1
    ldx #0
    jsr _trampoline
    jsr reload
    bra advance
ioFail:
    jsr incsp2
fail:
    lda #0
    tax
    jmp incsp2
buffered:
    ldy #17
    lda (ptr1),y
    sta ptr3
    iny
    lda (ptr1),y
    sta ptr3+1
    ldy #15                     ; bufferSize
    jsr compareLimit
    bcs fail
    ldy #4
    lda (ptr1),y
    beq second
    ldy #11
    jsr compareLimit
    ldy #2
    bcc address
second:
    ldy #7
    lda (ptr1),y
    beq third
    ldy #13
    jsr compareLimit
    bcs third
    ldy #11                     ; Second span starts at first split.
    ldx #5
    bra subtractBase
third:
    ldy #10
    lda (ptr1),y
    beq flat
    ldy #13
    ldx #8
subtractBase:
    sec
    lda ptr3
    sbc (ptr1),y
    sta ptr3
    iny
    lda ptr3+1
    sbc (ptr1),y
    sta ptr3+1
    txa
    tay
address:
    jsr addBase
    lda (ptr1),y                ; Bank follows the two-byte base pointer.
    jsr readBankByte
    bra advance
flat:
    ldy #2
    jsr addBase
    lda (ptr3)
    sta (ptr2)
advance:
    ldy #17
    lda (ptr1),y
    ina
    sta (ptr1),y
    bne advanced
    iny
    lda (ptr1),y
    ina
    sta (ptr1),y
advanced:
    ldy #24                     ; Apply is set only after snapshot validation.
    lda (ptr1),y
    bne skipBufferedReadCrc
    lda ptr1
    cmp _b6CrcVerifiedStream
    bne checksum
    lda ptr1+1
    cmp _b6CrcVerifiedStream+1
    bne checksum
skipBufferedReadCrc:
    ldy #23                     ; Buffered writers still need the CRC.
    lda (ptr1),y
    bne checksum
    ldx #0
    bra success
checksum:
    ldy #20
    lda (ptr1),y
    sta tmp2
    dey
    lda (ptr1),y
    sta tmp1
    lda (ptr2)
    sty sreg
    jsr crcFold
    sta (ptr1),y                ; crcFold returns the low CRC byte in A.
    iny
    lda tmp2
    sta (ptr1),y
success:
    lda #1
    jmp incsp2
saveValue:
    lda ptr2
    ldx ptr2+1
    jmp pushax                  ; Only external calls need the value pointer saved.
reload:
    jsr popax
    sta ptr2
    stx ptr2+1
loadStream:
    jsr ldax0sp
    sta ptr1
    stx ptr1+1
    rts
hasPointer:
    lda (ptr1),y
    iny
    ora (ptr1),y
    rts
filePointer:
    ldy #1
    lda (ptr1),y
    tax
    lda (ptr1)
    rts
compareLimit:
    lda ptr3
    cmp (ptr1),y
    iny
    lda ptr3+1
    sbc (ptr1),y
    rts
addBase:
    clc
    lda ptr3
    adc (ptr1),y
    sta ptr3
    iny
    lda ptr3+1
    adc (ptr1),y
    sta ptr3+1
    iny
    rts
.endproc

.pushseg
.segment "CODE"
; Like memCpyBanked, both addresses use the selected bank during the copy.
readBankByte:
    ldx RAM_BANK
    sta RAM_BANK
    lda (ptr3)
    sta (ptr2)
    stx RAM_BANK
    rts
.popseg

; Stage the word on the hardware stack. A short read advances the stream
; for the low byte but leaves both destination bytes untouched.
.proc _b6TransferSaveWord
    sta ptr2
    stx ptr2+1
    ldy #1
    lda (ptr2),y
    pha
    lda (ptr2)
    pha
    phx
    lda ptr2
    pha
    tsx                         ; +1/+2 destination, +3/+4 staged bytes.
    txa
    clc
    adc #3
    ldx #1
    jsr _b6TransferSaveByte     ; Consumes the caller's stream argument.
    cmp #0
    beq done
    lda ptr1                    ; Successful transfer retains both pointers.
    ldx ptr1+1
    jsr pushax
    inc ptr2                    ; The staged high byte is also on page one.
    jsr _b6TransferSaveByte::transfer
    cmp #0
    beq done
    ldy #23                     ; SaveStream.writing (layout checked in C).
    lda (ptr1),y
    bne written
    pla
    sta ptr2
    pla
    sta ptr2+1
    pla
    sta (ptr2)
    pla
    ldy #1
    sta (ptr2),y
    lda #1
    rts
written:
    lda #1
done:
    ply                         ; Preserve the byte transfer's zero high result.
    ply
    ply
    ply
    rts
.endproc

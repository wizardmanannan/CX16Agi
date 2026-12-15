.segment "CODE"
.export crcLow, crcHigh

; A carries the high byte. Alternate the low byte between tmp1 and tmp2.
; Leave Z set by INY so a full page needs no endpoint comparison.
.macro foldByte oldLow, newLow
    eor (ptr1),y
    tax
    lda crcLow,x
    sta newLow
    lda crcHigh,x
    eor oldLow
    iny
.endmacro
.macro foldPair
    foldByte tmp1, tmp2
    foldByte tmp2, tmp1
.endmacro

; X is a positive page count, Y is zero. Reuse the span counter for
; whole pages and keep the high CRC in A until ptr1 reaches the tail.
.proc crcPages
    stx sreg
    lda tmp2
page:
    foldPair
    foldPair
    bne page
    inc ptr1+1
    dec sreg
    bne page
    bra crcStore
.endproc

; Consume X bytes (zero means 256), starting at (ptr1) with Y zero.
crcSpan:
    stx sreg
    txa
    lsr
    bcc crcPairs
    ; Consume an odd leading byte with the scalar entry.
    lda (ptr1),y
    iny
; Index with the input byte XOR the old high byte. Shift the old low byte
; into the high byte and XOR in the polynomial remainder from the tables.
; Scalar callers enter with the byte in A and the current Y in sreg.
crcFold:
    eor tmp2
    tax
    lda crcHigh,x
    eor tmp1
    sta tmp2
    lda crcLow,x
    sta tmp1
    cpy sreg
    beq crcDone

crcPairs:
    lda tmp2
crcPair:
    foldPair
    cpy sreg
    bne crcPair
crcStore:
    sta tmp2
    lda tmp1
crcDone:
    ldx #0
    rts

; The input can occupy any RAM bank, so both table halves stay resident.
.pushseg
; LOWCODE follows the short startup stub. Both tables start near the
; beginning of a page without padding, limiting absolute,X crossings.
.segment "LOWCODE"

.macro emitCrcTable byteShift
    .local remainder
    .repeat 256, index
        remainder .set index << 8
        .repeat 8
            .if remainder & $8000
                remainder .set ((remainder << 1) & $ffff) ^ $1021
            .else
                remainder .set (remainder << 1) & $ffff
            .endif
        .endrepeat
        .byte (remainder >> byteShift) & $ff
    .endrepeat
.endmacro

crcLow:
    emitCrcTable 0
crcHigh:
    emitCrcTable 8
.popseg

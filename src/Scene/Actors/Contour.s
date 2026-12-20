; Only hardware sprite uploads may use transparency in a half pixel.
; add.to.pic writes to the bitmap (stride 160), where zero means black.
.ifdef PALETTE_TEST
.export _scanContour
BMP_DATA = ptr2
NEXT_DATA_INDEX: .byte 0
CEL_TRANS: .byte $FF
VERA_BYTES_PER_ROW: .byte 16
NO_SPLIT_SEGMENTS: .byte 1
edgePending: .byte 0
tailOn: .byte 0
; Call the real lookahead with a logical page break in the middle of a row.
_scanContour:
    sta NEXT_DATA_INDEX
    lda #<_bitmap
    sta ptr2
    lda #>_bitmap
    sta ptr2+1
    jsr prepareEdge
    lda tailOn
    asl
    ora edgePending
    ldx tailIndex
    rts
.else
.import _edgeMask, edgeEnabled
.endif
previousInset: .byte 0
previousTail: .byte 0
tailIndex: .byte 0
prepareEdge:
    stz edgePending
    stz tailOn
    lda edgeEnabled
    beq @skip
    lda VERA_BYTES_PER_ROW
    cmp #160
    beq @skip
    lda NO_SPLIT_SEGMENTS
    cmp #1
    beq :+
@skip:
    rts
:
    ldy NEXT_DATA_INDEX
    lda (BMP_DATA),y
    tax
    eor CEL_TRANS
    and #$F0
    beq :+
    lda #0
    bra @opaque
:   txa
    and #15
@opaque:
    ldx previousInset
    sta previousInset
    jsr _edgeMask
    cmp #$0F
    bne :+
    inc edgePending
:
    ; Inspect this RLE row without advancing the decoder. A wrapped
    ; index crosses a page once at most for an unsplit hardware cel.
    ldy NEXT_DATA_INDEX
    lda BMP_DATA+1
    pha
    ldx #0
@run:
    lda (BMP_DATA),y
    beq @endRow
    tax
    iny
    bne @run
    inc BMP_DATA+1
    bra @run
@endRow:
    txa
    eor CEL_TRANS
    and #$F0
    bne @flush
    txa
    and #15
    tax
    tya
    bne :+
    dec BMP_DATA+1
:   dey
    bra @last
@flush:
    ldx #0
@last:
    cpy NEXT_DATA_INDEX
    bne :+
    pla
    sta BMP_DATA+1
    stz previousTail
    rts
:   sty tailIndex
    tya
    bne :+
    dec BMP_DATA+1
:   dey
    lda (BMP_DATA),y
    and #15
    tay
    pla
    sta BMP_DATA+1
    lda previousTail
    ora #$80
    pha
    txa
    stx previousTail
    plx
    cpy #2              ; never trim a single-pixel run
    bcc @done
    jsr _edgeMask
    cmp #$F0
    bne @done
    inc tailOn
@done:
    rts

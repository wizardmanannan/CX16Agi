; Redraw the two quote glyphs with distinct tails and replace the solid
; underscore cursor with a thin rule. Cache the actual ROM for Classic.
.ifndef PALETTE_TEST
.segment "BANKRAM0E"
.endif
typeMode: .byte 0
typeSaved: .byte 0
glyphs: .res 48
fineType:
    .byte $99,$AA,$99,$AA,$66,$AA,$AA,$AA
    .res 8,$AA
    .byte $A5,$AA,$A5,$AA,$A6,$AA,$9A,$AA
    .res 8,$AA
    .res 12,$AA
    .byte $95,$56,$AA,$AA
glyphLo: .byte $20,$70,$F0
glyphHi: .byte $D2,$D2,$D5
typography:
    sty typeMode
    tya
    ora typeSaved
    beq @done
    ldx #0
    ldy #0
@tile:
    lda #$10
    sta VERA_addr_bank
    lda glyphHi,x
    sta VERA_addr_high
    lda glyphLo,x
    sta VERA_addr_low
    lda typeSaved
    bne @copy
    phy
@read:
    lda VERA_data0
    sta glyphs,y
    iny
    tya
    and #15
    bne @read
    ply
    lda glyphHi,x
    sta VERA_addr_high
    lda glyphLo,x
    sta VERA_addr_low
@copy:
    lda typeMode
    beq @classic
    lda fineType,y
    bra @write
@classic:
    lda glyphs,y
@write:
    sta VERA_data0
    iny
    tya
    and #15
    bne @copy
    inx
    cpx #3
    bne @tile
    lda #1
    sta typeSaved
@done:
    rts

.ifndef PALETTE_TEST
.segment "BANKRAM0F"
.endif
; Textbox ink, paper, and rule. Slot 1 is reserved for message boxes.
paper: .word $000,$FFF,$A00, $123,$FEC,$A42, $113,$EEF,$469
panel:
    address $1FA22
    ldx #0
    lda mode
    beq @write
    ldx #6
    lda effect
    cmp #5
    bcc @write
    ldx #12
@write:
    ldy #6
:   lda paper,x
    emit
    inx
    dey
    bne :-
    rts

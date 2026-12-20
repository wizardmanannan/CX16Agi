; Redraw the two quote glyphs with distinct tails and replace the solid
; underscore cursor with a thin rule. Cache the actual ROM for Classic.
.ifndef PALETTE_TEST
.segment "BANKRAM0E"
.endif
typeMode: .byte 0
typeSaved: .byte 0
.ifndef PALETTE_TEST
.pushseg
.segment "SCENE_BSS"
.endif
glyphs: .res 16*11
.ifndef PALETTE_TEST
.popseg
.endif
fineType:
    .byte $99,$AA,$99,$AA,$66,$AA,$AA,$AA
    .res 8,$AA
    .byte $A5,$AA,$A5,$AA,$A6,$AA,$9A,$AA
    .res 8,$AA
    .res 12,$AA
    .byte $95,$56,$AA,$AA
    ; Punctuation in two-bit tiles, ink 1 on paper 2.
    .byte $A9,$6A,$A9,$6A,$A9,$6A,$A9,$6A,$AA,$AA,$A9,$6A,$AA,$AA,$AA,$AA
    .byte $A5,$5A,$96,$A5,$AA,$A5,$AA,$5A,$A9,$6A,$AA,$AA,$A9,$6A,$AA,$AA
    .res 8,$AA
    .byte $A9,$6A,$A9,$6A,$A5,$AA,$AA,$AA
    .res 10,$AA
    .byte $A9,$6A,$A9,$6A,$AA,$AA
    ; Inset double rules and a narrow highlight inside the vertical rails.
    .res 10,0
    .byte $FF,$FF,$AA,$AA,$FF,$FF
    .byte $FF,$FF,$AA,$AA,$FF,$FF
    .res 10,0
    .repeat 8
        .byte $EE,$AA
    .endrepeat
    .repeat 8
        .byte $AA,$BB
    .endrepeat
glyphLo: .byte $20,$70,$F0,$10,$F0,$C0,$E0,$E0,$D0,$F0,$C0
glyphHi: .byte $D2,$D2,$D5,$D2,$D3,$D2,$D2,$D9,$D9,$D9,$D9
typography:
    tya
    beq :+
    lda #1
:   cmp typeMode
    beq @done
    sta typeMode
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
    cpx #11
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

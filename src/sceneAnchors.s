; Scan every eighth row for a six-pixel run of red, green or cyan.
; Anchor at most two effects. No matching material means no particle.
anchorX: .res 2
anchorHigh: .res 2
anchorY: .res 2
needed: .byte 0
runLength: .byte 0
scanRow: .byte 0
targetA: .byte 4,2,3
targetB: .byte 12,10,11
findAnchors:
    ldx effect
    cpx #2
    bcc :+
    cpx #5
    bcc :++
:   rts
:
    stz anchorY
    stz anchorY+1
    stz needed
    lda #16
    cpx #4
    bne :+
    lda #80
:   sta scanRow
@line:
    ; $1680 + y * 160, with y a multiple of eight
    lda scanRow
    lsr
    sta left
    lsr
    lsr
    clc
    adc left
    adc #$16
.ifdef PALETTE_TEST
    clc
    adc #>(_bitmap-$1680)
    sta ptr2+1
    lda #$80
    clc
    adc #<(_bitmap-$1680)
    sta ptr2
    bcc :+
    inc ptr2+1
:
.else
    sta VERA_addr_high
    lda #$80
    sta VERA_addr_low
    lda #$10
    sta VERA_addr_bank
.endif
    ldy #0
    stz runLength
@sample:
.ifdef PALETTE_TEST
    lda (ptr2),y
.else
    lda VERA_data0
.endif
    and #15
    cmp targetA-2,x
    beq @match
    cmp targetB-2,x
    beq @match
    cpx #4
    bne @break
    cmp #1
    beq @blue
    cmp #9
    bne @break
@blue:
    lda scanRow
    cmp #144
    bcs @match
@break:
    stz runLength
    bra @next
@match:
    inc runLength
    lda runLength
    cmp #6
    bne @next
    cpx #4
    bne @place
    lda scanRow
    cmp #144
    bcs @verify
    lda automatic
    beq @place
@verify:
    jsr isWater
    bne @advance
@place:
    tya
    sec
    sbc #5
    asl
    ldy needed
    sta anchorX,y
    lda #0
    rol
    sta anchorHigh,y
    lda scanRow
    clc
    adc #36
    sta anchorY,y
    inc needed
    cpy #1
    beq @done
    bra @advance
@next:
    iny
    cpy #160
    bne @sample
@advance:
    lda scanRow
    clc
    adc #8
    sta scanRow
    cmp #168
    bcs @done
    jmp @line
@done:
    rts

isWater:
    ; The row is a multiple of eight, so y*80 = (y/8)*$280.
    ; Dark or automatic water needs corroborating AGI control color 3.
    lda scanRow
    lsr
    lsr
    sta left
    lsr
    lsr
    clc
    adc left
    adc #$96
    sta VERA_addr_high
    tya
    sec
    sbc #3
    lsr
    pha
    lda scanRow
    and #8
    beq :+
    pla
    ora #$80
    bra :++
:   pla
:
    stz VERA_addr_bank
    sta VERA_addr_low
.ifdef PALETTE_TEST
    lda _ground
.else
    lda VERA_data0
.endif
    bcs :+
    lsr
    lsr
    lsr
    lsr
:   and #15
    cmp #3
    rts

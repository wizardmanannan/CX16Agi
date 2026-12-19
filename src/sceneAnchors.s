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
    stz runLength
    bra @next
@match:
    inc runLength
    lda runLength
    cmp #6
    bne @next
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
    cmp #160
    bcs @done
    jmp @line
@done:
    rts

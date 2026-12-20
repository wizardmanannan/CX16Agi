drawParticles:
    lda materialSlot
    beq :+
    lda phase
    and #7
    bne :+
    jsr pulse
:   address $1FFD0
    stz which
    lda phase
    jsr particle
    lda materialSlot
    beq :+
    lda needed
    cmp #1
    bne :+
    rts
:   inc which
    lda phase
    clc
    adc #$68
particle:
    sta time
    ldx effect
    cpx #2
    bcc @first
    cpx #5
    bcs @first
    and #8
    beq @first
    txa
    clc
    adc #$79
    bra @pose
@first:
    txa
    clc
    adc #$72
@pose:
    spriteByte
    lda #6
    spriteByte
    lda time
    lsr
    lsr
    lsr
    and #7
    tay
    cpx #2
    bcc @free
    cpx #5
    bcs @free
    cpx #4
    bne :+
    ; Move only downstream. Reset during the hidden part of the cycle.
    lda flow,y
    bra :++
:   lda drift,y
:   ldy which
    clc
    adc anchorX,y
    spriteByte
    lda anchorHigh,y
    adc #0
    spriteByte
    lda anchorY,y
    beq @position
    cpx #2
    bne @position
    lda time
    lsr
    and #7
    sta rise
    lda anchorY,y
    sec
    sbc rise
    bra @position
@free:
    lda drift,y
    clc
    adc originX,x
    bit time
    bpl :+
    clc
    adc #62
:   spriteByte
    lda #0
    spriteByte
    lda time
    lsr
    cpx #6
    beq @fall
    lsr
    cpx #7
    beq @fall
    and #15
    eor #15
@fall:
    clc
    adc originY,x
@position:
    sta particleY
    spriteByte
    lda #0
    spriteByte
    lda particleY
    beq :+
    lda time
    and #$30
    beq :+
    lda #8
:   spriteByte
    lda materialSlot
    spriteByte
    rts
rise: .byte 0
which: .byte 0
particleY: .byte 0
time: .byte 0
flow: .byte 0,0,0,1,2,3,4,4
drift: .byte 0,1,3,4,4,3,1,0
originX: .byte 0,108,96,83,132,46,101,65,118
originY: .byte 0,93,107,60,145,51,42,55,97

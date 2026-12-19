; Sample ego in bank 9 through a resident stub. No C calls in the IRQ.
.ifndef PALETTE_TEST
.import _offsetOfFlags, _offsetOfXPos, _offsetOfYPos, _offsetOfXSize, _viewtab
.segment "CODE"
sampleEgo:
    lda #9
    sta RAM_BANK
    ldy _offsetOfFlags
    lda _viewtab,y
    and #1
    beq @hidden
    ldy _offsetOfXPos
    lda _viewtab,y
    pha
    ldy _offsetOfXSize
    ldx _viewtab,y
    ldy _offsetOfYPos
    lda _viewtab,y
    tay
    pla
    bra @back
@hidden:
    ldy #0
@back:
    pha
    lda #15
    sta RAM_BANK
    pla
    rts
.segment "BANKRAM0F"
.else
sampleEgo:
    lda #140
    ldx #8
    ldy #130
    rts
.endif

shadowX: .word 0
size: .byte 0
animate:
    lda effect
    cmp #9
    beq @shadow
    lda currentPic
    cmp #45
    bcc @shadow
    cmp #48
    bcs @shadow
    jmp @particles
@shadow:
    jsr sampleEgo
    cpy #1
    bcc :+
    cpy #167
    bcc :++
:   jmp @off
:
    asl
    sta shadowX
    lda #0
    rol
    sta shadowX+1
    txa
    clc
    adc shadowX
    sta shadowX
    bcc :+
    inc shadowX+1
:   ldx #4
    lda #0
    cpy #100
    bcc :+
    ldx #8
    lda #$10
:   sta size
    txa
    sta left
    lda shadowX
    sec
    sbc left
    sta shadowX
    bcs :+
    dec shadowX+1
:   address $1FFC8
    lda size
    beq :+
    lda #1
:   ora #$70
    spriteByte
    lda #6
    spriteByte
    lda shadowX
    spriteByte
    lda shadowX+1
    and #3
    spriteByte
    tya
    clc
    adc #36
    spriteByte
    lda #0
    spriteByte
    lda #8
    spriteByte
    lda size
    spriteByte
    bra @particles
@off:
    address $1FFCE
    lda #0
    spriteByte
@particles:
    lda effect
    cmp #9
    bne drawParticles
    rts

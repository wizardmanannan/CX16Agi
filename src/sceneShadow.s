shadowSlot: .byte 0
shadowX: .word 0
size: .byte 0
animate:
    stz shadowSlot
    lda automatic
    bne @shadow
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
    ldy flightGame
    lda shadowSlot
    jsr sampleActor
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
:   cpx #8
    bcc @small
    cpy #100
    bcc @small
    ldx #8
    lda #$10
    bra @size
@small:
    ldx #4
    lda #0
@size:
    sta size
    txa
    sta left
    lda shadowX
    sec
    sbc left
    sta shadowX
    bcs :+
    dec shadowX+1
:   address $1FFC8
    lda shadowSlot
    clc
    adc #$C8
    sta VERA_addr_low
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
    bra @advance
@off:
    address $1FFCE
    lda shadowSlot
    clc
    adc #$CE
    sta VERA_addr_low
    lda #0
    spriteByte
@advance:
    lda effect
    cmp #9
    bne @particles
    lda shadowSlot
    clc
    adc #8
    sta shadowSlot
    cmp #24
    bcs :+
    jmp @shadow
:   rts
@particles:
    jmp drawParticles

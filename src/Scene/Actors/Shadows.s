shadowSlot: .byte 0
; The actor pointer expires when sampleActor returns.
shadowX = ptr1
size: .byte 0
shadowPattern: .byte 0
animate:
    stz shadowSlot
    lda automatic
    bne @shadow
    lda effect
    cmp #9
    beq @shadow
    cmp #10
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
    ; With one material sprite the last slot takes the nearest actor.
    cmp #16
    bne :+
    ldx materialSlot
    beq :+
    ldx needed
    beq :+
    lda #8
:   jsr sampleActor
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
:   lda #$70
    sta shadowPattern
    cpx #6
    bcc @small
    cpx #8
    bcs :+
    cpy #124
    bcc @small
    lda #$7E
    bra @medium
:
    cpy #100
    bcc @small
    lda #$7E
    cpy #124
    bcc :+
    lda #$71
:
@medium:
    sta shadowPattern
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
    lda shadowPattern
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
    lda shadowSlot
    cmp #16
    beq @done
    lda effect
    cmp #9
    beq @next
    lda materialSlot
    beq @particles
    lda needed
    beq @next
    jsr drawParticles
    lda needed
    cmp #1
    bne @done
    lda #16
    bra @assign
@next:
    lda shadowSlot
    clc
    adc #8
@assign:
    sta shadowSlot
    jmp @shadow
@done:
    rts
@particles:
    jmp drawParticles

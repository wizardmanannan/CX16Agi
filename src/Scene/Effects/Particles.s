; Actor coordinates have already been emitted. No actor read occurs
; between the two particle writes, so both bytes are free until return.
time = ptr1
which = ptr1+1
drawParticles:
    lda effect
    cmp #10
    bne :+
    ldy phase
    lda #8
    jmp runDetail
:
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
    cpx #3
    bne @flow
    ldy which
    lda anchorY,y
    cmp #148
    bcc @leaf
    lda #0               ; grass bends in place at its root
    bra @anchored
@leaf:
    lda time
    lsr
    lsr
    lsr
    and #7
    tay
@flow:
    cpx #4
    bne :+
    ; Move only downstream. Reset during the hidden part of the cycle.
    lda flow,y
    bra :++
:   lda drift,y
:
@anchored:
    ldy which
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
    tay
    spriteByte
    lda #0
    spriteByte
    tya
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
flow: .byte 0,0,0,1,2,3,4,4
drift: .byte 0,1,3,4,4,3,1,0
originX: .byte 0,108,96,83,132,46,101,65,118
originY: .byte 0,93,107,60,145,51,42,55,97

.ifndef PALETTE_TEST
.segment "BANKRAM01"
mirrorPhase = $0400+220
.else
.import _mirrorPhase
mirrorPhase = _mirrorPhase
.endif
; In KQ3 picture 74 the script starts cycling the mirror (object 4,
; view 187 at 63,54) at step 16. Use only the two spare sprite slots.
mirrorLight:
    address $1FFD0
    lda mirrorPhase
    cmp #16
    bcc @dark
    tya
    lsr
    lsr
    lsr
    and #3
    tax
    jsr @spark
    txa
    eor #2
    tax
@spark:
    lda #$7A
    spriteByte
    lda #6
    spriteByte
    lda mirrorX,x
    spriteByte
    lda #0
    spriteByte
    lda mirrorY,x
    spriteByte
    lda #0
    spriteByte
    lda #8
    spriteByte
    lda #0
    spriteByte
    rts
@dark:
    lda #$D6
    sta VERA_addr_low
    lda #0
    spriteByte
    lda #$DE
    sta VERA_addr_low
    lda #0
    spriteByte
    rts
mirrorX: .byte 128,134,142,136
mirrorY: .byte 84,78,83,86
.ifndef PALETTE_TEST
.segment "BANKRAM0F"
.endif

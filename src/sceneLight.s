busy: .byte 0
_bFFrame:
    lda busy
    bne @skip
    lda effect
    ora fade
    bne :+
@skip:
    rts
:   php
    sei
    jsr savePort
    inc phase
    lda fade
    beq :+
    dec fade
    lda fade
    and #3
    bne :+
    jsr light
:   lda hasDetail
    beq :+
    jsr animate
    lda effect
    cmp #6
    bne :+
    lda phase
    cmp #128
    beq @flash
    cmp #136
    bne :+
@flash:
    jsr light
:
    jsr restorePort
    plp
    rts

shade: .byte 0
; Short nonblocking reveal. Scale each nibble independently.
light:
    lda ptr1
    pha
    lda ptr1+1
    pha
    lda active
    sta ptr1
    lda active+1
    sta ptr1+1
    address $1FA00
    ldy #0
@loop:
    lda (ptr1),y
    ldx fade
    beq @full
    and #$EE
    lsr
    cpx #5
    bcc @tint
    and #$EE
    lsr
    cpx #9
    bcc @write
    lda #0
    bra @write
@tint:
    ; Warm sunrise and cool underground reveals lead with one channel.
    tax
    tya
    and #1
    beq @cool
    lda effect
    cmp #5
    bne @plain
    lda currentPic
    cmp #46
    bne @plain
    lda (ptr1),y
    bra @write
@cool:
    lda effect
    cmp #8
    bne @plain
    txa
    and #$F0
    sta shade
    lda (ptr1),y
    and #15
    ora shade
    bra @write
@plain:
    txa
    bra @write
@full:
    cpy accent
    bne @weather
    cpy #0
    beq @write
    clc
    adc step
    bra @write
@weather:
    ldx effect
    cpx #6
    bne @write
    ldx phase
    cpx #128
    bne @write
    ; One low-intensity cloud flash, preserving black.
    cpy #2
    bcc @write
    cpy #30
    bcs @write
    ora #2
@write:
    emit
    iny
    cpy #32
    bne @loop
    pla
    sta ptr1+1
    pla
    sta ptr1
    rts

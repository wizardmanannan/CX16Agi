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
    beq @motion
    dec fade
    beq @update
    lda blend
    beq @update
    ; Crossfades hold each quarter for three ticks. Only skip IRQ
    ; writes, since an overlay can replace the target between ticks.
    lda fade
    cmp #9
    beq @update
    cmp #6
    beq @update
    cmp #3
    bne @motion
@update:
    jsr light
@motion:
    lda hasDetail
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
light:
    address $1FA00
    ldy #0
    lda sharedBase
    beq @normal
    lda mode
    beq @normal
    ; Preserve the interrupted caller's pointer and keep fallback actors
    ; on their game palette even when a reveal is already under way.
    lda ptr1
    pha
    lda ptr1+1
    pha
    jsr managedGrade
:   lda (ptr1),y
    emit
    iny
    cpy #32
    bne :-
    pla
    sta ptr1+1
    pla
    sta ptr1
    rts
@normal:
    lda fade
    bne :+
    jmp @full
:   ldx blend
    beq :+
    jmp crossfade
:   lda #12
    sec
    sbc fade
    asl
    asl
    asl
    asl
    sta rampRow
    ; Dawn leads with red, underground magic with blue.
    stz lead
    lda effect
    cmp #9
    bne :+
    ldx flightGame
    cpx #1
    bne @fade
    ldx currentPic
    cpx #52
    beq @blue
    bra @fade
:   cmp #8
    beq @blue
    cmp #5
    bne @fade
    lda currentPic
    cmp #46
    bne @fade
    inc lead
    bra @fade
@blue:
    dec lead
@fade:
    lda targetGrade,y
    lsr
    lsr
    lsr
    lsr
    jsr scale
    asl
    asl
    asl
    asl
    sta shade
    lda targetGrade,y
    and #15
    ldx lead
    bpl :+
    jsr early
    bra @pack
:   jsr scale
@pack:
    ora shade
    emit
    iny
    lda targetGrade,y
    ldx lead
    cpx #1
    bne :+
    jsr early
    bra @red
:   jsr scale
@red:
    emit
    iny
    cpy #32
    bne @fade
    rts
@full:
    lda targetGrade,y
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
    bne @full
    rts

early:
    ldx rampRow
    cpx #$80
    bcs @done
    pha
    txa
    lsr
    and #$70
    clc
    adc rampRow
    sta shadeLead
    pla
    ora shadeLead
    tax
    lda rampLevels,x
@done:
    rts
shadeLead: .byte 0

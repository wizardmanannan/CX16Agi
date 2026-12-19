; Background-only RGB444 steps. Keep slot zero, white and UI intact.
; Primary, supporting index, palette byte, delta, animation.
treatments:
    .byte 2,10, 4,$10,3         ; forest
    .byte 3,11, 6,1,4           ; sea
    .byte 6,14,12,$10,9         ; sand
    .byte 7, 8,14,1,9           ; stone
    .byte 1, 9, 2,1,9           ; twilight
    .byte 5,13,10,1,9           ; violet shadows
    .byte 0, 8,16,1,9           ; dark metal
treatmentsEnd:
chooseAccent:
    ldx #0
@try:
    ldy treatments,x
    lda above,y
    cmp #24
    bcc @next
    ldy treatments+1,x
    clc
    adc above,y
    cmp #81
    bcs @match
@next:
    txa
    clc
    adc #5
    tax
    cpx #(treatmentsEnd-treatments)
    bcc @try
    rts
@match:
    lda treatments+2,x
    sta accent
    lda treatments+3,x
    sta step
    lda treatments+4,x
    sta effect
    rts

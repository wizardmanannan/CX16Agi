; Primary, supporting index, effect, then three (byte offset, delta)
; pairs in the background copy. Deltas stay inside their RGB444 nibbles
; for the supported game tables. Never modify black, white or red.
treatments:
    .byte 2,10,3,  4,$10, 20,$FF,16,$FF  ; foliage, gold, cool shadows
    .byte 3,11,4,  6,1,    2,1, 18,$10  ; turquoise and reflected sky
    .byte 6,14,9, 12,$10, 28,1, 14,1    ; ochre and pale sand
    .byte 7, 8,9, 14,1,   16,$FF,12,$10    ; stone and warm timber
    .byte 1, 9,9,  2,1,   15,$FF,18,$F0 ; moonlight
    .byte 5,13,9, 10,1,    6,1, 23,$FF  ; indigo and cyan
    .byte 0, 8,9, 16,$FF,15,$FF,6,$10  ; dark metal and instruments
treatmentsEnd:
chooseAccent:
    ldx #0
@try:
    ldy treatments,x
    lda histogram,y
    cmp #24
    bcc @next
    ldy treatments+1,x
    clc
    adc histogram,y
    cmp #81
    bcs @match
@next:
    txa
    clc
    adc #9
    tax
    cpx #(treatmentsEnd-treatments)
    bcc @try
    ; Only pay for a flame search when a red and yellow sample coexist.
    lda histogram+14
    beq :+
    lda histogram+4
    ora histogram+12
    beq :+
    lda #2
    sta effect
:   rts
@match:
    lda treatments+2,x
    cmp #4
    bne :+
    ; Require cyan across at least half the two lowest sample rows.
    lda histogram+3
    clc
    adc histogram+11
    sec
    sbc upperCyan
    cmp #20
    bcc @next
    lda #4
:   sta effect
    lda #3
    sta changes
    jsr artDirection
@patch:
    ldy treatments+3,x
    lda targetGrade,y
    clc
    adc treatments+4,x
    sta targetGrade,y
    inx
    inx
    dec changes
    bne @patch
    rts
changes: .byte 0

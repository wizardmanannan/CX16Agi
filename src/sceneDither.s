; Stagger a repeated boundary between broad dark/light runs. A one-pixel
; vertical stripe or isolated highlight keeps both physical pixels.
.macro ditherFilter above, currentLine
dither:
    cmp #2
    bne @keep
    cpx #2
    bcc @keep
    lda previous
    cmp currentLine-2,x
    bne @keep
    cmp above-2,x
    bne @keep
    lda original
    cmp above+1,x
    bne @keep
    lda rows
    and #1
    rts
@keep:
    lda #0
    rts
.endmacro

; Address by the two AGI indices. Leave ink, skin, timber and white intact.
; 0 protects the edge, 1 permits a diagonal, 2 also permits a dither ramp.
edgeRules:
.repeat 256, pair
    .if (($9051 >> (pair >> 4)) & 1) || (($9051 >> (pair & 15)) & 1)
        .byte 0
    .elseif ((pair >> 4) ^ (pair & 15)) = 8
        .byte 2
    .else
        .byte 1
    .endif
.endrepeat

edgeDecision:
    and #15
    sta pairIndex
    lda previous
    and #$F0
    ora pairIndex
    tay
    lda edgeRules,y
    beq @done
    ldy above,x
    cpy previous
    bne dither
    cpx #159
    beq @keep
    lda above+1,x
    beq @extend
    cmp original
    bne @keep
    ; Leave alternating checkerboards at their original density.
    cpx #2
    bcc @right
    lda above-2,x
    cmp original
    bne @extend
    cpx #158
    bcs @keep
@right:
    lda above+2,x
    cmp previous
    beq @keep
@extend:
    lda #1
@done:
    rts
@keep:
    lda #0
    rts
pairIndex: .byte 0

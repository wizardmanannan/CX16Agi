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

.macro edgeFilter above, currentLine
edgeDecision:
    and #15
    sta pairIndex
    lda previous
    and #$F0
    ora pairIndex
    tay
    lda edgeRules,y
    bne :+
    rts
:   cpx #159
    beq @keep
    ldy above,x
    cpy previous
    beq @left
    cpy original
    bne @keep
    ldy above-1,x
    cpy previous
    bne :+
    jmp dither
:
    ; Rightward step. Require two pixels on both sides in the upper row.
    cpy original
    bne @keep
    cpx #3
    bcc @keep
    lda above-2,x
    cmp previous
    beq @one
    cmp original
    bne @keep
    cpx #4
    bcc @keep
    lda previous
    cmp above-4,x
    bne @keep
@one:
    cmp above-3,x
    bne @keep
    cmp currentLine-2,x
    bne @keep
    bra @extend
@left:
    lda above+1,x
    beq @tip
    cmp previous
    bne @short
    cpx #157
    bcs @keep
    lda original
    cmp above+3,x
    bne @keep
    bra @support
@short:
    cmp original
    bne @keep
    cpx #158
    bcs @keep
@support:
    cmp above+2,x
    bne @keep
    lda above-1,x
    cmp previous
    bne @keep
    bra @extend
@tip:
    ; Preserve the narrow two-tone step at the left frame edge.
    cpx #1
    bne @keep
@extend:
    lda #1
    rts
@keep:
    lda #0
    rts
.endmacro

; A is the pixel above X. Keep Y as the mock read cursor until the
; right side is consumed.
    cmp previous
    beq @left
    cmp original
    bne @keep
    lda above-1
    cmp previous
    bne :+
    jmp dither
:
    lda rule
    cmp #3
    beq @keep
    lda above-1
    ; Rightward step. Require two pixels on both sides in the upper row.
    cmp original
    bne @keep
    cpx #3
    bcc @keep
    cpx lastEnd
    beq @keep
    jsr farLeft
    lda above-2
    cmp previous
    beq @one
    cmp original
    bne @keep
    cpx #4
    bcc @keep
    lda previous
    cmp above-3
    beq @two
    cpx #5
    bcc @keep
    ldy above-3
    cpy original
    bne @keep
    cmp above-5
    bne @keep
    cmp above-4
    bne @keep
    bra @extend
@two:
    cmp above-4
    bne @keep
@one:
    cmp above-3
    bne @keep
    bra @extend
@keep:
    lda #0
    rts
@left:
    lda rule
    cmp #3
    beq @keep
    nextTap
    cmp #0
    beq @tip
    cmp previous
    bne @short
    cpx #157
    bcs @keep
    nextTap
    cmp original
    beq @support
    cpx #156
    bcs @keep
    cmp previous
    bne @keep
    nextTap
    cmp original
    bne @keep
    bra @support
@short:
    cmp original
    bne @keep
    cpx #158
    bcs @keep
@support:
    nextTap
    cmp original
    bne @keep
@checkLeft:
    lda above-1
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

; Address by the two AGI indices. Leave ink, skin, timber and white intact.
; 0 protects, 1 permits a diagonal, 2 adds dithering, 3 only shades runs.
edgeRules:
.repeat 256, pair
    .if (pair = $6E) || (pair = $E6) || (pair = $78) || (pair = $87)
        .byte 3
    .elseif (($9051 >> (pair >> 4)) & 1) || (($9051 >> (pair & 15)) & 1)
        .byte 0
    .elseif ((pair >> 4) ^ (pair & 15)) = 8
        .byte 2
    .else
        .byte 1
    .endif
.endrepeat

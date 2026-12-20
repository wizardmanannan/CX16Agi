; Stagger a repeated boundary between broad dark/light runs. A one-pixel
; vertical stripe or isolated highlight keeps both physical pixels.
.macro ditherFilter above, currentLine
dither:
    cmp #2
    bcc @keep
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
    ; Four-row coverage masks. Material pairs share the AGI low nibble.
    lda rows
    and #3
    tay
    lda previous
    and #15
    cmp #8
    bcc :+
    lda original
    and #15
:   cmp #7
    beq @stone
    cmp #6
    beq @wood
    cmp #2
    beq @leaves
    cmp #3
    beq @water
    tya
    and #1
    rts
@stone:
    cpy #2              ; sparse mortar
    beq @ink
    bra @keep
@wood:
    tya
    and #1              ; alternating grain
    eor #1
    rts
@leaves:
    cpy #2
    beq @keep
    txa
    eor rows
    and #1
    rts
@water:
    cpy #2              ; two adjacent reflection rows
    bcc @keep
@ink:
    lda #1
    rts
@keep:
    lda #0
    rts
.endmacro

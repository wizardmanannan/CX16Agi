; Called with the cel's bitmap bank selected, so this small filter and
; its enable byte must be resident. A=current and X=previous left inset.
.segment "CODE"
.export _edgeMask, edgeEnabled
edgeEnabled: .byte 0
_edgeMask:
    ldy edgeEnabled
    beq @square
    ; prepareEdge returns 1..15 for transparent runs or a nonzero
    ; high nibble for opaque runs. Only the former contribute an inset.
    ; X bit 7 requests the reflected mask for the trailing run.
    cpx #$80
    bcc @leading
    phx
    pha
    txa
    and #$7F
    tax
    pla
    jsr @leading
    plx
    cmp #$0F
    bne @square
    lda #$F0
    rts
@leading:
    cpx #0
    beq @square
    cpx #16
    bcs @square
    cmp #16
    bcc :+
    lda #0
:   stx comparison
    sec
    sbc comparison
    bcs :+
    eor #$FF
    inc
:   dec
    cmp #2                  ; accept one- and two-pixel inset steps
    bcs @square
    lda #$0F
    rts
@square:
    lda #$FF
    rts
comparison: .byte 0
.ifdef PALETTE_TEST
.include "spriteContour.s"
.endif

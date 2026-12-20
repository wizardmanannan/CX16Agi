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
    cpx #16
    bcs @square
    cmp #16
    bcc :+
    lda #0
:   inc
    sta comparison
    txa
    sec
    sbc comparison
    cmp #2                  ; accept one- and two-pixel inset steps
    bcs @square
    lda #$0F
    rts
@square:
    lda #$FF
    rts
comparison: .byte 0

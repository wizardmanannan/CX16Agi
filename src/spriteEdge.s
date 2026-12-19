; Called with the cel's bitmap bank selected, so this small filter and
; its enable byte must be resident. A=current and X=previous left inset.
.segment "CODE"
.export _edgeMask, edgeEnabled
edgeEnabled: .byte 0
_edgeMask:
    ldy edgeEnabled
    beq @square
    inc
    sta comparison
    cpx comparison
    bne @square
    lda #$0F
    rts
@square:
    lda #$FF
    rts
comparison: .byte 0

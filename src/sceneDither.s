; Only stagger repeated ramps. Skip black, red/skin, brown and greys.
ramp: .byte 0,1,1,1,0,1,0,0
dither:
    cpy original
    bne @keep
    eor left
    cmp #$88
    bne @keep
    lda rows
    and #1
    beq @keep
    lda original
    and #7
    tay
    lda ramp,y
    rts
@keep:
    lda #0
    rts

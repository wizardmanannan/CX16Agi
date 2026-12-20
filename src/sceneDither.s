; Stagger only repeated vertical runs of a dark/light pair.
dither:
    cmp #2
    bne @keep
    cpy original
    bne @keep
    lda rows
    and #1
    rts
@keep:
    lda #0
    rts

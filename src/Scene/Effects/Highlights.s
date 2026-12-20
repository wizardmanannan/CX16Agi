; Text tiles use indices 1..3. Reserve 4 and 5 for material sprites so
; the glints can pulse without changing scenery, actors or dialogue ink.
materialSlot: .byte 0
glints:
    .word $F83,$FE5, $D42,$FB3
    .word $296,$BE5, $184,$9D5
    .word $6FF,$FFF, $4CF,$9FF
setMaterial:
    stz materialSlot
    lda effect
    sec
    sbc #2
    cmp #3
    bcc :+
    rts
:
    inc materialSlot
pulse:
    lda effect
    sec
    sbc #2
    asl
    asl
    asl
    tax
    lda phase
    and #8
    beq :+
    inx
    inx
    inx
    inx
:   address $1FA28
    ldy #4
:   lda glints,x
    emit
    inx
    dey
    bne :-
    rts

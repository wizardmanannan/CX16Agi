; Store port state in bank RAM. All callers own the interrupt mask.
port: .res 4
savePort:
    lda VERA_ctrl
    sta port
    stz VERA_ctrl
    ldx #2
:   lda VERA_addr_low,x
    sta port+1,x
    dex
    bpl :-
    rts
restorePort:
    ldx #2
:   lda port+1,x
    sta VERA_addr_low,x
    dex
    bpl :-
    lda port
    sta VERA_ctrl
    rts

.macro address target
    lda #$10 | ^target
    sta VERA_addr_bank
    lda #>target
    sta VERA_addr_high
    lda #<target
    sta VERA_addr_low
.endmacro

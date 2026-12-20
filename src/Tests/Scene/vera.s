.include "ports.inc"
.import _vram, _writes
.export recordWrite
; Sim65 has ordinary RAM at the VERA ports. Model DATA0 auto-increment
; and reject any write outside the 512 palette bytes or with IRQs enabled.
recordWrite:
    php
    sta value
    phx
    lda VERA_ctrl
    bne bad
    lda VERA_addr_bank
    cmp #$11
    bne bad
    tsx
    lda $0102,x
    and #4
    beq bad
    ldx VERA_addr_low
    lda VERA_addr_high
    cmp #$FA
    beq low
    cmp #$FB
    bne bad
    lda value
    sta _vram+256,x
    bra advance
low:
    lda value
    sta _vram,x
advance:
    inc VERA_addr_low
    bne :+
    inc VERA_addr_high
:
    inc _writes
    bne :+
    inc _writes+1
:
    plx
    lda value
    plp
    rts
bad:
    brk
value: .byte 0

; Simulate an interrupted caller with live pointer bytes.
.importzp ptr1, ptr2, ptr3, ptr4
.import _bFFrame
.export _guardFrame
_guardFrame:
    ldx #7
:   txa
    clc
    adc #$91
    sta ptr1,x
    dex
    bpl :-
    jsr _bFFrame
    ldx #7
:   txa
    clc
    adc #$91
    cmp ptr1,x
    bne bad
    dex
    bpl :-
    rts
.assert ptr2 = ptr1+2 && ptr3 = ptr1+4 && ptr4 = ptr1+6, lderror, "sim65 pointer layout"

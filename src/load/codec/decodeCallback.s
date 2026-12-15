.setcpu "65C02"

.import callptr4
.export b6CallDecodeCallback

RAM_BANK = $00

.segment "CODE"

; The cc65 callback owns its arguments and scratch registers. Return to the
; decoder with the original bank and IRQ state even if the callback changes them.
b6CallDecodeCallback:
    php
    tay
    lda RAM_BANK
    pha
    tya
    jsr callptr4
    tay
    pla
    sta RAM_BANK
    plp
    tya
    rts

.include "load/codec/banked/callbacks.s"

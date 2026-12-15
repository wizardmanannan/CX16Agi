.segment "BANKRAM01"

.proc _b6VeraRevealResourceFailure
sample:
    php
    sei
    bit VERA_ien
    bvc retry
    lda VERA_irqline_l
    and #$f0
    cmp #$e0                    ; Publish on lines 480–495 before frame wrap.
    bne retry
    stz VERA_ctrl
    lda #$21
    sta VERA_dc_video
    plp
    rts
retry:
    plp
    bra sample
.endproc

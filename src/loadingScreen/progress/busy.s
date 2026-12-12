; Nested dependency loads share one timer. After half a second pulse a thin
; line at the bottom edge without touching either VRAM port or game tiles.
.pushseg
.bss
busyDepth: .res 1
.segment "BANKRAM04"
.export _b4BeginBusy, _b4EndBusy, busyFrame
busyDelay:  .byte 0
busyBorder: .byte 0
busyBottom: .byte 0

_b4BeginBusy:
    lda busyDepth
    bne :+
    lda #30
    sta busyDelay
:
    inc busyDepth
    rts

busyFrame:
    lda busyDelay
    beq @pulse
    dec busyDelay
    bne @done
    lda VERA_ctrl
    pha
    stz VERA_ctrl
    lda VERA_dc_border
    sta busyBorder
    lda #2
    sta VERA_ctrl
    lda VERA_dc_vstop
    sta busyBottom
    dec
    sta VERA_dc_vstop
    pla
    sta VERA_ctrl
@pulse:
    lda VERA_ctrl
    pha
    stz VERA_ctrl
    lda _vSyncCounter
    and #8
    ora #3
    sta VERA_dc_border
    pla
    sta VERA_ctrl
@done:
    rts

_b4EndBusy:
    dec busyDepth
    bne @done
    lda busyDelay
    bne @done
    php
    sei
    lda VERA_ctrl
    pha
    lda #2
    sta VERA_ctrl
    lda busyBottom
    sta VERA_dc_vstop
    stz VERA_ctrl
    lda busyBorder
    sta VERA_dc_border
    pla
    sta VERA_ctrl
    plp
@done:
    rts
.popseg

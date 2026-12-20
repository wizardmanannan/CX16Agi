; Sample one packed priority byte at the center of the feet. A block
; of 16 rows spans exactly five pages, so two short tables suffice.
baseline: .byte 0
midpoint: .byte 0
rowLow:
.repeat 16, line
    .byte <(80*line)
.endrepeat
rowPage:
.repeat 16, line
    .byte >($9600+80*line)
.endrepeat
.ifdef PALETTE_TEST
.import _ground
.endif
groundAtFeet:
    sta midpoint
    lda baseline
    and #15
    tax
    lda baseline
    lsr
    lsr
    lsr
    lsr
    sta pageBlock
    asl
    asl
    adc pageBlock
    adc rowPage,x
    tay
    stz VERA_addr_bank
    lda midpoint
    lsr
    clc
    adc rowLow,x
    bcc :+
    iny
:   sty VERA_addr_high
    sta VERA_addr_low
    lsr midpoint
.ifdef PALETTE_TEST
    lda _ground
.else
    lda VERA_data0
.endif
    bcs :+
    lsr
    lsr
    lsr
    lsr
:   and #15
    cmp #4
    beq @ground
    bcc @hidden
    sta terrain
    field _offsetOfPriority
    cmp terrain
    bcc @hidden
@ground:
    lda baseline
    rts
@hidden:
    lda #0
    rts
pageBlock: .byte 0
terrain: .byte 0

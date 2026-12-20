; The gap after the priority buffer and FX scratch ends at $D000.
; Slots 121..123 follow the 20*6 view slots and precede show.obj.
.ifndef PALETTE_TEST
.segment "BANKRAM01"
.endif
patterns:
    ; Short and wide stippled contact shadows, 8x8 and 16x8.
    .byte 8,24
    .byte $08,$08,$08,$00,$00,$80,$80,$80

    .byte 24,40
    .byte $00,$08,$08,$08,$08,$08,$08,$00
    .byte $08,$08,$08,$08,$08,$08,$08,$08
    .byte $00,$80,$80,$80,$80,$80,$80,$00

    ; Mote, spark, leaf, ripple, star, rain, snow, magic.
    .byte 1,31
    .byte $0E

    .byte 5,27
    .byte $05,0,0,0,$45

    .byte 13,19
    .byte $04,$50,0,0,$05,$40,0,0,$04,$40,0,0,$04

    .byte 3,29
    .byte $04,$54,$40

    .byte 9,23
    .byte $0B,0,0,0,$BF,$B0,0,0,$0B

    .byte 9,23
    .byte $00,$90,0,0,$09,0,0,0,$90

    .byte 5,27
    .byte $FF,0,0,0,$0F

    .byte 9,23
    .byte $0D,0,0,0,$DF,$D0,0,0,$0D

    ; Second poses for rising embers, turning leaves and breaking ripples.
    .byte 9,23
    .byte $00,$50,0,0,$05,0,0,0,$40

    .byte 13,19
    .byte 0,$45,0,0,$05,$40,0,0,$04,$40,0,0,$04

    .byte 7,25
    .byte $40,0,$04,0,$04,$54,$40

    ; A 12-pixel contact patch centered in one 16 x 8 hardware sprite.
    .byte 16,48
    .byte 0,0,$08,$08,$08,$08,0,0
    .byte 0,$80,$80,$80,$80,$80,$80,0
patternsEnd:
.assert patternsEnd-patterns < 256, error, "packed sprites must fit X"

; Each record holds two counts followed by the nonblank prefix.
.ifdef PALETTE_TEST
.import _patterns
.macro patternByte
    sta (ptr2)
    inc ptr2
    bne :+
    inc ptr2+1
:
.endmacro
.else
.macro patternByte
    sta VERA_data0
.endmacro
.endif
installSprites:
    address $CE00
.ifdef PALETTE_TEST
    lda #<_patterns
    sta ptr2
    lda #>_patterns
    sta ptr2+1
.endif
    ldx #0
@record:
    ldy patterns,x
    lda patterns+1,x
    pha
    inx
    inx
@literal:
    lda patterns,x
    patternByte
    inx
    dey
    bne @literal
    ply
    lda #0
@pad:
    patternByte
    dey
    bne @pad
    cpx #(patternsEnd-patterns)
    bne @record
    rts
.ifndef PALETTE_TEST
.segment "BANKRAM0F"
.endif
.macro spriteByte
.ifdef PALETTE_TEST
    jsr recordSprite
.else
    sta VERA_data0
.endif
.endmacro
.ifdef PALETTE_TEST
.import _attrs
recordSprite:
    phx
    ldx VERA_addr_low
    sta _attrs-$C8,x
    inc VERA_addr_low
    plx
    rts
.endif
hideSprites:
    address $1FFCE
    lda #0
    spriteByte
    address $1FFD6
    lda #0
    spriteByte
    address $1FFDE
    lda #0
    spriteByte
    rts

; The gap after the priority buffer and FX scratch ends at $D000.
; Slots 121..123 follow the 20*6 view slots and precede show.obj.
patterns:
    ; Short and wide stippled contact shadows, 8x8 and 16x8.
    .byte $08,$08,$08,$00,$00,$80,$80,$80
    .res 24,0
    .byte $00,$08,$08,$08,$08,$08,$08,$00
    .byte $08,$08,$08,$08,$08,$08,$08,$08
    .byte $00,$80,$80,$80,$80,$80,$80,$00
    .res 40,0
    ; Mote, spark, leaf, ripple, star, rain, snow, magic.
    .byte $0E
    .res 31,0
    .byte $0E,0,0,0,$CE
    .res 27,0
    .byte $0A,$20,0,0,$A2
    .res 27,0
    .byte $0B,$FB,$B0
    .res 29,0
    .byte $0B,0,0,0,$BF,$B0,0,0,$0B
    .res 23,0
    .byte $00,$90,0,0,$09,0,0,0,$90
    .res 23,0
    .byte $FF,0,0,0,$0F
    .res 27,0
    .byte $0D,0,0,0,$DF,$D0,0,0,$0D
    .res 23,0
    ; Second poses for rising embers, turning leaves and breaking ripples.
    .byte $00,$E0,0,0,$0E,0,0,0,$C0
    .res 23,0
    .byte $02,0,0,0,$0A,$20,0,0,$02
    .res 23,0
    .byte $B0,0,$0B,0,$0B,$FB,$B0
    .res 25,0
patternsEnd:
.assert patternsEnd-patterns = 14*32, error, "sprite stride"
.assert patternsEnd-patterns < $200, error, "sprite data reaches $D000"
installSprites:
    address $CE00
    ldx #0
:   lda patterns,x
    sta VERA_data0
    inx
    bne :-
:   lda patterns+256,x
    sta VERA_data0
    inx
    cpx #(patternsEnd-patterns-256)
    bne :-
    rts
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

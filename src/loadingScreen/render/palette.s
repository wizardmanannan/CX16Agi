; Colours 0-15 at full brightness, from a picture's palette in the loader's
; table. The game's graphics share this bank, and the first palette is the 16
; AGI colours they start with, so this table also gives the game its colours.

.segment "BANKRAM06"

; void b6WriteLoadingPalette(byte picture)
; Leaves VERA's port 0 at colour 16, stepping by one.
_b6WriteLoadingPalette:
    asl                         ; 32 bytes a palette.
    asl
    asl
    asl
    asl
    tax
    php
    sei
    jsr seekLoadingPalette      ; Shared with transitions/dismiss.s.
    ldy #32
@color:
    lda _b6LoadingScreenPalettes,x
    sta $9F23
    inx
    dey
    bne @color
    plp
    rts

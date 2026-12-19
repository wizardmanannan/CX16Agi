.macro readPixel
.ifdef PALETTE_TEST
    lda (ptr2)
.else
    lda VERA_data0
.endif
.endmacro
.macro writePixel
.ifdef PALETTE_TEST
    sta (ptr2)
    inc ptr2
    bne :+
    inc ptr2+1
:
.else
    sta VERA_data1
.endif
    inx
    cpx #160
.endmacro

; Keep the low nibble as the original AGI pixel. Only the left half of
; a diagonal step changes. Restore byte pairs before AGI overlay fills.
_bFBeforeOverlay:
    enterScene
    jsr restoreBitmap
    plp
    rts
restoreBitmap:
    lda hasDetail
    beq @done
    stz hasDetail
    jsr savePort
    jsr hideSprites
    jsr detail
    jsr restorePort
@done:
    rts

.export _bFAfterOverlay
; Re-sample the composite picture without restarting its fade or animation.
_bFAfterOverlay:
    enterScene
    lda effect
    beq @done
    jsr savePort
    jsr analyse
    jsr light
    jsr setMaterial
    jsr findAnchors
    lda #1
    sta hasDetail
    jsr detail
    jsr restorePort
@done:
    plp
    rts

original: .byte 0
above: .res 160
left: .byte 0
rows: .byte 0
detail:
.ifdef PALETTE_TEST
    .import _bitmap
    .importzp ptr2
    lda #<_bitmap
    sta ptr2
    lda #>_bitmap
    sta ptr2+1
.endif
    lda #1
    sta VERA_ctrl
    lda VERA_addr_bank
    pha
    lda VERA_addr_high
    pha
    lda VERA_addr_low
    pha
    address $1680
    stz VERA_ctrl
    address $1680
    inc busy
    lda #168
    sta rows
@row:
    ldx #0
    lda hasDetail
    bne @apply
@undo:
    readPixel
    and #15
    sta left
    asl
    asl
    asl
    asl
    ora left
    writePixel
    bne @undo
    jmp @nextRow
@apply:
    stz left
@pixel:
    readPixel
    cmp left
    bne @boundary
    sta above,x
    writePixel
    bne @pixel
    jmp @nextRow
@boundary:
    ldy left
    beq @plain
    cmp #0
    beq @plain
    ldy rows
    cpy #168
    beq @plain
    sta original
    ldy above,x
    cpy left
    bne @ramp
    ; A long overhang is a horizontal edge, not a diagonal.
    cpx #159
    beq @reload
    cmp above+1,x
    beq @extend
    ldy above+1,x
    beq @extend
    bra @reload
@ramp:
    jsr dither
    beq @reload
    lda original
    bra @extend
@reload:
    lda original
    bra @plain
@extend:
    ; Extend the upper-left color by a physical half pixel.
    sta above,x
    tay
    lda left
    and #$F0
    sta left
    tya
    and #15
    ora left
    sty left
    bra @out
@plain:
    sta above,x
    sta left
@out:
    writePixel
    beq @nextRow
    jmp @pixel
@nextRow:
    dec rows
    beq @finish
    lda rows
    and #3
    bne @continue
    lda masked
    bne @continue
    ; Give pending sound/input IRQs a window every four rows. Both
    ; channels advance one byte per pixel, so resume at the same address.
    lda VERA_addr_low
    pha
    lda VERA_addr_high
    pha
    cli
    nop
    sei
    pla
    tay
    pla
    tax
    lda #1
    sta VERA_ctrl
    lda #$10
    sta VERA_addr_bank
    sty VERA_addr_high
    stx VERA_addr_low
    stz VERA_ctrl
    sta VERA_addr_bank
    sty VERA_addr_high
    stx VERA_addr_low
@continue:
    jmp @row
@finish:
    stz busy
    lda #1
    sta VERA_ctrl
    pla
    sta VERA_addr_low
    pla
    sta VERA_addr_high
    pla
    sta VERA_addr_bank
    stz VERA_ctrl
    rts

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
    jsr findAnchors
    jsr light
    lda #1
    sta hasDetail
    jsr detail
    jsr restorePort
@done:
    plp
    rts

detail:
    inc busy
    lda hasDetail
    ldy masked
    jsr runDetail
    stz busy
    rts

; Switch once per streamed bitmap. IRQs restore the bank on return.
.ifndef PALETTE_TEST
.segment "CODE"
runDetail:
    ldx #14
    stx RAM_BANK
    jsr raster
    ldx #15
    stx RAM_BANK
    rts
.segment "BANKRAM0E"
.else
runDetail = raster
.endif
.include "sceneEdge.s"
.include "sceneDither.s"
applyDetail: .byte 0
irqMasked: .byte 0
original: .byte 0
lineA: .res 160
lineB: .res 160
pairIndex: .byte 0
previous: .byte 0
rows: .byte 0
raster:
    cmp #2
    bcc :+
    beq @type
    cmp #3
    beq @sprites
    cmp #7
    bcc @scan
    beq @accent
    jmp mirrorLight
@accent:
    jmp lookupAccent
@scan:
    jmp scanMaterial
@sprites:
    jmp installSprites
@type:
    jmp typography
:   sta applyDetail
    sty irqMasked
.ifdef PALETTE_TEST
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
    lda #168
    sta rows
@row:
    ldx #0
    lda applyDetail
    bne @apply
@undo:
    readPixel
    and #15
    sta previous
    asl
    asl
    asl
    asl
    ora previous
    writePixel
    bne @undo
    jmp @nextRow
@apply:
    lda rows
    lsr
    bcs @odd
    jsr evenLine
    bra @nextRow
@odd:
    jsr oddLine
@nextRow:
    dec rows
    beq @finish
    lda rows
    and #3
    bne @continue
    lda irqMasked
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
; Assemble two row directions to keep indexed loads and stores in the
; pixel loop. The entire previous line stays intact for both slopes.
.macro detailLine above, currentLine
.scope
@apply:
    stz previous
@pixel:
    readPixel
    cmp previous
    bne @boundary
    sta currentLine,x
    writePixel
    bne @pixel
    rts
@boundary:
    ldy previous
    beq @plain
    cmp #0
    beq @plain
    ldy rows
    cpy #168
    beq @plain
    sta original
    jsr edgeDecision
    beq @reload
    lda original
    bra @extend
@reload:
    lda original
    bra @plain
@extend:
    ; Extend the previous color by a physical half pixel.
    sta currentLine,x
    tay
    lda previous
    and #$F0
    sta previous
    tya
    and #15
    ora previous
    sty previous
    bra @out
@plain:
    sta currentLine,x
    sta previous
@out:
    writePixel
    bne @pixel
    rts

    edgeFilter above, currentLine
    ditherFilter above, currentLine
.endscope
.endmacro
evenLine:
    detailLine lineB, lineA
oddLine:
    detailLine lineA, lineB
.ifndef PALETTE_TEST
.segment "BANKRAM0F"
.endif

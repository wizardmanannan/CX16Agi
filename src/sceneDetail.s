.macro readPixel
.ifdef PALETTE_TEST
    lda (ptr2)
.else
    lda VERA_data0
.endif
.endmacro
.macro storePixel
.ifdef PALETTE_TEST
    sta (ptr2)
    inc ptr2
    bne :+
    inc ptr2+1
:
.else
    sta VERA_data1
.endif
.endmacro
.macro writePixel
    storePixel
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
; The anchor result has been consumed. Reuse cc65's caller-clobbered
; pointer only within a row, never across an interrupt window.
previous = ptr1
original = ptr1+1
pairIndex: .byte 0
; Restore both halves from the source nibble in one indexed load.
restorePair:
.repeat 256, pair
    .byte (pair & 15) * 17
.endrepeat
rows: .byte 0
; Regrading can retain an earlier half pixel. Accumulate until restored.
.ifndef PALETTE_TEST
.pushseg
.segment "SCENE_BSS"       ; bInitBankedRamInit clears the bank before loading code
.endif
dirtyRows: .res 168
lineA: .res 160
lineB: .res 160
.ifndef PALETTE_TEST
.popseg
.endif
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
    ldx rows
    lda applyDetail
    beq @restore
    ldx #0
    jmp @apply
@restore:
    lda dirtyRows-1,x
    bne @changed
    ; Skip both VERA streams without reading or writing clean pixels.
    clc
.ifdef PALETTE_TEST
    lda ptr2
    adc #160
    sta ptr2
    bcc :+
    inc ptr2+1
:
.else
    lda VERA_addr_low
    adc #160
    tax
    lda VERA_addr_high
    adc #0
    tay
    jsr @position
.endif
    jmp @nextRow
@changed:
    stz dirtyRows-1,x
    ldx #20
@undo:
    .repeat 8
        readPixel
        tay
        lda restorePair,y
        storePixel
    .endrepeat
    dex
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
    jsr @position
@continue:
    jmp @row
@position:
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
    rts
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
    ; Any boundary can restart a batch. Never prefetch past column 159.
    cpx #157
    bcs @tail
    .repeat 4
        readPixel
        cmp previous
        bne @boundary
        sta currentLine,x
        storePixel
        inx
    .endrepeat
    cpx #160
    bne @pixel
    rts
@tail:
    readPixel
    cmp previous
    bne @boundary
    sta currentLine,x
    writePixel
    bne @tail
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
    ldy rows
    sta dirtyRows-1,y       ; @boundary excluded zero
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
    beq :+
    jmp @pixel
:   rts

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

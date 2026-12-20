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
    ldx #1
    stx RAM_BANK
    jsr raster
    ldx #15
    stx RAM_BANK
    rts
.segment "BANKRAM01"
.else
runDetail = raster
.endif
applyDetail: .byte 0
irqMasked: .byte 0
; The anchor result has been consumed. Reuse cc65's caller-clobbered
; pointer only within a row, never across an interrupt window.
previous = ptr1
original = ptr1+1
pairIndex = ptr3
; Restore both halves from the source nibble in one indexed load.
restorePair:
.repeat 256, pair
    .byte (pair & 15) * 17
.endrepeat
rows: .byte 0
rowBits: .byte 1,2,4,8,16,32,64,128
lastEnd = ptr3+1
; Row 1 is the bottom. Return byte index in Y and bit in A.
rowBit:
    lda rows
    dec
    pha
    lsr
    lsr
    lsr
    tay
    pla
    and #7
    tax
    lda rowBits,x
    rts
; Regrading can retain an earlier half pixel. Accumulate until restored.
.ifndef PALETTE_TEST
.pushseg
.segment "SCENE_BSS"       ; bInitBankedRamInit clears the bank before loading code
.endif
dirtyRows: .res 21
window: .res 5
rule: .res 1
.assert * - dirtyRows <= 488 / 2, error, "Raster scratch exceeded half the old row storage"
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
    lda applyDetail
    beq @row
    ; Start at the foot of the picture. The row above is still original.
    lda #1
    sta rows
.ifdef PALETTE_TEST
    lda #<(_bitmap+167*160)
    sta ptr2
    lda #>(_bitmap+167*160)
    sta ptr2+1
.else
    address ($1680+167*160)
.endif
@row:
    lda applyDetail
    beq @restore
    jmp @apply
@restore:
    ; Consume each group from the high bit down, clearing it as we go.
    lda rows
    dec
    lsr
    lsr
    lsr
    tax
    ; Jump over a clean IRQ interval without seeking three extra times.
    lda rows
    and #3
    bne @single
    lda dirtyRows,x
    bne @single
    lda rows
    sec
    sbc #3
    sta rows
    clc
.ifdef PALETTE_TEST
    lda ptr2
    adc #<640
    sta ptr2
    lda ptr2+1
    adc #>640
    sta ptr2+1
.else
    lda VERA_addr_low
    adc #<640
    tax
    lda VERA_addr_high
    adc #>640
    tay
    jsr @position
.endif
    jmp @nextRow
@single:
    asl dirtyRows,x
    bcs @changed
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
.ifdef PALETTE_TEST
    sec
    lda ptr2
    sbc #165
    sta ptr4
    lda ptr2+1
    sbc #0
    sta ptr4+1
.endif
    jsr detailLine
    inc rows
    lda rows
    cmp #168
    beq @finish              ; no predecessors on the top line
.ifdef PALETTE_TEST
    clc
    lda ptr4
    adc #5
    sta ptr2
    lda ptr4+1
    adc #0
    sta ptr2+1
.else
    sec
    lda VERA_addr_low
    sbc #<320
    tax
    lda VERA_addr_high
    sbc #>320
    sta VERA_addr_high
    stx VERA_addr_low
.endif
    bra @irq
@nextRow:
    dec rows
    beq @finish
@irq:
    lda rows
    and #3
    bne @continue
    lda irqMasked
    bne @continue
    ; Give pending sound/input IRQs a window every four rows. DATA0
    ; is the read cursor. DATA1 is repositioned for each detail write.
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
; DATA0 scans each row. DATA1 reads neighbors and writes changed pixels.
detailLine:
    stz previous
    stz lastEnd
    ldy #0
@run:
    .repeat 8
.ifdef PALETTE_TEST
        lda (ptr2),y
.else
        lda VERA_data0
.endif
        cmp previous
        bne @boundary
        iny
    .endrepeat
@resume:
    cpy #153
    bcc @run
    cpy #160
    beq @done
@tail:
.ifdef PALETTE_TEST
    lda (ptr2),y
.else
    lda VERA_data0
.endif
    cmp previous
    bne @boundary
    iny
    cpy #160
    bne @tail
@done:
    rts
@boundary:
    sta original
    beq @plain
    lda previous
    beq @plain
    and #$F0
    sta pairIndex
    lda original
    and #15
    ora pairIndex
    tax
    lda edgeRules,x
    beq @plain
    cpy #159
    beq @plain
    stx pairIndex
    phy
    jsr edgeDecision
    beq @next
.ifdef PALETTE_TEST
    ply
    phy
    lda pairIndex
    sta (ptr2),y
.else
    ; DATA0 already points one byte past the candidate.
    lda VERA_addr_low
    sec
    sbc #1
    tax
    lda VERA_addr_high
    sbc #0
    inc VERA_ctrl
    sta VERA_addr_high
    stx VERA_addr_low
    stz VERA_ctrl
    lda pairIndex
    sta VERA_data1
.endif
    jsr rowBit
    ora dirtyRows,y
    sta dirtyRows,y
@next:
    ply
@plain:
    lda original
    sta previous
    iny
    sty lastEnd
    jmp @resume

; The common path needs only x-2, x-1 and x. DATA1 then points
; at the first right neighbor. Long rightward slopes seek back once.
.macro seekAbove offset
.ifdef PALETTE_TEST
    txa
    clc
    adc #(5+offset)
    tay
.else
    lda VERA_addr_low
    sec
    sbc #(161-offset)
    tay
    lda VERA_addr_high
    sbc #0
    inc VERA_ctrl
    sta VERA_addr_high
    sty VERA_addr_low
    stz VERA_ctrl
.endif
.endmacro
.macro nextTap
.ifdef PALETTE_TEST
    lda (ptr4),y
    iny
.else
    lda VERA_data1
.endif
.endmacro
above = window+5
farLeft:
    seekAbove -5
    .repeat 3, i
        nextTap
        sta window+i
    .endrepeat
    rts

edgeDecision:
    sta rule
    tya
    tax
    seekAbove -2
    nextTap
    sta above-2
    nextTap
    sta above-1
    nextTap
.include "Diagonals.s"
.include "Dither.s"
.ifndef PALETTE_TEST
.segment "BANKRAM0F"
.endif

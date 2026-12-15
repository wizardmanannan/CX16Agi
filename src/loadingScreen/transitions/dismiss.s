.ifndef GOLDEN_RAM_WORK_AREA
    .include "goldenRamWorkArea.s"
.endif

.segment "BANKRAM3F"

; The interpreter and restore finish resource staging before dismissal, and
; startup failure bypasses the fade. Until the last frame the loader owns the
; display, and the R49 IRQ chain uses separate audio and sprite scratch.
dismissColors = GOLDEN_RAM_WORK_AREA
dismissLevel = dismissColors + 32
.assert dismissLevel <= GOLDEN_RAM_WORK_AREA_END, error, "loading fade scratch exceeds work area"

; Main-line only. Freeze what is on screen, even halfway through an intro.
fadeLoadingDisplay:
    php
    sei
    stz _b6LoadingIntroLeft      ; Stop the IRQ without drawing the intro's final frame.
    jsr _b6VeraStopLoadingFrame
    jsr _b6VeraHideLoadingMarker
    jsr seekLoadingPalette
    ldx #0
@snapshot:
    lda $9F23                   ; Includes a live water glint or partial palette fade.
    sta dismissColors,x
    inx
    cpx #32
    bne @snapshot
    plp
    stz dismissLevel
@frame:
    php
    jsr waitForFadeBlank
    jsr seekLoadingPalette
    bit dismissLevel
    bvs @black
    ldy #0
@color:
    lda dismissColors,y
    and #$0F
    ora dismissLevel
    tax
    lda dismissScale,x
    sta @combine + 1
    lda dismissColors,y
    .repeat 4
    lsr
    .endrepeat
    ora dismissLevel
    tax
    lda dismissScale,x
    .repeat 4
    asl
    .endrepeat
@combine:
    ora #0
    sta $9F23
    iny
    lda dismissColors,y         ; Red occupies the low nibble on its own.
    and #$0F
    ora dismissLevel
    tax
    lda dismissScale,x
    sta $9F23
    iny
    cpy #32
    bne @color
    plp
    lda dismissLevel
    clc
    adc #16
    sta dismissLevel
    bra @frame

@black:
    ldy #32                     ; The fifth frame has zero brightness.
@clear:
    stz $9F23
    dey
    bne @clear
    plp

    ; Give black a full frame. Hide the loader before restoring AGI colours.
    php
    jsr waitForFadeBlank
    stz $9F25
    lda #$01
    sta $9F29
    lda #2                      ; Restore the full window behind the blank display.
    sta $9F25
    stz $9F29
    lda #160
    sta $9F2A
    lda #240
    sta $9F2C
    lda #0
    jsr _b6WriteLoadingPalette
    lda #$01                    ; Keep the output blank throughout tilemap cleanup.
    plp
    rts

; Leave the current blanking interval, then enter the next one. VERA exposes
; scanline bit 8 in IEN and the low byte in IRQLINE. Return with IRQs masked
; and enough blanking time left for the transfer.
waitForFadeBlank:
@leave:
    bit $9F26
    bvc @enter
    lda $9F28
    cmp #224
    bcs @leave
@enter:
    bit $9F26
    bvc @enter
    lda $9F28
    cmp #224
    bcc @enter
    cmp #248
    bcs @enter
    php
    sei
    ; An IRQ may have used the rest of the blank before we masked it.
    bit $9F26
    bvc @late
    lda $9F28
    cmp #224
    bcc @late
    cmp #248
    bcs @late
    pla
    rts
@late:
    plp
    bra @enter

; Shared with render/palette.s. Select port 0, stride one, at palette byte $1FA00.
seekLoadingPalette:
    stz $9F25
    stz $9F20
    lda #$FA
    sta $9F21
    lda #$11
    sta $9F22
    rts

dismissScale:
.repeat 4, step
    .repeat 16, channel
        .byte ((12 - 3 * step) * channel + 8) / 16
    .endrepeat
.endrepeat
dismissScaleEnd:

; Advance the loader once per VSYNC, preserving VERA for the interrupted code.
; Boot hooks the KERNAL IRQ until the game takes over frame dispatch.

; Zero from load, not from BSS clearing: teardown reads them even if no intro ran.
.segment "DATA"
kernalIrq: .word 0              ; The hooked vector; high byte 0 when unhooked.
_b6LoadingIntroLeft: .byte 0    ; Intro steps still to show; 0 once it is over.
WATER_INTERVAL = 12             ; Idle frames per water highlight change.
waterTicks: .byte $FF           ; Shared by water and bell. Negative disables both.

.segment "CODE"

.include "loadingScreen/backgrounds/shootingStar.s"

_b6LoadingFrame:
    ; The bell swings even when the fill is stationary or easing.
    lda waterTicks
    bmi @checkBar
    dec waterTicks
@checkBar:
    lda starTicks
    beq @progress
    lda _b6LoadingIntroLeft
    bne @work
    dec starTicks
    lda starTicks
    and #3
    beq @work
@progress:
    lda waterTicks
    beq @work
    lda barStep
    cmp #BAR_STEPS
    bcc @work
    lda _b6LoadingIntroLeft
    bne @work
    rts
@work:
    ; The interrupted code may be mid-transfer: hand VERA back as it was.
    lda $9F25
    pha
    stz $9F25
    lda $9F20
    pha
    lda $9F21
    pha
    lda $9F22
    pha
    lda _b6LoadingIntroLeft
    beq @sky
    jsr introStep
    bra @bar
@sky:
    lda starTicks
    beq @bar
    and #3
    bne @bar
    jsr shootingStar
@bar:
    lda waterTicks
    bne @move
    lda loadingPicture
    cmp #WINTER
    bne @water
    lda #4
    sta waterTicks
    lda winterPhase
    and #7
    inc
    sta winterPhase
    jsr drawWinterMarker
@move:
    ldx barStep
    cpx #BAR_STEPS
    bcc @ease
    bra @restore
@water:
    ldx #WATER_INTERVAL
    stx waterTicks
    lda #$12                    ; Colour 9, low byte. Keep VERA on that byte for the write.
    sta $9F20
    lda #$FA
    sta $9F21
    lda #$01
    sta $9F22
    lda $9F23
    eor #$21                    ; Alternate two nearby shades of reflected light.
    sta $9F23
    bra @move
.include "loadingScreen/progress/ease.s"
@restore:
    pla
    sta $9F22
    pla
    sta $9F21
    pla
    sta $9F20
    pla
    sta $9F25
    rts

; The KERNAL's interrupt while the loader runs before the game's own handler.
loadingIrq:
    lda $9F27
    lsr                         ; VSYNC
    bcc @chain
    jsr _b6LoadingFrame
@chain:
    jmp (kernalIrq)

; void b6VeraStopLoadingFrame(void): give the KERNAL its interrupt back.
; void b6VeraFinishLoadingIntro(void): show full colour now.
; The fade's code is in the startup image, so it must finish before that goes.
_b6VeraStopLoadingFrame:
    php
    sei
    lda kernalIrq+1
    beq finishLoadingFade
    sta IRQVec+1
    lda kernalIrq
    sta IRQVec
    stz kernalIrq+1
    bra finishLoadingFade
_b6VeraFinishLoadingIntro:
    php
    sei
finishLoadingFade:
    lda _b6LoadingIntroLeft
    beq @done
    stz _b6LoadingIntroLeft         ; Every effect restores the plain picture at step zero.
    jsr drawIntroStep
@done:
    plp
    rts


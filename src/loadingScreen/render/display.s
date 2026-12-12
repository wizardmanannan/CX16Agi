; The loader's display: on, off, and its progress.

LOADER_LAYER_CONFIG = $10       ; 64x32 map, 1bpp tiles.
LOADER_TILEBASE = $64           ; 8x8 tiles at $C800: IDs 128-143 are at $CC00.
TEXT_LAYER_CONFIG = $11         ; The game's text: the same map, 2bpp tiles.
TEXT_TILEBASE = $68             ; $D000.
TEXT_MAPBASE = $6D              ; $DA00, shared by both.
KEY_ESCAPE = $1B
PALETTE_BANK = 6                ; loadingScreen/render/palette.s is in bank 6.

.global _b6SetAndWaitForIrqState, _exit
.global _b6LoadingScreenReset, _b6LoadingScreenBegin, _b6LoadingScreenUpdateProgress
.global _loadingScreenInputBlocked, _loadingScreenDisplayed

.segment "CODE"

; Point layer 1 at the loader's tiles, unscrolled, on a 320x240 display.
loaderLayer:
    lda #$40
    sta $9F2A                   ; DC_HSCALE
    sta $9F2B                   ; DC_VSCALE
    lda #LOADER_LAYER_CONFIG
    sta $9F34
    lda #TEXT_MAPBASE
    sta $9F35
    lda #LOADER_TILEBASE
    sta $9F36
    stz $9F37                   ; No scroll.
    stz $9F38
    stz $9F39
    stz $9F3A
    rts

; void b6VeraDrawLoadingScreen(boolean preserveBackground)
; In a running game the old picture stays up, text layer off, while the
; loader's is drawn behind it. At boot there is nothing to keep, and the
; switch waits for vertical blank.
_b6VeraDrawLoadingScreen:
    ldx #$FF
    stx waterTicks              ; The old scene can still have a frame interrupt.
    pha
    tax
    beq @upload
    php
    sei
    stz $9F25
    lda #$11                    ; Layer 0 only.
    sta $9F29
    jsr loaderLayer
    plp
@upload:
    jsr _b6VeraUploadLoadingArtwork
    jsr startLoadingBar
    pla
    beq showBootLoader
; Nonzero presents a room loader, zero restores the AGI palette on dismissal.
selectGameDisplay:
    ldx RAM_BANK
    phx
    ldx #PALETTE_BANK
    stx RAM_BANK
    jsr selectBankedDisplay
    plx
    stx RAM_BANK
    rts
showBootLoader:
    php
    sei
    stz $9F25
@blank:                         ; Line 480 or later: bit 8 set, low byte from 224.
    bit $9F26
    bvc @blank
    lda $9F28
    cmp #224
    bcc @blank
    jsr loaderLayer
@show:
    lda #$21                    ; Layer 1 only; the marker adds the sprites.
    sta $9F29
loaderShown:
    ldx loadingPicture
    beq @ready
    cpx #3                      ; Pictures 1 and 2 reserve colour 9 for water.
    bcs @ready
    ldx #WATER_INTERVAL
    stx waterTicks
@ready:
    plp
    jmp _b6VeraShowLoadingMarker

.segment "BANKRAM06"
selectBankedDisplay:
    tax
    bne showGameLoader
    jmp fadeLoadingDisplay
showGameLoader:
    lda #0                      ; Drain the game's queued display work first.
    jsr _b6SetAndWaitForIrqState
    php
    sei
    stz $9F25
    jsr beginGameIntro
    lda #$21                    ; Layer 1 only before changing the palette.
    sta $9F29
    lda loadingPicture
    jsr _b6WriteLoadingPalette
    jmp loaderShown

.segment "CODE"
; void b6VeraHideLoadingScreen(void)
; A failed startup comes through here too, so the KERNAL gets its interrupt
; and full colour back first.
_b6VeraHideLoadingScreen:
    lda _loadingScreenDisplayed ; A failed startup clears it first: bank 6 may not be loaded.
    beq @failure
    dec a                       ; TRUE to zero selects the banked fade.
    jsr selectGameDisplay       ; Returns $01. Only the presentation IRQ reveals the room.
    bra @hide
@failure:
    jsr _b6VeraStopLoadingFrame
    jsr _b6VeraHideLoadingMarker
    lda #$51                    ; Early startup failure may have no graphics bank.
@hide:
    php
    sei
    stz $9F25
    sta $9F29
    stz $9F20
    lda #$CC
    sta $9F21
    lda #$10
    sta $9F22
    ldx #(16 * 8 + 64 + 7 * 8 + 32) / 2 ; Picture, marker, bar edges and hint.
@clear:
    stz $9F23
    stz $9F23
    dex
    bne @clear
    lda loadingPicture
    cmp #WINTER
    bne @done
    lda #$20                    ; $CD20..$CF9F, before the game's font.
    sta $9F20
    ldx #128
@frames:
    .repeat 5
    stz $9F23
    .endrepeat
    dex
    bne @frames
    ldx #32
:
    stz $9F23
    dex
    bne :-
@done:
    plp
    rts

; void b6VeraPrepareTextLayer(void): layer 1 back to the game's text.
_b6VeraPrepareTextLayer:
    php
    sei
    stz $9F25
    lda #TEXT_LAYER_CONFIG
    sta $9F34
    lda #TEXT_MAPBASE
    sta $9F35
    lda #TEXT_TILEBASE
    sta $9F36
    stz $9F37
    stz $9F38
    lda #$FC                    ; The game's text sits four lines down.
    sta $9F39
    stz $9F3A
    plp
    rts

; Boot only: these run before the startup image is reused.
.segment "RAMINIT"

; void b6VeraBootstrapStart(void): the first loader, before any bank is loaded.
_b6VeraBootstrapStart:
    jsr _b6LoadingScreenReset
    lda #1
    jsr _b6LoadingScreenBegin
    tax
    beq bootDone
    jsr _b6VeraClearSprites
    ; The picture is brought in by the intro, which owns the display from here.
    jsr _bInitStartLoadingIntro
    lda #0
    jmp _b6VeraDrawLoadingScreen

; void b6VeraBootstrapProgress(byte progress)
_b6VeraBootstrapProgress:
    pha
    jsr _b6VeraPollLoadingQuit
    pla
    pha
    jsr _b6LoadingScreenUpdateProgress
    tax
    pla
    cpx #0
    beq bootDone
    jmp _b6VeraUpdateLoadingScreenProgress
bootDone:
    rts

.segment "CODE"

; void b6VeraUpdateLoadingScreenProgress(byte progress)
; The bar is 200 pixels, two for each percent. It eases there over the next
; frames; see b6LoadingFrame.
_b6VeraUpdateLoadingScreenProgress:
    cmp #101
    bcc @filled
    lda #100
@filled:
    asl
    jmp _b6VeraMoveLoadingBar

; void b6VeraPollLoadingQuit(void): Escape leaves a loader that blocks input.
_b6VeraPollLoadingQuit:
    lda _loadingScreenInputBlocked
    beq @done
@key:
    jsr GETIN
    cmp #KEY_ESCAPE
    beq @quit
    tax
    bne @key
@done:
    rts
@quit:
    jsr _b6VeraStopLoadingFrame
    lda #0
    tax
    jmp _exit

; The loader's display: on, off, and its progress.

LOADER_LAYER_CONFIG = $10       ; 64x32 map, 1bpp tiles.
LOADER_TILEBASE = $64           ; 8x8 tiles at $C800: IDs 128-143 are at $CC00.
TEXT_LAYER_CONFIG = $11         ; The game's text: the same map, 2bpp tiles.
TEXT_TILEBASE = $68             ; $D000.
TEXT_MAPBASE = $6D              ; $DA00, shared by both.
KEY_ESCAPE = $1B

.global _exit, _loadingScreenInputBlocked

.segment "BANKRAM3F"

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

; Draw behind the game layer, then reveal the prepared map.
_b6VeraDrawLoadingScreen:
    php
    sei
    stz $9F25
    lda #$11                    ; Layer 0 only.
    sta $9F29
    jsr loaderLayer
    plp
    jsr _b6VeraUploadLoadingArtwork
    jsr startLoadingBar
    php
    sei
    stz $9F25
    jsr beginGameIntro
    lda #$21
    sta $9F29
    lda loadingPicture
    jsr _b6WriteLoadingPalette
    ldx loadingPicture
    beq @ready
    cpx #3                      ; Pictures 1 and 2 reserve colour 9 for water.
    bcs @ready
    ldx #WATER_INTERVAL
    stx waterTicks
@ready:
    plp
    jmp _b6VeraShowLoadingMarker

_b6VeraHideLoadingScreen:
    jsr fadeLoadingDisplay      ; Leave the output blank until the first game frame.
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
.pushseg
.segment "CODE"                 ; Also used after the overlay has been released.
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
.popseg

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

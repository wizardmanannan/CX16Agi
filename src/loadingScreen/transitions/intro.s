; The intro: one of four effects brings the picture in. Each takes the display
; from a first state to the plain picture in 16 steps, one per frame, along the
; smoothstep curve; tools/LoadingScreen/scenes.c writes their tables.
;   0 fade     the colours rise from black (at boot only: it owns the palette)
;   1 wipe     the picture is unrolled from the top
;   2 expand   the picture opens outwards from its middle column
;   3 shimmer  the mixed tiles are noise until the last frame locks them

INTRO_STEPS = 16

.segment "DATA"
introEffect: .byte 0            ; The effect, doubled to index its step routine.
introSeed: .byte $A5            ; The shimmer's noise; never zero.

.segment "BANKRAM06"
; Begin one of the display effects on a loader drawn in a running game.
; Call with interrupts masked.
beginGameIntro:
    jsr ENTROPY_GET
.export beginGameIntroForByte
beginGameIntroForByte:
    ldx #1                      ; 86 bytes pick wipe, 85 each expand and shimmer.
    cmp #86
    bcc @picked
    inx
    cmp #171
@picked:
    txa
    adc #0                      ; Only 171..255 carry into effect 3.
    jmp _b6VeraBeginLoadingIntro

.segment "CODE"
; void b6VeraBeginLoadingIntro(byte effect)
; Put the display in the effect's first state. Call with interrupts masked.
_b6VeraBeginLoadingIntro:
    pha
    jsr _b6VeraFinishLoadingIntro ; One still running ends at the plain picture first.
    pla
    asl
    sta introEffect
    lda #INTRO_STEPS + 1
    sta _b6LoadingIntroLeft
    ; Fall through to show the first state.

; One step of the intro. The tables run from the finished display at index 0
; to the first state at index 16, so the steps left are the index.
introStep:
    dec _b6LoadingIntroLeft
drawIntroStep:
    ldy _b6LoadingIntroLeft
    ldx introEffect
    jmp (@effects,x)
@effects: .addr fadeStep, wipeStep, expandStep, shimmerStep

; The display window's bottom edge, in VERA's two-line units.
wipeStep:
    lda #2
    sta $9F25                   ; DCSEL 1: the window registers.
    lda _b6LoadingScreenWipe,y
    sta $9F2C                   ; DC_VSTOP
    stz $9F25
    rts

; The display window's left and right edges, in four-pixel units, each the
; same distance from column 80.
expandStep:
    lda #2
    sta $9F25
    lda #80
    sec
    sbc _b6LoadingScreenExpand,y
    sta $9F29                   ; DC_HSTART
    lda #80
    clc
    adc _b6LoadingScreenExpand,y
    sta $9F2A                   ; DC_HSTOP
    stz $9F25
    rts

; Noise in tiles 1 to 14, the ones that mix two colours, until the true
; patterns return on the last step.
shimmerStep:
    cpy #INTRO_STEPS
    beq @done                   ; The picture is drawn after this: no noise yet.
    tya
    beq @settle
    stz $9F25
    lda #$08
    sta $9F20
    lda #$CC
    sta $9F21
    lda #$10
    sta $9F22
    ldx #14 * 8
    lda introSeed               ; An 8-bit Galois LFSR, taps $B8.
@noise:
    lsr
    bcc @keep
    eor #$B8
@keep:
    sta $9F23
    dex
    bne @noise
    sta introSeed
    rts
@settle:
    lda RAM_BANK                ; The tile generator lives in bank 3F.
    pha
    lda #$3F
    sta RAM_BANK
    jsr generateLoadingTiles
    pla
    sta RAM_BANK
@done:
    rts

.segment "RAMINIT"

INTRO_EFFECTS = 4               ; A power of two: entropy picks one by mask.

; void bInitStartLoadingIntro(void)
; At boot: hook the frame interrupt and begin any of the intros, at random.
_bInitStartLoadingIntro:
    php
    sei
    lda kernalIrq+1
    bne @hooked                 ; Never chain the hook to itself.
    lda IRQVec
    sta kernalIrq
    lda IRQVec+1
    sta kernalIrq+1
    lda #<loadingIrq
    sta IRQVec
    lda #>loadingIrq
    sta IRQVec+1
@hooked:
    jsr chooseLoadingPicture    ; The fade reads the picture's palette: 32 bytes each.
    asl
    asl
    asl
    asl
    asl
    sta fadeFirst + 1
    adc #32                     ; Carry is clear: at most 8 pictures. 256 wraps to 0,
    sta fadeEnd + 1             ; where Y wraps too.
    jsr ENTROPY_GET
    and #INTRO_EFFECTS - 1
    pha
    beq @begin                  ; The fade starts from black by itself.
    stz introEffect             ; The others play at full colour, which is
    lda #1                      ; the fade's last step.
    sta _b6LoadingIntroLeft
    jsr introStep
@begin:
    pla
    jsr _b6VeraBeginLoadingIntro
    plp
    rts


; The 16 colours at this step's brightness. A colour is three 4-bit
; channels; each nibble v becomes (128 + v * c) >> 8 for this step's curve
; value c, which is exactly v at full brightness (c = 255). The 16 results are
; built once per step with one addition each, then every nibble is a lookup.
fadeStep:
    lda _b6LoadingScreenFadeCurve,y
    sta @add + 1
    stz introScale              ; Nibble 0 stays 0.
    lda #128                    ; Low byte of the running sum.
    clc
    ldx #$F1                    ; Nibbles 1-15, counting up to 0.
@scale:
@add:
    adc #0                      ; The curve value, patched in above.
    tay
    lda introScale - $F1,x      ; Carry advances the previous scaled nibble.
    adc #0                      ; At most 15, so carry is clear for the next sum.
    sta introScale - $F0,x
    tya
    inx
    bne @scale
    stz $9F25
    stz $9F20
    lda #$FA
    sta $9F21
    lda #$11
    sta $9F22
fadeFirst:
    ldy #0                      ; The picture's first colour byte, patched at boot.
fadeColor:
    lda _b6LoadingScreenFadePalettes,y   ; Green and blue.
    and #$0F
    tax
    lda introScale,x
    sta fadeCombine+1
    lda _b6LoadingScreenFadePalettes,y
    lsr
    lsr
    lsr
    lsr
    tax
    lda introScale,x
    asl
    asl
    asl
    asl
fadeCombine:
    ora #0
    sta $9F23
    iny
    ldx _b6LoadingScreenFadePalettes,y   ; Red: its high nibble is always 0.
    lda introScale,x
    sta $9F23
    iny
fadeEnd:
    cpy #32                     ; One past its last, patched with it.
    bne fadeColor
    rts

introScale: .res 16

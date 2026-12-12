; The progress bar and its marker sprite.

BAR_STEPS = 16                  ; Frames from one bar position to the next.

.segment "BSS"
barFrom: .res 1                 ; Filled pixels where the ease began.
barNow: .res 1                  ; Filled pixels currently drawn.
barCells: .res 1
barDelta: .res 1
barCurve: .res 1

.segment "DATA"
barStep: .byte BAR_STEPS        ; BAR_STEPS when the bar is at rest.

.segment "CODE"

BAR_ROW = 28
BAR_COLUMN = 8
BAR_ADDRESS = $DA00 + (BAR_ROW * 64 + BAR_COLUMN) * 2
MARKER_WIDTH = 16
SPRITE_0 = $1FC00                ; Sprite 0's attributes.

; Upload continues after the sprite at $CCC0. Tiles 152..158 light
; seven down to one column. Each mask repeats on all eight rows.
.segment "BANKRAM3F"
generateBarEdges:
    lda #$FE
@tile:
    ldy #4
@pair:
    sta $9F23
    sta $9F23
    dey
    bne @pair
    asl
    bne @tile
    rts

.segment "CODE"
.include "loadingScreen/progress/winter.s"

; The picture already contains the empty track.
.export startLoadingBar
startLoadingBar:
    php
    sei
    ldx #BAR_STEPS
    stx barStep
    stz barNow
    stz barCells
    stz $9F25
    lda loadingPicture
    cmp #WINTER
    bne :+
    jsr startWinterMarker
    plp
    rts
:
    ldx #<SPRITE_0
    stx $9F20
    ldx #>SPRITE_0
    stx $9F21
    ldx #(^SPRITE_0) | $10
    stx $9F22
    ldx #$64                 ; Image at $0CC80, 4bpp.
    stx $9F23
    ldx #$06
    stx $9F23
    ldx #BAR_COLUMN * 8 - MARKER_WIDTH
    stx $9F23
    stz $9F23
    ldx #BAR_ROW * 8
    stx $9F23
    stz $9F23
    ldx #$0C                 ; In front of both layers.
    stx $9F23
    ldx #$10                 ; 16x8, palette offset 0.
    stx $9F23
    plp
    rts

; void b6VeraDrawLoadingBar(byte filled)
; One eased frame moves the fill by a cell or two at most, inside the frame
; interrupt: write only the tiles that change. Their colours never do.
_b6VeraDrawLoadingBar:
    php
    sei
    stz $9F25
    cmp barNow
    beq showMarkerOnLoader      ; The fill and sword are already in position.
    sta barNow
    tay
    ; A loader's bar only grows: b6LoadingScreenUpdateProgress refuses a lower
    ; value, and startLoadingBar starts each loader from no cells.
    ldx barCells             ; First cell that can change.
    txa
    asl                      ; At most 50: no carry into the high byte.
    adc #<BAR_ADDRESS
    sta $9F20
    lda #>BAR_ADDRESS
    sta $9F21
    lda #$20                 ; Step 2: tile bytes only.
    sta $9F22
    tya
    lsr
    lsr
    lsr
    cmp barCells
    beq @edge
    sta barCells             ; One past the last solid cell.
    lda #$8F
@tile:
    sta $9F23
    inx
    cpx barCells
    bne @tile
@edge:
    tya
    and #7
    beq @marker              ; At 200, the next cell belongs to the picture.
    eor #$9F                 ; Width 1..7 selects tile 158..152.
    sta $9F23
@marker:
    lda loadingPicture
    cmp #WINTER
    bne :+
    jsr drawWinterMarker
    bra showMarkerOnLoader
:   ; Only the sword's x moves.
    tya
    clc
    adc #BAR_COLUMN * 8 - MARKER_WIDTH
    ldx #<(SPRITE_0 + 2)
    stx $9F20
    ldx #>(SPRITE_0 + 2)
    stx $9F21
    ldx #^(SPRITE_0 + 2)
    stx $9F22
    sta $9F23
    bra showMarkerOnLoader

; void b6VeraShowLoadingMarker(void)
; While the loader owns the display, show the sprite layer only if the game has
; no sprite of its own on it. The game's table is contiguous from slot 1, so
; slot 1's depth decides.
_b6VeraShowLoadingMarker:
    php
    sei
    stz $9F25
showMarkerOnLoader:
    lda $9F29
    and #$3F                 ; Bit 7 is VERA's current field, bit 6 the sprite layer.
    cmp #$21
    bne @done
    ldx #$0E
    stx $9F20
    ldx #$FC
    stx $9F21
    ldx #$01
    stx $9F22
    lda $9F23
    and #$0C
    beq @show
    lda #$21
    .byte $2C                ; BIT abs: skip the next load.
@show:
    lda #$61
    sta $9F29
@done:
    plp
    rts

; void b6VeraHideLoadingMarker(void)
; void b6VeraClearSprites(void)
; Switch off sprite 0, or at boot all 128 because VRAM starts undefined, and
; take the sprite layer back off the loader's display.
_b6VeraHideLoadingMarker:
    stz starTicks
    ldx #$FF                    ; A late frame must also leave the game palette alone.
    stx waterTicks
    ldx #BAR_STEPS           ; A late frame must leave the shared text map alone.
    stx barStep
    ldx #1
    .byte $2C                ; BIT abs: skip the next load.
_b6VeraClearSprites:
    ldx #128
    php
    sei
    stz $9F25
    lda #$06                 ; Depth byte of sprite 0, stepping 8 to the next.
    sta $9F20
    lda #$FC
    sta $9F21
    lda #$41
    sta $9F22
@sprite:
    stz $9F23
    dex
    bne @sprite
    lda $9F29
    and #$7F                 ; Bit 7 is VERA's current field.
    cmp #$61
    bne @done
    lda #$21
    sta $9F29
@done:
    plp
    rts

; void b6VeraMoveLoadingBar(byte filled): ease the bar there, frame by frame.
_b6VeraMoveLoadingBar:
    php
    sei
    ldx barNow
    stx barFrom
    sec
    sbc barFrom
    sta barDelta
    stz barStep
    plp
    rts

; The scene persists for the session. Alternate markers on each fresh track.
; Phase zero is the snowball. Phases 1..8 swing the bell about its bow.
.segment "DATA"
winterPhase: .byte 1

.segment "RODATA"
rollDepth: .byte $0C, $0D, $0F, $0E
bellFrame: .byte $75, $79, $79, $79, $75, $79, $79, $79
bellX:     .byte 48, 50, 51, 50, 48, 46, 45, 46

.segment "CODE"
startWinterMarker:
    lda #61                     ; 15 steps, one every four VSYNCs.
    sta starTicks
    lda winterPhase
    beq @bell
    stz winterPhase
    bra drawWinterMarker
@bell:
    inc winterPhase
    lda #4
    sta waterTicks

; Port 0, interrupts masked. Sprite 0 uses a 16x16 frame at $CD20 + 128*n.
drawWinterMarker:
    stz $9F20
    lda #>SPRITE_0
    sta $9F21
    lda #(^SPRITE_0) | $10
    sta $9F22
    ldx winterPhase
    beq @snow
    dex
    lda bellFrame,x
    sta $9F23
    lda #$06
    sta $9F23
    lda bellX,x
    clc
    adc barNow
    sta $9F23
    stz $9F23
    ldy #$0C
    cpx #4
    bcc :+
    iny
:
    lda #211
    bra @finish
@snow:
    lda barNow
    ldx #$69
    cmp #67
    bcc @size
    ldx #$6D
    cmp #134
    bcc @size
    ldx #$71
@size:
    stx $9F23
    ldx #$06
    stx $9F23
    clc
    adc #BAR_COLUMN * 8 - MARKER_WIDTH
    sta $9F23
    stz $9F23
    lda barNow
    lsr
    lsr
    and #3
    tax
    ldy rollDepth,x
    lda barNow
    lsr
    lsr
    lsr
    clc
    adc #188
@finish:
    sta $9F23
    stz $9F23
    sty $9F23
    lda #$50
    sta $9F23
    rts

; Twelve empty sky cells from (11,0) to (22,5). Alternate upper and lower
; tiles to descend four pixels per step. Erase only the end of the trail.
.segment "DATA"
starTicks: .byte 0

.segment "RODATA"
starColumn:
    .repeat 12, i
    .byte <($DA00 + (11+i)*2 + (i/2)*128)
    .endrepeat
starColour: .byte 15, 11, 9, 0

.segment "CODE"
shootingStar:
    lda starTicks
    lsr
    lsr
    eor #15                     ; 60..4 ticks select head positions 0..14.
    tax
    ldy #0
    lda #$10
    sta $9F22
@cell:
    cpx #12
    bcs @next
    lda starColumn,x
    sta $9F20
    txa
    lsr
    lsr
    clc
    adc #$DA
    sta $9F21
    lda #$8F                    ; Restore the original empty sky cell.
    cpy #3
    beq @write
    txa
    and #1
    ora #244
    cpy #0
    beq @write
    ora #2
@write:
    sta $9F23
    lda starColour,y
    sta $9F23
@next:
    dex
    bmi @done
    iny
    cpy #4
    bne @cell
@done:
    rts

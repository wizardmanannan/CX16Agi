.segment "BANKRAM01"

; A/X = NUL-terminated text in bank 1, Y = row.
.proc _b6VeraWriteFailureLine
    sta ptr1
    stx ptr1+1
    phy
    ldy #0
length:
    lda (ptr1),y
    beq center
    iny
    bra length
center:
    sty tmp1
    lda #40
    sec
    sbc tmp1
    and #$fe                    ; Two bytes per cell, rounded down to a cell.
    sta tmp1
    pla
    php
    sei
    stz VERA_ctrl
    lsr a                       ; Each 64-cell row spans 128 VRAM bytes.
    tax
    lda #0
    ror a
    ora tmp1
    sta VERA_addr_low
    txa
    clc
    adc #$da
    sta VERA_addr_high
    lda #$10
    sta VERA_addr_bank
    ldx #$80                    ; Failure palette offset in the tile attribute.
    ldy #0
write:
    lda (ptr1),y
    beq done
    cmp #$c1
    bcc tile
    cmp #$db
    bcs tile
    and #$7f
tile:
    sta VERA_data0
    stx VERA_data0
    iny
    bra write
done:
    plp
    rts
.endproc

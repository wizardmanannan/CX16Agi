; Generic Enhanced+ scenes sample a 20 x 8 grid at picture load.
histogram: .res 16
upperCyan: .byte 0
automatic: .byte 0
targetGrade: .res 32
copyGrade:
    ; Always start from the original grade, including after overlays.
    lda active
    sta ptr1
    lda active+1
    sta ptr1+1
    ldy #31
:   lda (ptr1),y
    sta targetGrade,y
    dey
    bpl :-
    rts
analyse:
    jsr copyGrade
    lda automatic
    beq @done
    lda #9
    sta effect
    ldx #15
:   stz histogram,x
    dex
    bpl :-
.ifdef PALETTE_TEST
    lda #<(_bitmap+16*160)
    sta ptr2
    lda #>(_bitmap+16*160)
    sta ptr2+1
.else
    lda #$40                    ; DATA0 stride 8
    sta VERA_addr_bank
    lda #$20                    ; $1680 + 16*160
.endif
    ldy #8
@row:
.ifndef PALETTE_TEST
    sta VERA_addr_high
    pha
    lda #$80
    sta VERA_addr_low
.endif
    phy
    ldy #0
@pixel:
.ifdef PALETTE_TEST
    lda (ptr2),y
.else
    lda VERA_data0
.endif
    and #15
    tax
    inc histogram,x
    tya
    clc
    adc #8
    tay
    cpy #160
    bne @pixel
    ply
    cpy #3
    bne :+
    lda histogram+3
    clc
    adc histogram+11
    sta upperCyan
:
.ifdef PALETTE_TEST
    lda ptr2+1
.else
    pla
.endif
    clc
    adc #10
.ifdef PALETTE_TEST
    sta ptr2+1
.endif
    dey
    bne @row
    ; Reject flat screens and avoid classifying isolated accents.
    ldx #15
:   lda histogram,x
    cmp #144
    bcs @done
    dex
    bpl :-
    jmp chooseAccent
@done:
    rts

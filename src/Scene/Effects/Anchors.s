; Scan every eighth row for a six-pixel run of red, green or cyan.
; Anchor at most two effects. No matching material means no particle.
anchorX: .res 2
anchorHigh: .res 2
anchorY: .res 2
needed: .byte 0
findAnchors:
    lda effect
    cmp #2
    bcc @finish
    cmp #5
    bcs @finish
    inc
    inc
    ldy automatic
    jsr runDetail
    ; The banked search returns logical X,Y pairs in ptr1 and A,Y.
    sta anchorX+1
    sty anchorY+1
    lda ptr1
    sta anchorX
    lda ptr1+1
    sta anchorY
    stz needed
    ldx #1
@convert:
    asl anchorX,x
    lda #0
    rol
    sta anchorHigh,x
    lda anchorY,x
    beq :+
    inc needed
:   dex
    bpl @convert
    lda automatic
    beq @finish
    lda needed
    beq @reject
    cmp #1
    bne @finish
    lda effect
    cmp #4
    bne @finish
    ; One strip can ripple locally. A sea grade needs two distinct rows.
    bra @restore
@reject:
    ; Reject color-only matches. An overlay can remove the last anchor.
    lda #9
    sta effect
@restore:
    jsr copyGrade
@finish:
    jmp setMaterial

.ifndef PALETTE_TEST
.segment "BANKRAM01"
.endif
strict: .byte 0
; IRQ-masked setup only. ptr1 holds the result and ptr2 the sim65 bitmap.
target = ptr3
runLength = ptr3+1
scanRow = ptr4
colorMask = ptr4+1
scanLeft: .byte 0
materials: .byte 4,2,3
scanMaterial:
    sty strict
    dec
    dec
    tax
    lda materials-2,x
    sta target
    lda #7                 ; bit 3 selects the bright version of a color
    sta colorMask
    stz ptr1+1
    stz ptr1
    lda #16
    cpx #4
    bne :+
    lda #80
:   sta scanRow
@line:
    ; $1680 + y * 160, with y a multiple of eight
    lda scanRow
    lsr
    sta scanLeft
    lsr
    lsr
    clc
    adc scanLeft
    adc #$16
.ifdef PALETTE_TEST
    clc
    adc #>(_bitmap-$1680)
    sta ptr2+1
    lda #$80
    clc
    adc #<(_bitmap-$1680)
    sta ptr2
    bcc :+
    inc ptr2+1
:
.else
    sta rowStart
    sta VERA_addr_high
    lda #$80
    sta VERA_addr_low
    lda #$10
    sta VERA_addr_bank
.endif
    ; Only the last three water rows admit both blue and cyan.
    ; Ignore bit 1 there, so 1/3/9/11 all match the same target.
    cpx #4
    bne :+
    lda scanRow
    cmp #144
    bcc :+
    lda #5
    sta colorMask
    lda #1
    sta target
:   ldy #0
    stz runLength
@sample:
.ifdef PALETTE_TEST
    lda (ptr2),y
.else
    lda VERA_data0
.endif
    and colorMask
    cmp target
    beq @match
@break:
    stz runLength
@next:
    iny
    cpy #160
    bne @sample
    jmp @advance
@match:
    inc runLength
    lda runLength
    cmp #6
    bne @next
    cpx #4
    beq @water
    lda strict
    beq @place
    cpx #2
    bne @solid
    ; A hot core immediately after the red run distinguishes automatic
    ; embers from flags, masonry and signs. Never read past the row.
    cpy #159
    beq @advance
.ifdef PALETTE_TEST
    iny
    lda (ptr2),y
    dey
.else
    lda VERA_data0
.endif
    and #15
    cmp #14
    bne @resume
@solid:
    jsr terrainAtRun
    cmp #4
    bcs @place
    bra @resume
@water:
    lda scanRow
    cmp #144
    bcs @verify
    lda strict
    beq @place
@verify:
    jsr terrainAtRun
    cmp #3
    bne @resume
@place:
    tya
    sec
    sbc #5
    pha
    lda scanRow
    clc
    adc #36
    tay
    lda ptr1+1
    bne @second
    pla
    sta ptr1
    sty ptr1+1
    bra @advance
@second:
    pla
    rts
@resume:
    ; Restore the streaming picture port after reading priority or a
    ; candidate's neighbor, then continue looking on this same row.
.ifndef PALETTE_TEST
    tya
    clc
    adc #$81
    sta VERA_addr_low
    lda rowStart
    adc #0
    sta VERA_addr_high
    lda #$10
    sta VERA_addr_bank
.endif
    jmp @break
@advance:
    lda scanRow
    clc
    adc #8
    sta scanRow
    cmp #168
    bcs @done
    jmp @line
@done:
    lda #0
    tay
    rts
rowStart: .byte 0
terrainAtRun:
    ; The row is a multiple of eight, so y*80 = (y/8)*$280.
    ; Dark or automatic water needs corroborating AGI control color 3.
    lda scanRow
    lsr
    lsr
    sta scanLeft
    lsr
    lsr
    clc
    adc scanLeft
    adc #$96
    sta VERA_addr_high
    tya
    sec
    sbc #3
    lsr
    pha
    lda scanRow
    and #8
    beq :+
    pla
    ora #$80
    bra :++
:   pla
:
    stz VERA_addr_bank
    sta VERA_addr_low
.ifdef PALETTE_TEST
    lda _ground
.else
    lda VERA_data0
.endif
    bcs :+
    lsr
    lsr
    lsr
    lsr
:   and #15
    rts
.ifndef PALETTE_TEST
.segment "BANKRAM0F"
.endif

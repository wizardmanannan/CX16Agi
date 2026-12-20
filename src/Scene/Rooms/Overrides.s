; 1 dust, 2 fire, 3 leaves, 4 sea, 5 stars, 6 rain, 7 snow, 8 magic
; Picture, effect, palette. The opening uses three pictures in one room.
styles:
.macro scene pic, fx, grade
    .byte pic,fx
    .addr grade
.endmacro
    scene 1,1,tower
    scene 2,1,amber
    scene 3,1,hall
    scene 4,1,tower
    scene 5,1,amber
    scene 6,2,hearth
    scene 7,1,hall
    scene 8,1,amber
    scene 9,8,cellar
    scene 10,8,cellar
    scene 11,1,sand
    scene 13,3,grove
    scene 19,3,grove
    scene 20,4,sea
    scene 22,1,sand
    scene 23,3,grove
    scene 28,3,grove
    scene 29,4,sea
    scene 31,4,sea
    scene 36,8,cellar
    scene 45,5,night
    scene 46,5,dawn
    scene 47,5,tower
    scene 53,7,tower
    scene 54,7,tower
    scene 55,7,tower
    scene 56,7,tower
    scene 57,7,tower
    scene 58,7,tower
    scene 59,7,tower
    scene 66,2,hearth
    scene 70,6,storm
    scene 74,10,hall
    .byte 0
; RGB444 in AGI order. Keep skin and outline indices stable.
tower: .word $000,$218,$183,$19A,$B12,$819,$962,$ABC,$555,$68F,$9D5,$6FF,$F76,$F7D,$FD5,$FFF
amber: .word $000,$226,$193,$188,$B12,$919,$B72,$CBA,$655,$78D,$AD5,$8EE,$F86,$F6D,$FE4,$FFF
hall:  .word $000,$217,$183,$189,$B12,$819,$A63,$CBA,$554,$68E,$9D5,$7EE,$F76,$F7D,$FD5,$FFF
hearth:.word $000,$216,$273,$188,$C11,$918,$B62,$DB9,$644,$77D,$AC4,$7ED,$F75,$F6D,$FD4,$FFF
cellar:.word $000,$116,$074,$079,$A11,$819,$A61,$99B,$545,$46E,$7C6,$6DE,$E76,$D7E,$ED6,$FFF
grove: .word $000,$126,$183,$098,$B12,$819,$962,$BCA,$555,$59E,$9E4,$6FF,$F76,$E7D,$FE5,$FFF
sand:  .word $000,$238,$294,$19B,$C22,$929,$B72,$CB9,$655,$69F,$9D5,$8FF,$F86,$F6C,$FE6,$FFF
sea:   .word $000,$128,$094,$0AB,$B12,$919,$A62,$BCD,$555,$49F,$8E6,$7FF,$F76,$E7D,$FE6,$FFF
night: .word $000,$117,$183,$089,$A11,$819,$A61,$99C,$545,$56C,$6B6,$6CF,$F76,$D5E,$FE7,$FFF
dawn:  .word $000,$227,$184,$189,$B12,$929,$A62,$CBB,$655,$78E,$9D5,$8EF,$F86,$F6D,$FE6,$FFF
storm: .word $000,$117,$183,$089,$A11,$819,$A61,$9AB,$545,$47C,$7C6,$6DE,$E76,$D7E,$ED6,$FFF

; Coastal shallows in Kolyma and warm lamplight in the final gold mine.
coast: .word $000,$127,$194,$0BC,$B12,$A19,$A62,$BBA,$555,$49F,$6E6,$7FF,$F86,$F7E,$FE6,$FFF
mine:  .word $000,$127,$182,$18A,$B21,$918,$C82,$BAB,$555,$67C,$9D4,$7DE,$F76,$F6C,$FE7,$FFF
artDirection:
    ; Automatic pictures still have their game pointer in ptr1.
    phx
    txa
    tay
    lda #7
    jsr runDetail
    plx
    clc
    adc targetGrade,y
    sta targetGrade,y
    cpx #4*9
    bne @done
    ; Enter moonlight through amber stone and a violet sky. Only the
    ; background changes. Preserve the prior grade for all other scenes.
    ldy #31
:   lda targetGrade,y
    sta priorGrade,y
    dey
    bpl :-
    lda #$87
    sta priorGrade+14
    lda #$0D
    sta priorGrade+15
    lda #$5B
    sta priorGrade+18
    lda #$0B
    sta priorGrade+19
    lda #1
    sta blend
@done:
    rts

.ifndef PALETTE_TEST
.segment "BANKRAM01"
.endif
; Game pointer, matching treatment, RGB444 byte offset and delta.
.macro accent id, treatment, index, delta
    .addr id
    .byte treatment*9,2*index,delta
.endmacro
accents:
    accent sq2,0,10,$10     ; chartreuse jungle canopy
    accent sq1,6,9,$10      ; electric blue instrumentation
    accent lsl,4,13,$10     ; brighter pink neon at night
    accent kq4,4,5,1        ; cooler violet shadows
    accent pq,3,7,$10       ; cool urban steel
    accent mh1,6,9,1        ; blue monitor glow
    accent mh2,6,9,1        ; Pacific haze
    accent bc,0,10,$10      ; luminous forest
    accent mg,2,6,$FF       ; warm illustrated ochre
    accent dd,1,3,$10       ; bright turquoise
accentsEnd:
lookupAccent:
    ldx #0
@next:
    tya
    cmp accents+2,x
    bne @skip
    lda ptr1
    cmp accents,x
    bne @skip
    lda ptr1+1
    cmp accents+1,x
    bne @skip
    ldy accents+3,x
    lda accents+4,x
    rts
@skip:
    txa
    clc
    adc #5
    tax
    cpx #(accentsEnd-accents)
    bcc @next
    lda #0
    tay
    rts
.ifndef PALETTE_TEST
.segment "BANKRAM0F"
.endif
beaches: .byte 1,8,15,22,29,36,43
flightGame: .byte 0
selectGrade:
    stz flightGame
    stz effect
    lda mode
    bne :+
    lda #<ega
    ldx #>ega
    rts
:   cmp #2
    beq :+
    jmp @base
:
    lda #9 ; generic detail and contact shadow
    sta effect
    lda game
    cmp #<kq2
    bne @gold
    ldx game+1
    cpx #>kq2
    bne @gold
    lda #2
    sta flightGame
    lda currentPic
    ldx #6
:   cmp beaches,x
    beq @coast
    dex
    bpl :-
    jmp @base
@coast:
    lda #4
    sta effect
    lda #<coast
    ldx #>coast
    rts
@gold:
    cmp #<gr
    bne @daventry
    ldx game+1
    cpx #>gr
    bne @daventry
    ldx currentPic
    cpx #193
    bne @base
    lda #1
    sta effect
    lda #<mine
    ldx #>mine
    rts
@daventry:
    cmp #<kq1
    bne @checkKQ3
    lda game+1
    cmp #>kq1
    bne @base
    inc flightGame
    ldx currentPic
    cpx #52               ; KQ1 dive below the well
    bne :+
    stz blend
    lda #<sea
    ldx #>sea
    rts
:   cpx #daventryCount
    bcs @base
    lda daventry,x
    beq @base
    and #31
    sta effect
    lda daventry,x
    and #$E0
    clc
    adc #<(daventryGrades-32)
    ldx #>(daventryGrades-32)
    bcc :+
    inx
:   rts
@checkKQ3:
    cmp #<kq3
    bne @base
    lda game+1
    cmp #>kq3
    bne @base
    lda #3
    sta flightGame
    ldx #0
@loop:
    lda styles,x
    beq @base
    cmp currentPic
    beq @found
    txa
    clc
    adc #4
    tax
    bra @loop
@found:
    lda styles+1,x
    sta effect
    lda styles+2,x
    tay
    lda styles+3,x
    tax
    tya
    rts
@base:
    lda game
    cmp #<ega
    bne :+
    lda game+1
    cmp #>ega
    bne :+
    stz effect
:   lda game
    ldx game+1
    rts

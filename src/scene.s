; Scene styles are selected once per full picture. The IRQ uses only
; bank-local state and preserves the interrupted VERA address and ptr1.
.export _bFMode, _bFScene, _bFNextMode, _bFBeforeOverlay, _bFFrame
game: .addr ega
mode: .byte 1
currentPic: .byte 0
fade: .byte 0
effect: .byte 0
phase: .byte 0
hasDetail: .byte 0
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

selectGrade:
    stz effect
    lda mode
    beq @classic
    cmp #2
    bne @base
    lda #9 ; generic detail and contact shadow
    sta effect
    lda game
    cmp #<kq3
    bne @base
    lda game+1
    cmp #>kq3
    bne @base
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
@classic:
    lda #<ega
    ldx #>ega
    rts

masked: .byte 0
_bFNextMode:
    lda mode
    inc
    cmp #3
    bcc _bFMode
    lda #0
.macro enterScene
    php
    sei
    tax
    pla
    pha
    and #4
    sta masked
    txa
.endmacro
_bFMode:
    enterScene
    sta mode
    jsr restoreBitmap
    jsr refreshScene
    plp
    rts
_bFScene:
    enterScene
    sta currentPic
    stz hasDetail
    jsr refreshScene
    plp
    rts
refreshScene:
    stz phase
    stz fade
    jsr selectGrade
    jsr applyGrade
    stz edgeEnabled
    lda effect
    beq :+
    inc edgeEnabled
:   lda currentPic
    bne :+
    stz effect
:
    jsr savePort
    jsr panel
    jsr typography
    jsr hideSprites
    lda effect
    beq @reveal
    jsr findAnchors
    jsr installSprites
    inc hasDetail
    jsr detail
@reveal:
    lda currentPic
    beq @end
    lda active
    cmp #<ega
    bne :+
    lda active+1
    cmp #>ega
    beq @end
:   lda #12
    sta fade
    jsr light
@end:
    jmp restorePort

; Store port state in bank RAM. All callers own the interrupt mask.
port: .res 4
savePort:
    lda VERA_ctrl
    sta port
    stz VERA_ctrl
    ldx #2
:   lda VERA_addr_low,x
    sta port+1,x
    dex
    bpl :-
    rts
restorePort:
    ldx #2
:   lda port+1,x
    sta VERA_addr_low,x
    dex
    bpl :-
    lda port
    sta VERA_ctrl
    rts

.macro address target
    lda #$10 | ^target
    sta VERA_addr_bank
    lda #>target
    sta VERA_addr_high
    lda #<target
    sta VERA_addr_low
.endmacro

; Redraw the two quote glyphs with distinct tails and replace the solid
; underscore cursor with a thin rule. Cache the actual ROM for Classic.
typeSaved: .byte 0
glyphs: .res 48
fineType:
    .byte $99,$AA,$99,$AA,$66,$AA,$AA,$AA
    .res 8,$AA
    .byte $A5,$AA,$A5,$AA,$A6,$AA,$9A,$AA
    .res 8,$AA
    .res 12,$AA
    .byte $95,$56,$AA,$AA
glyphLo: .byte $20,$70,$F0
glyphHi: .byte $D2,$D2,$D5
typography:
    lda mode
    ora typeSaved
    beq @done
    ldx #0
    ldy #0
@tile:
    lda #$10
    sta VERA_addr_bank
    lda glyphHi,x
    sta VERA_addr_high
    lda glyphLo,x
    sta VERA_addr_low
    lda typeSaved
    bne @copy
    phy
@read:
    lda VERA_data0
    sta glyphs,y
    iny
    tya
    and #15
    bne @read
    ply
    lda glyphHi,x
    sta VERA_addr_high
    lda glyphLo,x
    sta VERA_addr_low
@copy:
    lda mode
    beq @classic
    lda fineType,y
    bra @write
@classic:
    lda glyphs,y
@write:
    sta VERA_data0
    iny
    tya
    and #15
    bne @copy
    inx
    cpx #3
    bne @tile
    lda #1
    sta typeSaved
@done:
    rts

; Textbox ink, paper, and rule. Slot 1 is reserved for message boxes.
paper: .word $000,$FFF,$A00, $123,$FEC,$A42, $113,$EEF,$469
panel:
    address $1FA22
    ldx #0
    lda mode
    beq @write
    ldx #6
    lda effect
    cmp #5
    bcc @write
    ldx #12
@write:
    ldy #6
:   lda paper,x
    emit
    inx
    dey
    bne :-
    rts

busy: .byte 0
_bFFrame:
    lda busy
    bne @skip
    lda effect
    ora fade
    bne :+
@skip:
    rts
:   php
    sei
    jsr savePort
    inc phase
    lda fade
    beq :+
    dec fade
    lda fade
    and #3
    bne :+
    jsr light
:   lda effect
    beq :+
    jsr animate
    lda effect
    cmp #6
    bne :+
    lda phase
    cmp #128
    beq @flash
    cmp #136
    bne :+
@flash:
    jsr light
:
    jsr restorePort
    plp
    rts

shade: .byte 0
; Short nonblocking reveal. Scale each nibble independently.
light:
    lda ptr1
    pha
    lda ptr1+1
    pha
    lda active
    sta ptr1
    lda active+1
    sta ptr1+1
    address $1FA00
    ldy #0
@loop:
    lda (ptr1),y
    ldx fade
    beq @full
    and #$EE
    lsr
    cpx #5
    bcc @tint
    and #$EE
    lsr
    cpx #9
    bcc @write
    lda #0
    bra @write
@tint:
    ; Warm sunrise and cool underground reveals lead with one channel.
    tax
    tya
    and #1
    beq @cool
    lda currentPic
    cmp #46
    bne @plain
    lda (ptr1),y
    bra @write
@cool:
    lda effect
    cmp #8
    bne @plain
    txa
    and #$F0
    sta shade
    lda (ptr1),y
    and #15
    ora shade
    bra @write
@plain:
    txa
    bra @write
@full:
    ldx effect
    cpx #6
    bne @write
    ldx phase
    cpx #128
    bne @write
    ; One low-intensity cloud flash, preserving black.
    cpy #2
    bcc @write
    cpy #30
    bcs @write
    ora #2
@write:
    emit
    iny
    cpy #32
    bne @loop
    pla
    sta ptr1+1
    pla
    sta ptr1
    rts

; Keep the low nibble as the original AGI pixel. Only the left half of
; a diagonal step changes. Restore byte pairs before AGI overlay fills.
_bFBeforeOverlay:
    enterScene
    jsr restoreBitmap
    plp
    rts
restoreBitmap:
    lda hasDetail
    beq @done
    stz hasDetail
    jsr savePort
    jsr detail
    jsr restorePort
@done:
    rts

original: .byte 0
above: .res 160
left: .byte 0
rows: .byte 0
detail:
.ifdef PALETTE_TEST
    .import _bitmap
    .importzp ptr2
    lda #<_bitmap
    sta ptr2
    lda #>_bitmap
    sta ptr2+1
.endif
    lda #1
    sta VERA_ctrl
    lda VERA_addr_bank
    pha
    lda VERA_addr_high
    pha
    lda VERA_addr_low
    pha
    address $1680
    stz VERA_ctrl
    address $1680
    inc busy
    lda #168
    sta rows
@row:
    ldx #0
    stz left
@pixel:
.ifdef PALETTE_TEST
    lda (ptr2)
.else
    lda VERA_data0
.endif
    ldy hasDetail
    beq @undo
    cmp left
    beq @plain
    ldy left
    beq @plain
    cmp #0
    beq @plain
    ldy rows
    cpy #168
    beq @plain
    sta original
    ldy above,x
    cpy left
    beq @extend
    ; Stagger only matching light/dark ramps. No new palette index.
    eor left
    cmp #$88
    bne @reload
    lda rows
    and #1
    beq @reload
    lda original
    and #7
    beq @reload
    cmp #6
    bcs @reload
    lda original
    bra @extend
@reload:
    lda original
    bra @plain
@extend:
    ; Extend the upper-left color by a physical half pixel.
    sta above,x
    tay
    lda left
    and #$F0
    sta left
    tya
    and #15
    ora left
    sty left
    bra @out
@plain:
    sta above,x
    sta left
    bra @out
@undo:
    and #15
    sta left
    asl
    asl
    asl
    asl
    ora left
@out:
.ifdef PALETTE_TEST
    sta (ptr2)
    inc ptr2
    bne :+
    inc ptr2+1
:
.else
    sta VERA_data1
.endif
    inx
    cpx #160
    beq :+
    jmp @pixel
:   dec rows
    beq @finish
    lda rows
    and #3
    bne @continue
    lda masked
    bne @continue
    ; Give pending sound/input IRQs a window every four rows. Both
    ; channels advance one byte per pixel, so resume at the same address.
    lda VERA_addr_low
    pha
    lda VERA_addr_high
    pha
    cli
    nop
    sei
    pla
    tay
    pla
    tax
    lda #1
    sta VERA_ctrl
    lda #$10
    sta VERA_addr_bank
    sty VERA_addr_high
    stx VERA_addr_low
    stz VERA_ctrl
    sta VERA_addr_bank
    sty VERA_addr_high
    stx VERA_addr_low
@continue:
    jmp @row
@finish:
    stz busy
    lda #1
    sta VERA_ctrl
    pla
    sta VERA_addr_low
    pla
    sta VERA_addr_high
    pla
    sta VERA_addr_bank
    stz VERA_ctrl
    rts

; The gap after the priority buffer and FX scratch ends at $D000.
; Slots 121..123 follow the 20*6 view slots and precede show.obj.
patterns:
    ; Short and wide stippled contact shadows, 8x8 and 16x8.
    .byte $08,$08,$08,$00,$00,$80,$80,$80
    .res 24,0
    .byte $00,$08,$08,$08,$08,$08,$08,$00
    .byte $08,$08,$08,$08,$08,$08,$08,$08
    .byte $00,$80,$80,$80,$80,$80,$80,$00
    .res 40,0
    ; Mote, spark, leaf, ripple, star, rain, snow, magic.
    .byte $0E
    .res 31,0
    .byte $0E,0,0,0,$CE
    .res 27,0
    .byte $0A,$20,0,0,$A2
    .res 27,0
    .byte $0B,$FB,$B0
    .res 29,0
    .byte $0B,0,0,0,$BF,$B0,0,0,$0B
    .res 23,0
    .byte $00,$90,0,0,$09,0,0,0,$90
    .res 23,0
    .byte $FF,0,0,0,$0F
    .res 27,0
    .byte $0D,0,0,0,$DF,$D0,0,0,$0D
    .res 23,0
patternsEnd:
.assert patternsEnd-patterns = 352, error, "sprite stride"
installSprites:
    address $CE00
    ldx #0
:   lda patterns,x
    sta VERA_data0
    inx
    bne :-
:   lda patterns+256,x
    sta VERA_data0
    inx
    cpx #96
    bne :-
    rts
.macro spriteByte
.ifdef PALETTE_TEST
    jsr recordSprite
.else
    sta VERA_data0
.endif
.endmacro
.ifdef PALETTE_TEST
.import _attrs
recordSprite:
    phx
    ldx VERA_addr_low
    sta _attrs-$C8,x
    inc VERA_addr_low
    plx
    rts
.endif
hideSprites:
    address $1FFCE
    lda #0
    spriteByte
    address $1FFD6
    lda #0
    spriteByte
    address $1FFDE
    lda #0
    spriteByte
    rts

; Sample ego in bank 9 through a resident stub. No C calls in the IRQ.
.ifndef PALETTE_TEST
.import _offsetOfFlags, _offsetOfXPos, _offsetOfYPos, _offsetOfXSize, _viewtab
.segment "CODE"
sampleEgo:
    lda #9
    sta RAM_BANK
    ldy _offsetOfFlags
    lda _viewtab,y
    and #1
    beq @hidden
    ldy _offsetOfXPos
    lda _viewtab,y
    pha
    ldy _offsetOfXSize
    ldx _viewtab,y
    ldy _offsetOfYPos
    lda _viewtab,y
    tay
    pla
    bra @back
@hidden:
    ldy #0
@back:
    pha
    lda #15
    sta RAM_BANK
    pla
    rts
.segment "BANKRAM0F"
.else
sampleEgo:
    lda #140
    ldx #8
    ldy #130
    rts
.endif

; Scan every eighth row for a six-pixel run of red, green or cyan.
; Anchor at most two effects. No matching material means no particle.
anchorX: .res 2
anchorY: .res 2
needed: .byte 0
runLength: .byte 0
scanRow: .byte 0
targetA: .byte 4,2,3
targetB: .byte 12,10,11
findAnchors:
    ldx effect
    cpx #2
    bcc :+
    cpx #5
    bcc :++
:   rts
:
    stz anchorY
    stz anchorY+1
    stz needed
    lda #16
    cpx #4
    bne :+
    lda #80
:   sta scanRow
@line:
    ; $1680 + y * 160, with y a multiple of eight
    lda scanRow
    lsr
    sta left
    lsr
    lsr
    clc
    adc left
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
    sta VERA_addr_high
    lda #$80
    sta VERA_addr_low
    lda #$10
    sta VERA_addr_bank
.endif
    ldy #0
    stz runLength
@sample:
.ifdef PALETTE_TEST
    lda (ptr2),y
.else
    lda VERA_data0
.endif
    and #15
    cmp targetA-2,x
    beq @match
    cmp targetB-2,x
    beq @match
    stz runLength
    bra @next
@match:
    inc runLength
    lda runLength
    cmp #6
    bne @next
    tya
    asl
    sec
    sbc #10
    ldy needed
    sta anchorX,y
    lda scanRow
    clc
    adc #36
    sta anchorY,y
    inc needed
    cpy #1
    beq @done
    bra @advance
@next:
    iny
    cpy #124
    bne @sample
@advance:
    lda scanRow
    clc
    adc #8
    sta scanRow
    cmp #160
    bcs @done
    jmp @line
@done:
    rts

shadowX: .word 0
size: .byte 0
animate:
    lda effect
    cmp #9
    beq @shadow
    lda currentPic
    cmp #45
    bcc @shadow
    cmp #48
    bcs @shadow
    jmp @particles
@shadow:
    jsr sampleEgo
    cpy #1
    bcc :+
    cpy #167
    bcc :++
:   jmp @off
:
    asl
    sta shadowX
    lda #0
    rol
    sta shadowX+1
    txa
    clc
    adc shadowX
    sta shadowX
    bcc :+
    inc shadowX+1
:   ldx #4
    lda #0
    cpy #100
    bcc :+
    ldx #8
    lda #$10
:   sta size
    txa
    sta left
    lda shadowX
    sec
    sbc left
    sta shadowX
    bcs :+
    dec shadowX+1
:   address $1FFC8
    lda size
    beq :+
    lda #1
:   ora #$70
    spriteByte
    lda #6
    spriteByte
    lda shadowX
    spriteByte
    lda shadowX+1
    and #3
    spriteByte
    tya
    clc
    adc #36
    spriteByte
    lda #0
    spriteByte
    lda #8
    spriteByte
    lda size
    spriteByte
    bra @particles
@off:
    address $1FFCE
    lda #0
    spriteByte
@particles:
    lda effect
    cmp #9
    bne :+
    rts
:   address $1FFD0
    stz which
    lda phase
    jsr particle
    inc which
    lda phase
    eor #$80
particle:
    sta time
    lda effect
    clc
    adc #$72
    spriteByte
    lda #6
    spriteByte
    ldx effect
    lda time
    lsr
    lsr
    lsr
    and #7
    tay
    cpx #2
    bcc @free
    cpx #5
    bcs @free
    lda drift,y
    ldy which
    clc
    adc anchorX,y
    spriteByte
    lda #0
    spriteByte
    lda anchorY,y
    beq @position
    cpx #2
    bne @position
    sec
    sbc drift+2
    bra @position
@free:
    lda drift,y
    clc
    adc originX,x
    bit time
    bpl :+
    clc
    adc #62
:   spriteByte
    lda #0
    spriteByte
    lda time
    lsr
    cpx #6
    beq @fall
    lsr
    cpx #7
    beq @fall
    cpx #3
    beq @fall
    and #15
    eor #15
@fall:
    clc
    adc originY,x
@position:
    sta particleY
    spriteByte
    lda #0
    spriteByte
    lda particleY
    beq :+
    lda time
    and #$30
    beq :+
    lda #8
:   spriteByte
    lda #0
    spriteByte
    rts
which: .byte 0
particleY: .byte 0
time: .byte 0
drift: .byte 0,1,3,4,4,3,1,0
originX: .byte 0,108,96,83,132,46,101,65,118
originY: .byte 0,93,107,60,145,51,42,55,97

; Called with the cel's bitmap bank selected, so this small filter and
; its enable byte must be resident. A=current and X=previous left inset.
.segment "CODE"
.export _edgeMask, edgeEnabled
edgeEnabled: .byte 0
_edgeMask:
    ldy edgeEnabled
    beq @square
    inc
    sta comparison
    cpx comparison
    bne @square
    lda #$0F
    rts
@square:
    lda #$FF
    rts
comparison: .byte 0

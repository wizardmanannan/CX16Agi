.setcpu "65C02"
.ifdef PALETTE_TEST
.include "../Tests/Scene/ports.inc"
.else
.include "../x16.inc"
.endif
.importzp ptr1, ptr3, ptr4
.import popax
.export _bFTextPalette
.export _bFInitPaletteManager, _bFRemoveLastPalette, _bFGetPalette
.export _bFSetGamePalette, _gamePaletteForId

.ifdef PALETTE_TEST
.segment "CODE"
.import recordWrite
.else
.segment "BANKRAM0F"
.endif

; Custom RGB444 palettes in AGI index order. Preserve black, white, neutral
; steps and the hue of each dark/light pair (especially magenta, not orange).
; The high byte of each little-endian word is the VERA red nibble.
ega: .word $000,$00A,$0A0,$0AA,$A00,$A0A,$A50,$AAA,$555,$55F,$5F5,$5FF,$F55,$F5F,$FF5,$FFF
; Daventry meadows, Kolyma coast, Llewdor mountains, Tamir twilight
kq1: .word $000,$126,$193,$0AA,$C12,$919,$A62,$BBB,$555,$59F,$9E4,$6FF,$F76,$F7D,$FE5,$FFF
kq2: .word $000,$128,$194,$0AB,$B12,$A19,$A62,$BBB,$555,$48F,$6E6,$6FF,$F86,$F7E,$FE6,$FFF
kq3: .word $000,$218,$183,$19A,$B12,$819,$A62,$AAA,$555,$57E,$9D5,$7EF,$F76,$F7D,$FD6,$FFF
kq4: .word $000,$228,$184,$19A,$B13,$929,$A63,$BBB,$555,$68F,$7E7,$7FF,$F87,$F7E,$FE7,$FFF
; Space Quest: cold metal, then jungle greens
sq1: .word $000,$119,$195,$0AB,$C11,$939,$B62,$BBB,$555,$57F,$6F6,$5FF,$F75,$F7E,$FE5,$FFF
sq2: .word $000,$128,$183,$09A,$B11,$819,$A62,$BBB,$555,$58F,$8E4,$5FF,$F75,$E6E,$FE4,$FFF
; Neon, patrol blues, ochre, and the two Manhunter cityscapes
lsl: .word $000,$219,$194,$09A,$C13,$B1A,$B63,$BBB,$555,$67F,$6E7,$5EF,$F67,$F5E,$FE6,$FFF
pq:  .word $000,$128,$195,$18A,$C12,$919,$A62,$BBB,$555,$48F,$7E7,$7EF,$F66,$F6D,$FE6,$FFF
gr:  .word $000,$128,$291,$19A,$B21,$918,$B71,$BBB,$555,$68D,$AD4,$7EE,$F76,$F6C,$FE5,$FFF
mh1: .word $000,$107,$082,$078,$A01,$808,$951,$AAA,$444,$47C,$6C4,$5DD,$F53,$E5C,$ED4,$FFF
mh2: .word $000,$117,$083,$089,$B12,$818,$A61,$AAA,$444,$48D,$7D5,$6EE,$F65,$F6C,$ED5,$FFF
; Cauldron forests, Mother Goose pastels, Donald's bright primaries
bc:  .word $000,$117,$182,$09B,$B12,$818,$961,$BBB,$555,$58D,$8D4,$6EE,$F75,$E6C,$FE5,$FFF
mg:  .word $000,$129,$294,$1BA,$C23,$A2A,$B73,$BBB,$555,$68F,$8F7,$8FF,$F88,$F7E,$FE8,$FFF
dd:  .word $000,$118,$193,$09A,$D11,$A19,$B61,$BBB,$555,$58F,$7F5,$6FF,$F76,$F7E,$FF4,$FFF

; AGI logic messages contain ASCII, even when ca65 targets PETSCII.
.repeat 26, letter
    .charmap $41+letter, $41+letter
.endrepeat

; Eight-byte records let X return to the record start with a mask.
; Compare through NUL, never past it.
.macro entry id, colours
    .byte id
    .res 6-.strlen(id), 0
    .addr colours
.endmacro
baseIndex:
    .byte groupB-ids, $FF, groupD-ids, $FF, $FF, groupG-ids
    .byte $FF, $FF, $FF, groupK-ids, groupL-ids, groupM-ids
    .byte $FF, $FF, groupP-ids, $FF, $FF, groupS-ids
ids:
groupB:
    entry "BC", bc
groupD:
    entry "DD", dd
    entry "DDP", dd
groupG:
    entry "GR", gr
groupK:
    entry "KQ1", kq1
    entry "KQ2", kq2
    entry "KQ3", kq3
    entry "KQ4", kq4
    entry "KQ4D", kq4
groupL:
    entry "LLLLL", lsl
    entry "LSL1", lsl
groupM:
    entry "MG", mg
    entry "MH1", mh1
    entry "MH2", mh2
    entry "MUMG", mg
groupP:
    entry "PQ", pq
    entry "PQ1", pq
groupS:
    entry "SQ1", sq1
    entry "SQ2", sq2
endIds:
    .byte 0 ; end of the final initial-letter group
.assert endIds-ids < 256, error, "ID offsets must fit X"

; cc65 fastcall, ASCII pointer in A/X, palette pointer returned in A/X.
_gamePaletteForId:
    sta ptr1
    stx ptr1+1
    ora ptr1+1
    beq @fallback
    lda (ptr1)
    sec
    sbc #'B'
    cmp #'S'-'B'+1
    bcs @fallback
    tay
    ldx baseIndex,y
    cpx #$FF
    beq @fallback
@next:
    inx
    ldy #1
@compare:
    lda (ptr1),y
    cmp ids,x
    bne @miss
    cmp #0
    beq @found
    inx
    iny
    bra @compare
@miss:
    txa
    and #$F8
    clc
    adc #8
    tax
    lda (ptr1)
    cmp ids,x
    beq @next
@fallback:
    lda #<ega
    ldx #>ega
    rts
@found:
    txa
    and #$F8
    tay
    lda ids+6,y
    ldx ids+7,y
    rts

; Only the occupied prefix is live. Count bytes so X indexes 16-bit IDs.
owners: .res 12*2
used: .byte 0

sharedBase: .byte 0
patternsReady: .byte 0
_bFInitPaletteManager:
    stz patternsReady
    stz sharedBase
    stz used
    rts

_bFRemoveLastPalette:
    lda used
    beq :+
    dec used
    dec used
:
    rts

; Text bank passes foreground in X, background in A. Keep the carry
; when adding the 16 reserved sprite IDs (white foreground = $100..$10F).
textResult: .byte 0
_bFTextPalette:
    sta owner
    txa
    asl
    asl
    asl
    asl
    ora owner
    clc
    adc #16
    ldx #0
    bcc :+
    inx
:
    ldy #<textResult
    sty ptr1
    ldy #>textResult
    sty ptr1+1
    bra findSlot

; cc65 passes the result pointer in A/X and the owner on the C stack.
; Search before checking capacity: a full table can still satisfy a hit.
_bFGetPalette:
    sta ptr1
    stx ptr1+1
    jsr popax
findSlot:
    sta owner
    stx owner+1
    ; Transparent index zero also needs a stable palette during fades.
    ldx #0
@loop:
    cpx used
    beq @new
    lda owners,x
    cmp owner
    bne @next
    lda owners+1,x
    cmp owner+1
    beq @hit
@next:
    inx
    inx
    bra @loop
@new:
    cpx #24
    bcc @allocate
    lda owner
    ora owner+1
    bne :+
    lda #1                  ; A live sprite must now share slot zero.
    sta (ptr1)
    sta sharedBase
    php
    sei
    jsr savePort
    jsr light
    jsr restorePort
    plp
    bra @zero
:   lda #2                  ; FailToAllocate
    sta (ptr1)
@zero:
    lda #0
    tax
    rts
@allocate:
    lda owner
    sta owners,x
    lda owner+1
    sta owners+1,x
    inc used
    inc used
    lda #0                  ; Allocated
    sta (ptr1)
    jsr upload
    bra @slot
@hit:
    lda #1
    sta (ptr1)
@slot:
    txa
    lsr
    clc
    adc #4
    ldx #0
    rts
owner: .word 0

; Graphics boot installs EGA. Room changes reset managed slots only.
active: .addr ega
transparent: .byte 0

.macro emit
.ifdef PALETTE_TEST
    jsr recordWrite
.else
    sta VERA_data0
.endif
.endmacro

_bFSetGamePalette:
    jsr _gamePaletteForId
    cmp game
    bne @new
    cpx game+1
    bne @new
    rts
@new:
    sta game
    stx game+1
    lda currentPic
    beq @start
    jsr _bFBeforeOverlay
    php
    sei
    jsr savePort
    jsr hideSprites
    jsr restorePort
    stz currentPic
    stz edgeEnabled
    stz effect
    stz fade
    plp
@start:
    jsr selectGrade
    stz effect
applyGrade:
    cmp active
    bne @change
    cpx active+1
    bne @change
    rts
@change:
    sta active
    stx active+1
    ldx #$FF

; X = $FF for a new grade, otherwise update just the newly allocated slot.
upload:
    lda active
    sta ptr1
    lda active+1
    sta ptr1+1
    php
    sei
    lda VERA_ctrl
    pha
    stz VERA_ctrl
    lda VERA_addr_low
    pha
    lda VERA_addr_high
    pha
    lda VERA_addr_bank
    pha
    lda #$10 | ^VRAM_palette
    sta VERA_addr_bank
    cpx #$FF
    beq @all
    jsr managedGrade
    jsr writeSlot
    bra @restore
@all:
    lda #>VRAM_palette
    sta VERA_addr_high
    stz VERA_addr_low
    ldy #0
@base:
    lda (ptr1),y
    emit
    iny
    cpy #32
    bne @base
    jsr managedGrade
    ldx used
    beq @restore
@refresh:
    dex
    dex
    jsr writeSlot
    cpx #0
    bne @refresh
@restore:
    pla
    sta VERA_addr_bank
    pla
    sta VERA_addr_high
    pla
    sta VERA_addr_low
    pla
    sta VERA_ctrl
    plp
    rts

; Managed characters and text keep their game colors across room changes.
; Classic already selected the EGA table.
managedGrade:
    lda mode
    beq :+
    lda game
    sta ptr1
    lda game+1
    sta ptr1+1
:   rts

; X is the byte offset into the 16-bit owner array. Slots 0..3 are
; reserved. Text owners encode 16 + (foreground << 4) + background.
writeSlot:
    txa
    clc
    adc #4*2
    asl
    asl
    asl
    asl
    sta VERA_addr_low
    lda #>VRAM_palette
    adc #0
    sta VERA_addr_high
    lda owners+1,x
    bne @text
    lda owners,x
    cmp #16
    bcs @text
    asl
    sta transparent
    ldy #0
@sprite:
    cpy transparent
    beq @black
    jsr colour
    bra @advance
@black:
    lda #0
    emit
    emit
@advance:
    iny
    iny
    cpy #32
    bne @sprite
    rts
@text:
    lda VERA_addr_low
    ora #2
    sta VERA_addr_low
    lda owners,x
    sec
    sbc #16
    lsr
    lsr
    lsr
    and #$1E
    tay
    jsr colour
    lda owners,x
    and #15
    asl
    tay
    ; Fall through to the background color.
colour:
    lda (ptr1),y
    emit
    iny
    lda (ptr1),y
    emit
    dey
    rts

.include "Controller.s"

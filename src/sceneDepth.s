; Only this bank-switch stub must be resident. The IRQ owns the bank.
.import _offsetOfFlags, _offsetOfXPos, _offsetOfYPos, _offsetOfXSize
.import _offsetOfCurrentView, _offsetOfPriority, _sizeOfViewTab, _viewtab
.ifndef PALETTE_TEST
.segment "CODE"
sampleActor:
    ldx #9
    stx RAM_BANK
    jsr readActor
    pha
    lda #15
    sta RAM_BANK
    pla
    rts
.segment "BANKRAM09"
waterFlag = $0501              ; GOLDEN_RAM + FLAGS_AREA_START, flag 0
.else
.import _water
waterFlag = _water
sampleActor = readActor
.endif

; Inspect ego, then at most five other views in table order. Each
; record must fit within one of six slots in the first 256 bytes.
nextActor: .byte 0
remaining: .byte 0
.macro field offset
    lda nextActor
    clc
    adc offset
    tay
    lda _viewtab,y
.endmacro
nearActor: .byte 0
farActor: .byte 0
nearY: .byte 0
farY: .byte 0
readActor:
    cmp #0
    bne @others
    stz nextActor
    lda waterFlag
    bne @hidden
    jsr checkFlight
    beq @hidden
    jsr eligible
    beq @hidden
    jmp @return
@hidden:
    ldy #0
    rts
@others:
    cmp #8
    beq @rank
    lda farActor
    bra @chosen
@rank:
    ; One bounded scan serves both free slots. Prefer the closest
    ; baselines, retaining table order on ties.
    stz nearActor
    stz farActor
    stz nearY
    stz farY
    lda _sizeOfViewTab
    cmp #43
    bcs @hidden
    lda #5
    sta remaining
@next:
    lda nextActor
    clc
    adc _sizeOfViewTab
    sta nextActor
    jsr eligible
    cmp farY
    bcc @skip
    beq @skip
    cmp nearY
    bcc @second
    beq @second
    ldx nearActor
    stx farActor
    ldx nearY
    stx farY
    sta nearY
    lda nextActor
    sta nearActor
    bra @skip
@second:
    sta farY
    lda nextActor
    sta farActor
@skip:
    dec remaining
    bne @next
    lda nearActor
@chosen:
    beq @hidden
    sta nextActor
@return:
    field _offsetOfXSize
    tax
    field _offsetOfXPos
    pha
    field _offsetOfYPos
    tay
    pla
    rts

; Return baseline or zero. Only inspect terrain for drawn candidates.
eligible:
    field _offsetOfFlags
    and #1                      ; DRAWN
    beq @skip
    iny
    lda _viewtab,y
    and #1                      ; ONWATER
    bne @skip
    dey
    lda _viewtab,y
    and #4                      ; FIXEDPRIORITY 15 bypasses ground checks
    beq @position
    field _offsetOfPriority
    cmp #15
    beq @skip
@position:
    field _offsetOfYPos
    beq @skip
    cmp #167
    bcs @skip
    sta baseline
    field _offsetOfXSize
    beq @skip
    lsr
    sta midpoint
    field _offsetOfXPos
    clc
    adc midpoint
    bcs @skip
    cmp #160
    bcs @skip
    jmp groundAtFeet
@skip:
    lda #0
    rts
.include "sceneGround.s"
; Y carries the game across the bank switch. Only ego uses these views.
; Return Z set for KQ1 bird/witch rides and KQ3 fly/eagle forms.
checkFlight:
    cpy #0
    bne :+
    lda #1
    rts
:   tya
    ldy _offsetOfCurrentView
    cmp #1
    bne @spell
    lda _viewtab,y
    cmp #89
    beq @done
    cmp #91
    rts
@spell:
    lda _viewtab,y
    cmp #25
    beq @done
    cmp #26
@done:
    rts
.ifndef PALETTE_TEST
.segment "BANKRAM0F"
.endif

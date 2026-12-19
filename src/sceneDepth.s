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
readActor:
    cmp #0
    bne @next
    stz nextActor
    lda _sizeOfViewTab
    cmp #43
    bcc :+
    lda #0
    bra @limit
:   lda #5
@limit:
    sta remaining
    lda waterFlag
    bne @hidden
    jsr checkFlight
    beq @hidden
    bra @inspect
@next:
    lda remaining
    beq @hidden
    dec remaining
    lda nextActor
    clc
    adc _sizeOfViewTab
    sta nextActor
@inspect:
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
    field _offsetOfXSize
    beq @skip
    tax
    field _offsetOfXPos
    cmp #160
    bcs @skip
    pha
    field _offsetOfYPos
    tay
    pla
    rts
@skip:
    lda nextActor
    bne @next
@hidden:
    ldy #0
    rts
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

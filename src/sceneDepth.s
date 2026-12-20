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

; Preserve the interrupted program's zero-page pointer. A full view table
; crosses multiple pages. Cache only the two best candidates per frame.
savedPointer: .word 0
remaining: .byte 0
.macro field offset
    ldy offset
    lda (ptr1),y
.endmacro
nearActor: .word 0
farActor: .word 0
nearY: .byte 0
farY: .byte 0
readActor:
    ldx ptr1
    stx savedPointer
    ldx ptr1+1
    stx savedPointer+1
    ldx #<_viewtab
    stx ptr1
    ldx #>_viewtab
    stx ptr1+1
    jsr selectActor
    pha
    lda savedPointer
    sta ptr1
    lda savedPointer+1
    sta ptr1+1
    pla
    rts
selectActor:
    cmp #0
    bne @others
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
    lda farY
    beq @hidden
    lda farActor
    ldx farActor+1
    bra @chosen
@rank:
    stz nearY
    stz farY
    lda #19                 ; VIEW_TABLE_SIZE minus ego
    sta remaining
@next:
    lda ptr1
    clc
    adc _sizeOfViewTab
    sta ptr1
    bcc :+
    inc ptr1+1
:   jsr eligible
    cmp farY
    bcc @skip
    beq @skip
    cmp nearY
    bcc @second
    beq @second
    ldx nearActor
    stx farActor
    ldx nearActor+1
    stx farActor+1
    ldx nearY
    stx farY
    sta nearY
    ldx ptr1
    stx nearActor
    ldx ptr1+1
    stx nearActor+1
    bra @skip
@second:
    sta farY
    ldx ptr1
    stx farActor
    ldx ptr1+1
    stx farActor+1
@skip:
    dec remaining
    bne @next
    lda nearY
    beq @hidden
    lda nearActor
    ldx nearActor+1
@chosen:
    sta ptr1
    stx ptr1+1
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
    lda (ptr1),y
    and #1                      ; ONWATER
    bne @skip
    dey
    lda (ptr1),y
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
    lda (ptr1),y
    cmp #89
    beq @done
    cmp #91
    rts
@spell:
    cmp #2
    bne @llewdor
    lda (ptr1),y
    cmp #97                     ; KQ2 swimmer, carpet and drowning
    beq @done
    cmp #98
    beq @done
    cmp #104
    rts
@llewdor:
    lda (ptr1),y
    cmp #25
    beq @done
    cmp #26
@done:
    rts
.ifndef PALETTE_TEST
.segment "BANKRAM0F"
.endif

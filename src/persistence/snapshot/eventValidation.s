.segment "CODE"

; A/X is the event table offset. All 256 records fit in the first split.
.proc _b6ValidateSnapshotEvents
    clc
    adc #<_saveSnapshot
    sta ptr1
    txa
    adc #>_saveSnapshot
    sta ptr1+1
    lda RAM_BANK
    pha
    lda #FIRST_BANK
    sta RAM_BANK
    ldy #4                      ; EventType.activated
    ldx #0                      ; Wrap after 256 records.
@event:
    lda (ptr1)                  ; EventType.type
    cmp #4
    bcs @invalid
    lda (ptr1),y
    cmp #2
    bcs @invalid
    lda ptr1
    adc #5                      ; Carry is clear after the bounds check.
    sta ptr1
    bcc :+
    inc ptr1+1
:
    dex
    bne @event
    lda #1
    bra @restore
@invalid:
    lda #0
    tax
@restore:
    ply
    sty RAM_BANK
    rts
.endproc

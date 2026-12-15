.segment "CODE"

; The layout assertion in format/stream.h keeps the entire span in this bank.
.proc _bFValidateSaveRuntimeFields
    sta ptr1
    stx ptr1+1
    ldy #14
fields:
    lda limits-9,y
    cmp (ptr1),y
    bcc result
    dey
    cpy #8
    bne fields
    lda #1                      ; CPY left carry set. At most one direction can be active.
directions:
    sbc (ptr1),y
    bcc result
    dey
    bpl directions
result:
    lda #0                      ; Carry is clear on rejection and set on success.
    tax
    rol
    rts
; Horizon, little-endian ego direction, control mode, little-endian score.
limits: .byte 167, 8, 0, 1, 255, 0
.endproc

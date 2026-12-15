.export _b6ValidateSavedViewFields, _b6ValidateSavedViewPayload
.import return0
.segment "CODE"

; Offsets, field widths and the flag mask are checked in stateValidation.h.
.proc _b6ValidateSavedViewPayload
    clc
    .byte $a0                   ; LDY immediate skips SEC on the payload entry.
domain:
    sec
    sta ptr1
    stx ptr1+1
    ldy #28                     ; All low flag bits are allowed.
    lda (ptr1),y
    and #$d4
    bcs domainFields

    ldy #10                     ; Fold both saved pointers into the flag check.
    ora (ptr1),y
    iny
    ora (ptr1),y
    ldy #14
    ora (ptr1),y
    iny
    ora (ptr1),y
    bne invalid
    ldy #27
    lda (ptr1),y
    and #$41                    ; Only drawn or animated rows need loop and cel bounds.
    beq check
    ldy #8
    lda (ptr1),y
    iny
    cmp (ptr1),y
    bcs invalid
    ldy #12
    lda (ptr1),y
    iny
    cmp (ptr1),y
    bcc check
invalid:
    jmp return0

domainFields:
    ldy #5                      ; Fold the coordinate high bytes into the flag check.
    ora (ptr1),y
    dey
    dey
    ora (ptr1),y
    bne invalid
    ldy #26
    lda (ptr1),y
    cmp #16
    bcs invalid
check:
    ldy #23
    lda (ptr1),y
    cmp #9
    bcs invalid
    iny                         ; Motion and cycle status allow only the bottom two bits.
    lda (ptr1),y
    iny
    ora (ptr1),y
    and #$fc
    bne invalid
    ldy #33                     ; Boolean fields allow only the bottom bit.
    lda (ptr1),y
    ldy #35
    ora (ptr1),y
    ldy #38
    ora (ptr1),y
    lsr
    tax
    bne invalid
    inc a
    rts
.endproc

_b6ValidateSavedViewFields = _b6ValidateSavedViewPayload::domain

; The saved table fits entirely in the first snapshot span. Compare only
; the VIEW, loop and verified counts. Resource validation covers every cel
; in the loop. A zero count is a wildcard, so only reuse that exact cel.
.segment "CODE"
.import incsp1
.export _b6SameSelection
.proc _b6SameSelection
    sta ptr1
    stx ptr1+1
    ldy #0
    lda (c_sp)
    beq done
    sta tmp1
    lda RAM_BANK
    pha
    lda #FIRST_BANK
    sta RAM_BANK
    ldy #12
    lda (ptr1),y
    iny
    ldx #3
    cmp (ptr1),y
    bcc bounded
    lda (ptr1),y
    bne restoreFalse
    inx
bounded:
    stx tmp2
    lda ptr1+1
    sta ptr2+1
    lda ptr1
prior:
    sec
    sbc #39
    sta ptr2
    bcs :+
    dec ptr2+1
:
    ldx tmp2
field:
    ldy offsets,x
    lda (ptr1),y
    cmp (ptr2),y
    bne different
    dex
    bpl field
    ldy #1
    bra restore
different:
    lda ptr2
    dec tmp1
    bne prior
restoreFalse:
    ldy #0
restore:
    pla
    sta RAM_BANK
    tya
done:
    ldx #0
    jmp incsp1
offsets:
    .byte 13, 9, 8, 6, 12
.endproc

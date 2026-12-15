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

; One traversal-local key covers view, loop, cel and both expected counts.
.segment "BANKRAM07"
.export _b6SameSelection
.proc _b6SameSelection
    sta ptr1
    stx ptr1+1
    lda (c_sp)
    sta ptr2
    ldy #1
    lda (c_sp),y
    sta ptr2+1
    ldx #4
compare:
    ldy offsets,x
    lda (ptr1),y
    phx
    ply
    cmp (ptr2),y
    bne changed
    dex
    bpl compare
    lda #1
    bra done
changed:
    sta (ptr2),y
    dex
    bmi different
    ldy offsets,x
    lda (ptr1),y
    phx
    ply
    bra changed
different:
    lda #0
done:
    ldx #0
    jmp incsp2
offsets:
    .byte 6, 8, 9, 12, 13
.endproc

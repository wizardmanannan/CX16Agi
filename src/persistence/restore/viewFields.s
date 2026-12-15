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

.import _b6ValidateViewSelection
.export _b6ValidateSavedViews

.export _b6InspectSavedViews
_b6InspectSavedViews:
    ldy #$80                    ; Payload pass checks serialized fields only.
    bra scanViews

; The whole table fits in span one. Only a new resource selection needs
; to leave that bank. ptr1 walks the rows and tmp3 counts validated rows.
.proc _b6ValidateSavedViews
    ldy #0
scan:
    sty tmp3
    ldy RAM_BANK
    phy
    ldy #FIRST_BANK
    sty RAM_BANK
row:
    bit tmp3
    bpl domain
    jsr _b6ValidateSavedViewPayload
    cmp #0
    bne next
    bra finish
domain:
    jsr _b6ValidateSavedViewFields
    cmp #0
    beq finish
    ldy #9
    lda (ptr1),y
    beq idle
    jsr sameSelection
    bcs selected
    jsr checkResource
    cmp #0
    beq finish
selected:
    ldy #13
    lda (ptr1),y
    bne next
idle:
    ldy #27
    lda (ptr1),y
    and #$41
    bne invalid
next:
    inc tmp3
    lda tmp3
    and #$7f
    cmp #20
    beq valid
    lda ptr1
    adc #39                     ; CPY cleared carry for all remaining rows.
    ldx ptr1+1
    bcc row
    inx
    bra row
invalid:
    lda #0
    bra finish
valid:
    lda #1
finish:
    ply
    sty RAM_BANK
    ldx #0
    rts

; Preserve the cursor across the cc65 call. Stack arguments from nearest
; to farthest are x, addToPic, cels, loops, cel, loop and view. Y coordinate
; is the fastcall argument. Both coordinates and addToPic are zero.
checkResource:
    lda tmp3
    pha
    lda ptr1
    pha
    lda ptr1+1
    pha
    ldy #7
    jsr subysp
    ldx #4
arg:
    ldy fields,x
    lda (ptr1),y
    ldy slots,x
    sta (c_sp),y
    dex
    bpl arg
    lda #0
    sta (c_sp)
    ldy #1
    sta (c_sp),y
    ldy #<.bank(_b6ValidateViewSelection)
    sty RAM_BANK
    jsr _b6ValidateViewSelection
    ldy #FIRST_BANK
    sty RAM_BANK
    plx
    stx ptr1+1
    plx
    stx ptr1
    plx
    stx tmp3
    rts
slots:  .byte 2, 3, 5, 6, 4

; Earlier rows have already passed resource validation. A zero cel count
; is a wildcard, so only the exact checked cel can reuse that result.
sameSelection:
    lda tmp3
    beq miss
    sta tmp1
    ldy #12
    lda (ptr1),y
    iny
    ldx #3
    cmp (ptr1),y
    bcc bounded
    lda (ptr1),y
    bne miss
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
    ldy fields,x
    lda (ptr1),y
    cmp (ptr2),y
    bne different
    dex
    bpl field
    rts                         ; Last equal comparison set carry.
different:
    lda ptr2
    dec tmp1
    bne prior
miss:
    clc
    rts
fields: .byte 13, 9, 8, 6, 12
.endproc
scanViews = _b6ValidateSavedViews::scan

.export _b6ValidateSavedViewPayload
.import return0
.segment "CODE"

; Offsets, field widths and the flag mask are checked in stateValidation.h.
.proc _b6ValidateSavedViewPayload
    sta ptr1
    stx ptr1+1
    ldy #28                     ; All low flag bits are allowed.
    lda (ptr1),y
    and #$d4
    ldy #5                      ; Fold the coordinate high bytes into the flag check.
    ora (ptr1),y
    dey
    dey
    ora (ptr1),y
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
    beq domainFields
    ldy #8
    lda (ptr1),y
    iny
    cmp (ptr1),y
    bcs invalid
    ldy #12
    lda (ptr1),y
    iny
    cmp (ptr1),y
    bcc domainFields
invalid:
    jmp return0

domainFields:
    ldy #26
    lda (ptr1),y
    cmp #16
    bcs invalid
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

.segment "BANKRAM0B"
.import _b6ProbeViewSelection, incsp5
.export _b6ValidateViewSelection

; A/X is NULL for VIEW rows. During journal inspection the stamp key
; shares stack offsets 2..4 (cel, loop, VIEW). Coordinates are checked
; separately on every hit. A failed probe stops the walk immediately.
.proc _b6ValidateViewSelection
    cpx #0
    beq probe                   ; The software stack is above zero page.
    sta ptr1
    stx ptr1+1
    lda (ptr1)                  ; No width until the first successful probe.
    beq replace
    ldy #4
compare:
    lda (c_sp),y
    cmp (ptr1),y
    bne update
    dey
    cpy #2
    bcs compare
    tya                         ; Y = 1.
    ldx #0
    jmp incsp5
replace:
    ldy #4
copy:
    lda (c_sp),y
update:
    sta (ptr1),y
    dey
    cpy #2
    bcs copy
    lda ptr1
probe:
    jmp _b6ProbeViewSelection
.endproc

.segment "CODE"
.export _b6ValidateSavedViews

; The whole table fits in span one. Only a new resource selection needs
; to leave that bank. ptr1 walks the rows and tmp3 counts validated rows.
.proc _b6ValidateSavedViews
    stz tmp3
    ldy RAM_BANK
    phy
    ldy #FIRST_BANK
    sty RAM_BANK
row:
    jsr _b6ValidateSavedViewPayload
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
; to farthest are cels, loops, cel, loop and view. A/X passes NULL because
; only picture stamps need the selected dimensions.
checkResource:
    lda tmp3
    pha
    lda ptr1
    pha
    lda ptr1+1
    pha
    ldy #5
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
    tax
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
slots:  .byte 0, 1, 3, 4, 2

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

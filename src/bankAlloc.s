.setcpu "65C02"
.importzp ptr1, ptr2, tmp1, tmp2
.import popax, _allocationArray
.export _b10TryBankedAlloc, _b10BankedDealloc, _b10ResetSlots

.segment "BANKRAM10"

; All banks of one class share one address table. The first two classes
; occupy a single bank each, so only the last 103 slots need bank numbers.
firstBank = $13
count = 233
sizesLo: .lobytes 100, 160, 1600, 4000, 8000
sizesHi: .hibytes 100, 160, 1600, 4000, 8000
starts:  .byte 0, 80, 130, 190, 214
limit:   .byte 0   ; Exclusive slot limit, set at reset (bank $3f may be reserved).
banks:
.repeat 60, i
    .byte $15 + i / 5
.endrepeat
.repeat 24, i
    .byte $21 + i / 2
.endrepeat
.repeat 19, i
    .byte $2d + i
.endrepeat

; First global slot and address-table bias for each bank.
.macro bankRows base, stride, n, offset
    .repeat n, i
        .byte base + stride * i - offset
    .endrepeat
.endmacro
first:
    .byte 0, 80
    bankRows 130, 5, 12, 0
    bankRows 190, 2, 12, 0
    bankRows 214, 1, 19, 0
    .byte count
bias:
    .byte 0, 0
    bankRows 130, 5, 12, 130
    bankRows 190, 2, 12, 135
    bankRows 214, 1, 19, 137

.macro addresses size, shift
    .repeat 8000 / size, i
        .byte <(($a000 + i * size) >> shift)
    .endrepeat
.endmacro
.macro column shift
    addresses 100, shift
    addresses 160, shift
    addresses 1600, shift
    addresses 4000, shift
    addresses 8000, shift
.endmacro
high: column 8
low:  column 0

; Lower bounds remain valid when the loading screen borrows a free slot.
cursor: .res 5, count

.proc _b10ResetSlots
    sta limit
    ldx #4
:
    lda starts,x
    sta cursor,x
    dex
    bpl :-
    ldx limit
:
    stz _allocationArray-1,x
    dex
    bne :-
    rts
.endproc

; Borrow the highest free bank only when gameplay retains a large slot.
; The cursor is a lower bound, including after out-of-order releases.
.export _b10BorrowLoadingBank
.proc _b10BorrowLoadingBank
    ldx limit
    ldy #0
scan:
    cpx cursor+4
    beq unavailable
    dex
    lda _allocationArray,x
    bne scan
    cpy #0
    bne claim
    txa
    tay
    bra scan
claim:
    lda #1
    sta _allocationArray,y
    lda banks-130,y
    ldx #0
    rts
unavailable:
    lda #0
    tax
    rts
.endproc

; A/X = output bank pointer. Consume the signed size even on failure.
.proc _b10TryBankedAlloc
    sta ptr1
    stx ptr1+1
    jsr popax
    sta ptr2
    stx ptr2+1
    txa
    bmi fail
    ora ptr2
    beq fail
    lda ptr1
    ora ptr1+1
    beq fail
    lda limit
    beq fail
    ldx #0
area:
    lda sizesLo,x
    cmp ptr2
    lda sizesHi,x
    sbc ptr2+1
    bcc next
    ldy cursor,x
scan:
    tya
    cmp starts+1,x
    beq full
    lda _allocationArray,y
    beq claim
    iny
    bra scan
full:
    sta cursor,x
next:
    inx
    cpx #5
    bne area
fail:
    lda #0
    tax
    rts
claim:
    lda #1
    sta _allocationArray,y
    tya
    ina
    sta cursor,x
    lda #firstBank
    cpy #80
    bcc mapped
    ina
    cpy #130
    bcc mapped
    lda banks-130,y
mapped:
    sta (ptr1)
    tax
    tya
    sec
    sbc bias-firstBank,x
    tay
    ldx high,y
    lda low,y
    rts
.endproc

; Binary search just the selected bank. Only an exact live slot can be
; released. ROR includes the carry from the sum of the two bounds.
.proc _b10BankedDealloc
    sta tmp1
    jsr popax
    sta ptr1
    stx ptr1+1
    ldx tmp1
    cpx #firstBank
    bcc fail
    cpx #$40
    bcs fail
    lda first-firstBank,x
    sta tmp2
    lda first+1-firstBank,x
    sta ptr2
    lda bias-firstBank,x
    sta ptr2+1
search:
    lda ptr2
    cmp tmp2
    beq fail
    clc
    adc tmp2
    ror
    tax
    sec
    sbc ptr2+1
    tay
    lda ptr1+1
    cmp high,y
    bne order
    lda ptr1
    cmp low,y
    beq found
order:
    bcc lower
    inx
    stx tmp2
    bra search
lower:
    stx ptr2
    bra search
found:
    cpx limit
    bcs fail
    lda _allocationArray,x
    beq fail
    stz _allocationArray,x
    txa
    ldy #5
:
    dey
    cmp starts,y
    bcc :-
    cmp cursor,y
    bcs :+
    sta cursor,y
:
    lda #1
    ldx #0
    rts
fail:
    lda #0
    tax
    rts
.endproc

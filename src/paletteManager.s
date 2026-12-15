; Slots 0..3 are fixed. Only the prefix below used owns a palette.
; The wrapped calls enter with bank $0F already mapped.
.importzp ptr1, tmp1, tmp2
.import popax
.export _bFInitPaletteManager, _bFGetPalette, _bFRemoveLastPalette

.pushseg
.segment "BANKRAM0F"
.scope palette
base = 4
capacity = 16 - base
used:   .byte 0
lowId:  .res capacity
highId: .res capacity

init:
    stz used
    rts

remove:
    lda used
    beq :+
    dec used
:
    rts

; Result pointer in A/X, 16-bit ID on the cc65 stack.
get:
    sta ptr1
    stx ptr1+1
    jsr popax
    sta tmp1
    stx tmp2
    ora tmp2
    beq background
    ldx used
scan:
    dex
    bmi claim
    lda lowId,x
    cmp tmp1
    bne scan
    lda highId,x
    cmp tmp2
    bne scan
    lda #1                      ; AlreadyAllocated
    bra slot
claim:
    ldx used
    cpx #capacity
    beq full
    lda tmp1
    sta lowId,x
    lda tmp2
    sta highId,x
    inc used
    lda #0                      ; Allocated
slot:
    sta (ptr1)
    txa
    clc
    adc #base
    ldx #0
    rts
full:
    lda #2                      ; FailToAllocate
    bra noSlot
background:
    lda #1
noSlot:
    sta (ptr1)
    ldx #0
    txa
    rts
.endscope
_bFInitPaletteManager = palette::init
_bFRemoveLastPalette = palette::remove
_bFGetPalette = palette::get
.popseg

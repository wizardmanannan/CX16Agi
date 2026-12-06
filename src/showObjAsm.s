.include "x16.inc"

.ifndef SHOWOBJ_INC
SHOWOBJ_INC = 1

.segment "BANKRAM11"

; The normal update queue holds at most 36 sprites. Reserve the final 16
; hardware slots for show.obj, enough for a full 160x168 AGI image.
MAX_SHOW_OBJ_SPLIT_SPRITES = 16
SHOW_OBJ_ATTRIBUTE_ADDRESS = $20000 - MAX_SHOW_OBJ_SPLIT_SPRITES * 8

; VRAM addresses >> 5, one 16-bit entry per Vera slot. Filled by C;
; written here as sprite attrs 0–1.
_b11ShowObjSpriteAddressShifted: .res 2 * MAX_SHOW_OBJ_SPLIT_SPRITES
; Sprite attr 7: H-size << 6 | W-size << 4 | palette. Packed in C.
_b11ShowObjSprAttr7: .byte $0
; Pixel position of the first source piece.
_b11ShowObjX: .word $0
_b11ShowObjY: .byte $0
; Number of pieces, columns, and horizontal hardware flip.
_b11VeraSlots: .byte $0
.export _b11ShowObjColumns, _b11ShowObjFlip
_b11ShowObjColumns: .byte $0
_b11ShowObjFlip: .byte $0
showObjStartX: .word $0
showObjColumn: .byte $0
showObjAddressBytes: .byte $0


; Program the show.obj sprite attributes from the C globals.
; Entered via b6SetAndWaitForIrqState(SHOW_OBJ).
b11ShowObjIrqHandler:
lda _b11VeraSlots
beq @return
cmp #MAX_SHOW_OBJ_SPLIT_SPRITES + 1
bcs @return
asl
sta showObjAddressBytes
lda _b11ShowObjColumns
beq @return
lda _b11ShowObjX
sta showObjStartX
lda _b11ShowObjX + 1
sta showObjStartX + 1
stz showObjColumn
bra @start
@return:
rts
@start:
SET_VERA_ADDRESS_IMMEDIATE SHOW_OBJ_ATTRIBUTE_ADDRESS, #$0,#$1

ldy #$0
@slotsLoop:
; Attrs 0–1: sprite data address (already >> 5).
lda _b11ShowObjSpriteAddressShifted,y
sta VERA_data0
lda _b11ShowObjSpriteAddressShifted + 1,y
sta VERA_data0
; Attrs 2–3: 16-bit X of this slot.
lda _b11ShowObjX
sta VERA_data0
lda _b11ShowObjX + 1
sta VERA_data0
; Attrs 4–5: Y (8-bit) + Y high = 0.
lda _b11ShowObjY
sta VERA_data0
stz VERA_data0
; Attr 6: enabled on top, preserving horizontal mirror.
lda _b11ShowObjFlip
and #1
ora #$C
sta VERA_data0
; Attr 7: size bits + palette from C.
lda _b11ShowObjSprAttr7
sta VERA_data0

@increment:
iny
iny

cpy showObjAddressBytes
beq @end

inc showObjColumn
lda showObjColumn
cmp _b11ShowObjColumns
bne @nextColumn
stz showObjColumn
lda showObjStartX
sta _b11ShowObjX
lda showObjStartX + 1
sta _b11ShowObjX + 1
clc
lda _b11ShowObjY
adc #SPR_SIZE_64
sta _b11ShowObjY
bra @slotsLoop

@nextColumn:
lda _b11ShowObjFlip
beq @forward
sec
lda _b11ShowObjX
sbc #SPR_SIZE_64
sta _b11ShowObjX
lda _b11ShowObjX + 1
sbc #0
sta _b11ShowObjX + 1
bra @slotsLoop
@forward:
clc
lda _b11ShowObjX
adc #SPR_SIZE_64
sta _b11ShowObjX
lda _b11ShowObjX + 1
adc #$0
sta _b11ShowObjX + 1

jmp @slotsLoop

@end:
rts

; Disable the reserved show.obj sprites.
; Entered via b6SetAndWaitForIrqState(CLEAR_OBJ).
b11ClearObjIrqHandler:
; Start at attr 6 of the first slot (enable / z / mode).
; Increment 4 lands on attr 6 of each following 8-byte slot.
SET_VERA_ADDRESS_IMMEDIATE (SHOW_OBJ_ATTRIBUTE_ADDRESS + 6), #$0,#$4

lda #MAX_SHOW_OBJ_SPLIT_SPRITES

@loop:
stz VERA_data0          ; clear enable — sprite off
dec
bne @loop

rts

.endif

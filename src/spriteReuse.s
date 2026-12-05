; Read-only reference check for a cached sprite allocation before reusing it.
; Call with RAM bank $0E selected. The caller keeps IRQs disabled until the
; checked allocation has been transferred to its new owner.
.ifndef SPRITE_REUSE_INC
SPRITE_REUSE_INC = 1

.segment "BANKRAM0E"
.export bEIsSpriteAllocationReferenced

; Input: A/X/sreg = low/middle/high bytes of a raw, 32-byte-aligned VRAM address.
; Output: A = 1 if referenced (or the update queue is invalid), otherwise 0.
; Preserves X, Y, all zero page, RAM bank, VERA address state and IRQ state.
; N/Z describe the result; the other processor flags are preserved.
; Queue entries contain seven bytes, unlike the eight-byte hardware attributes.
.proc bEIsSpriteAllocationReferenced
    php
    sei
    cld
    phx
    phy
    sta rawLow
    stx rawMiddle
    lda #$1
    sta result                      ; Invalid input/queue fails conservatively.

    lda sreg
    cmp #$2
    bcc validHigh
    jmp finish
validHigh:
    ora rawMiddle
    ora rawLow
    bne nonzeroAddress
    jmp finish
nonzeroAddress:
    lda rawLow
    and #$1F
    beq alignedAddress
    jmp finish
alignedAddress:
    ; Encode the address in the same units as VERA sprite attributes (>> 5).
    lda rawMiddle
    asl
    asl
    asl
    sta addressLow
    lda rawLow
    lsr
    lsr
    lsr
    lsr
    lsr
    ora addressLow
    sta addressLow
    lda rawMiddle
    lsr
    lsr
    lsr
    lsr
    lsr
    sta addressHigh
    lda sreg
    asl
    asl
    asl
    ora addressHigh
    sta addressHigh

    ; The pointer bounds the written prefix, including any final terminator.
    ; The actual assembly queue reserves 256 bytes.
    sec
    lda _bESpritesUpdatedBufferPointer
    sbc #<_bESpritesUpdatedBuffer
    sta remaining
    lda _bESpritesUpdatedBufferPointer + 1
    sbc #>_bESpritesUpdatedBuffer
    sta remaining + 1
    bcc invalidQueue
    beq queueSizeValid
    cmp #$1
    bne invalidQueue
    lda remaining
    bne invalidQueue                 ; More than 256 bytes is not valid.
queueSizeValid:
    stz queueOffset
    bra nextQueuedAddress
invalidQueue:
    jmp finish

nextQueuedAddress:
    lda remaining + 1
    bne queuedAddressPresent
    lda remaining
    bne checkQueuePair
    jmp checkHardware
checkQueuePair:
    cmp #$2
    bcc invalidQueue
queuedAddressPresent:
    ldy queueOffset
    lda _bESpritesUpdatedBuffer,y
    sta compareLow
    iny
    lda _bESpritesUpdatedBuffer,y
    sta compareHigh
    ora compareLow
    bne checkCompleteRecord

    ; A terminator must be the last two bytes in the written prefix.
    lda remaining + 1
    bne invalidQueue
    lda remaining
    cmp #$2
    bne invalidQueue
    jmp checkHardware

checkCompleteRecord:
    lda remaining + 1
    bne compareQueuedAddress
    lda remaining
    cmp #$7
    bcc invalidQueue
compareQueuedAddress:
    lda compareHigh
    and #$0F                       ; Exclude the hardware color-mode bit.
    cmp addressHigh
    bne advanceQueue
    lda compareLow
    cmp addressLow
    bne advanceQueue
    jmp finish                     ; A pending update still needs this image.
advanceQueue:
    sec
    lda remaining
    sbc #$7
    sta remaining
    lda remaining + 1
    sbc #$0
    sta remaining + 1
    clc
    lda queueOffset
    adc #$7
    sta queueOffset
    bcs invalidQueue
    jmp nextQueuedAddress

checkHardware:
    lda VERA_ctrl
    sta savedControl
    stz VERA_ctrl                  ; Select address port 0 for save/scan.
    lda VERA_addr_low
    sta savedAddressLow
    lda VERA_addr_high
    sta savedAddressMiddle
    lda VERA_addr_bank
    sta savedAddressBank

    ; Disable FX during the reads, preserving its control and cache contents.
    lda #$4                        ; DCSEL 2, address port 0.
    sta VERA_ctrl
    lda VERA_fx_ctrl
    sta savedFxControl
    stz VERA_fx_ctrl
    stz VERA_ctrl

    lda #<SPRITE_ATTR_START
    sta VERA_addr_low
    lda #>SPRITE_ATTR_START
    sta VERA_addr_high
    lda #($10 | ^SPRITE_ATTR_START) ; Increment 1, VRAM bank 1.
    sta VERA_addr_bank
    ldx #128                       ; Include mouse and show.obj slots.
nextHardwareAddress:
    lda VERA_data0
    sta compareLow
    lda VERA_data0
    and #$0F
    cmp addressHigh
    bne skipHardwareAttributes
    lda compareLow
    cmp addressLow
    bne skipHardwareAttributes

    ; Matching address: check attribute 6 for nonzero Z depth.
    ; Here the low address ends in binary 010, so adding four cannot wrap.
    lda VERA_addr_low
    clc
    adc #$4
    sta VERA_addr_low
    lda VERA_data0
    and #$0C
    bne restoreVera
    lda VERA_data0                 ; Skip attribute 7 to the next sprite.
    bra nextHardwareSprite

skipHardwareAttributes:
    ; Skip bytes 2..7 without reading them.
    lda VERA_addr_low
    clc
    adc #$6
    sta VERA_addr_low
    bcc nextHardwareSprite
    inc VERA_addr_high
nextHardwareSprite:
    dex
    bne nextHardwareAddress
    stz result

restoreVera:
    lda savedAddressLow
    sta VERA_addr_low
    lda savedAddressMiddle
    sta VERA_addr_high
    lda savedAddressBank
    sta VERA_addr_bank
    lda #$4
    sta VERA_ctrl
    lda savedFxControl
    sta VERA_fx_ctrl
    lda savedControl
    sta VERA_ctrl
finish:
    ply
    plx
    plp
    lda result
    rts

rawLow:              .byte $0
rawMiddle:           .byte $0
addressLow:          .byte $0
addressHigh:         .byte $0
compareLow:          .byte $0
compareHigh:         .byte $0
remaining:           .word $0
queueOffset:         .byte $0
result:              .byte $0
savedControl:        .byte $0
savedAddressLow:     .byte $0
savedAddressMiddle:  .byte $0
savedAddressBank:    .byte $0
savedFxControl:      .byte $0
.endproc

; Release discarded images before a view change needs replacement buffers.
; An image still displayed by VERA or named in the pending update queue stays
; on the ordinary deferred-delete list. No live cache entry is considered.
; This entry is unbanked and can be called with any RAM bank selected.
.segment "CODE"
.export _collectUnreferencedSpriteGarbage
.proc _collectUnreferencedSpriteGarbage
    php
    sei
    cld
    pha
    phx
    phy
    lda RAM_BANK
    pha
    lda sreg
    pha
    lda sreg + 1
    pha
    lda sreg2
    pha
    lda sreg2 + 1
    pha
    lda BLOCKS_TO_FIND
    pha

    lda #$0D
    sta RAM_BANK
    lda _bDMarkForDeletionIndex
    cmp #NO_DELETION_SLOTS + 1
    bcc validCount
    jmp finish                     ; A damaged queue is never reclaimed.
validCount:
    sta count
    stz readIndex
    stz writeIndex
    cmp #0
    bne nextEntry
    jmp finish

nextEntry:
    ldy readIndex
    lda bDMarkedForDeletionTableLow,y
    sta addressLow
    lda bDMarkedForDeletionTableMiddle,y
    sta addressMiddle
    lda bDMarkedForDeletionTableHigh,y
    sta sreg
    lda #$0E
    sta RAM_BANK
    lda addressLow
    ldx addressMiddle
    jsr bEIsSpriteAllocationReferenced
    sta referenced
    lda #$0D
    sta RAM_BANK
    lda referenced
    bne retainEntry

    ldy readIndex
    lda bDMarkedForDeletionAllocationHeight,y
    tax
    lda bDMarkedForDeletionAllocationWidth,y
    clc
    CALC_BLOCKS_TO_ALLOCATE
    lda bDMarkedForDeletionTableHigh,y
    sta sreg
    lda bDMarkedForDeletionTableMiddle,y
    tax
    lda bDMarkedForDeletionTableLow,y
    jsr bDDeleteAllocationAsmCall
    bra advanceEntry

retainEntry:
    ldx readIndex
    ldy writeIndex
    lda bDMarkedForDeletionTableLow,x
    sta bDMarkedForDeletionTableLow,y
    lda bDMarkedForDeletionTableMiddle,x
    sta bDMarkedForDeletionTableMiddle,y
    lda bDMarkedForDeletionTableHigh,x
    sta bDMarkedForDeletionTableHigh,y
    lda bDMarkedForDeletionAllocationWidth,x
    sta bDMarkedForDeletionAllocationWidth,y
    lda bDMarkedForDeletionAllocationHeight,x
    sta bDMarkedForDeletionAllocationHeight,y
    inc writeIndex

advanceEntry:
    inc readIndex
    lda readIndex
    cmp count
    bcs done
    jmp nextEntry
done:
    lda writeIndex
    sta _bDMarkForDeletionIndex

finish:
    pla
    sta BLOCKS_TO_FIND
    pla
    sta sreg2 + 1
    pla
    sta sreg2
    pla
    sta sreg + 1
    pla
    sta sreg
    pla
    sta RAM_BANK
    ply
    plx
    pla
    plp
    rts

count:          .byte 0
readIndex:      .byte 0
writeIndex:     .byte 0
addressLow:     .byte 0
addressMiddle:  .byte 0
referenced:     .byte 0
.endproc

.endif

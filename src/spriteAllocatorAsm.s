; SpriteMemoryManager.asm
; Manages allocation and deallocation of sprite VRAM blocks on the Commander X16

.ifndef SPRITE_MEMORY_MANAGER_NEW_INC       ; Include guard start
SPRITE_MEMORY_MANAGER_NEW_INC = 1           ; Define guard to prevent re-inclusion
.importzp       sp                          ; Use zero-page stack pointer register

VRAM_START = $EA00        ; Base VRAM address for sprite data
VRAM_SIZE = 69120         ; Total VRAM bytes available for sprites
BLOCK_SIZE = 32           ; Size of one 8×8 sprite block (bytes)
TOTAL_REAL_BLOCKS = (VRAM_SIZE / BLOCK_SIZE)  ; Total actual blocks we have to allocate 
TOTAL_BLOCKS = 2304       ; The number of block MUST be a multiple of 256, so this number is the total number of usable blocks rounded up to the next factor of 256.
SPRITE_ALLOC_TERMINATOR = $FF  ; Terminator value in allocation table.
FAST_LOOKUP_SIZE = 130     ; Fast lookup table length for block counts

BLOCKS_TO_FIND = sreg2


; The foreground scan makes no calls, and IRQ handlers leave sreg alone.
; Both search exits clear this byte for the 32-bit C result.
SEARCH_PAGES_LEFT = sreg + 1

.segment "BANKRAM0E"
ZP_WIDTH = ZP_TMP_24 ;Starting from 3 as allocate functions use one tmp ZP
ZP_HEIGHT = ZP_TMP_24 + 1
ZP_NUMBER_TO_ALLOCATE = ZP_TMP_25
ZP_ARRAY_COUNTER = ZP_TMP_25 + 1
MAX_BULK_ALLOCATED_SIZE = 256
;Puts the returned memory addresses into the _bEBulkAllocatedAddresses buffer. Note as the lower byte is always zero only the high and middle bytes (in that order) are pushed onto the stack
;boolean bEAllocateSpriteMemoryBulk(SpriteAllocationSize width, SpriteAllocationSize height, byte number);
_bEBulkAllocatedAddresses: .res MAX_BULK_ALLOCATED_SIZE, $0
_bEAllocateSpriteMemoryBulk:
sta ZP_NUMBER_TO_ALLOCATE ;Save the number of sprites to allocate
jsr popax
sta ZP_HEIGHT ;Save the size of the allocation
stx ZP_WIDTH

bEAllocateSpriteMemoryBulkAsm:

stz ZP_ARRAY_COUNTER

@loop:
lda ZP_WIDTH
ldx ZP_HEIGHT
TRAMPOLINE #$D, bDFindFreeVramBlock
ldy ZP_ARRAY_COUNTER
sta _bEBulkAllocatedAddresses,y

lda #$0
sta _bEBulkAllocatedAddresses + 3,y ;Forth byte is always zero, this means we can use a long in C to store the result

txa
sta _bEBulkAllocatedAddresses + 1,y 
lda sreg
sta _bEBulkAllocatedAddresses + 2,y

bne @incrementCounter ;If at least one byte is not zero we know that we have a result back
txa 
bne @incrementCounter
lda _bEBulkAllocatedAddresses,y
bne @incrementCounter
bra @returnFail ;If the high byte is zero and the middle byte is also zero then we have failed to allocate, due lack of memory

@incrementCounter:
iny
iny
iny
iny
sty ZP_ARRAY_COUNTER

dec ZP_NUMBER_TO_ALLOCATE
beq @return
jmp @loop


@return:
lda #$1
rts

@returnFail:
lda #$0
rts


.segment "BANKRAM0D"                      ; Main code segment in banked RAM


.pushseg
.segment "SPRITEWORK"
_bDSpriteAllocTable: .res TOTAL_REAL_BLOCKS
bDSpriteAllocTableTerminator: .res 1
_bDBlocksBySizeFastLookup: .res FAST_LOOKUP_SIZE
.popseg
stopBeingOptimistic = _bDSpriteAllocTable + TOTAL_REAL_BLOCKS - 65

; Only legal width/height sums are indexed. Adjacent entries absorb carry.
.export _bDInitSpriteMemoryManager, _bDResetSpriteMemoryManager
_bDInitSpriteMemoryManager:
    .repeat 4, w
        .repeat w+1, h
            lda #(1 << (w+h))
            sta _bDBlocksBySizeFastLookup + (8 << w) + (8 << h)
            sta _bDBlocksBySizeFastLookup + (8 << w) + (8 << h) + 1
        .endrepeat
    .endrepeat
_bDResetSpriteMemoryManager:
    ldx #0
@pages:
    .repeat >TOTAL_REAL_BLOCKS, page
        stz _bDSpriteAllocTable + page*256,x
    .endrepeat
    inx
    bne @pages
    ldx #<TOTAL_REAL_BLOCKS
@tail:
    dex
    stz _bDSpriteAllocTable + (TOTAL_REAL_BLOCKS & $ff00),x
    bne @tail
    lda #SPRITE_ALLOC_TERMINATOR
    sta bDSpriteAllocTableTerminator
    stz _bDMarkForDeletionIndex
    jsr _bDResetSpriteTablePointer
    jmp _bDReenableOptimisticMode

; Macro: Calculate blocks needed based on size code in X (sreg)
.macro CALC_BLOCKS_TO_ALLOCATE
    stx sreg                     ; Save size code to sreg
    adc sreg                     ; Double size code (size*2)
    tax                          ; X = Width + Height
    lda _bDBlocksBySizeFastLookup, x ; Load block count
    sta BLOCKS_TO_FIND           ; Store needed blocks
.endmacro

; Macro: Reset pointer to start of allocation table
.macro RESET_SPRITE_TABLE_POINTER
    lda #<_bDSpriteAllocTable      ; Low byte of table start address
    sta findFreeVRamLowByteLoop + 1 ; Set low pointer
    lda #>_bDSpriteAllocTable      ; High byte
    sta findFreeVRamLowByteLoop + 2 ; Set high pointer
.endmacro

;C Label For Function below:
;unsigned long bDFindFreeVramBlock(SpriteAllocationSize width, SpriteAllocationSize height);
;Used only by tests transforms the arguments to be conformant to the assm label
_bDFindFreeVramBlock:
    pha                           ; Save A
    jsr popa                      ; Pull low return address byte into A
    plx                           ; Restore X

; Function: bDFindFreeVramBlock
; Finds first fit of contiguous free blocks and marks them occupied
; Input: X / sreg = width/height
; Output: A/X/sreg = VRAM block start address
; Optimistic mode is active by default when the memory hasn't being filled yet, we can freely allocate to the neighbouring block
bDFindFreeVramBlock:
    CALC_BLOCKS_TO_ALLOCATE       ; Determine BLOCKS_TO_FIND
    tax                          ; CALC leaves the count in A
    dex                           ; Zero-based count
    findFirstFreeVRamBlock_optimisticSkip: ;If we are in optimistic mode skip straight to allocate
     bra findFirstFreeVRamBlock_occupy ;This code is dynamically turned into NOP if we are not in optimistic mode

    ldy BLOCKS_TO_FIND            ; Initialize consecutive counter
    lda #>TOTAL_BLOCKS            ; High byte
    sta SEARCH_PAGES_LEFT

findFirstFreeVRamBlock_highByteLoop:
    ldx #$0                        ; Start at table offset 0

findFirstFreeVRamBlock_lowByteLoop_DebugPoint:
findFreeVRamLowByteLoop:
    lda _bDSpriteAllocTable, x    ; Load table entry
    bmi findFirstFreeVRamBlock_handleTerminator ; If byte>=128 (terminator marker)
    bne findFirstFreeVRamBlock_occupied ; If non-zero, block occupied

findFirstFreeVRamBlock_notOccupied:
    dey                           ; Decrement needed count
    bne findFirstFreeVRamBlock_incrementX ; Keep scanning if more needed
    jmp findFirstFreeVRamBlock_occupy ; Found enough free blocks

findFirstFreeVRamBlock_occupied:
    ldy BLOCKS_TO_FIND            ; Restore blocks needed count

findFirstFreeVRamBlock_incrementX:
    inx                           ; Move to next entry
    bne findFirstFreeVRamBlock_lowByteLoop_DebugPoint ; Loop within low page

    ; End of low page: increment high pointer
    inc findFreeVRamLowByteLoop + 2

findFirstFreeVRamBlock_highByteCheckLoop:
    dec SEARCH_PAGES_LEFT         ; Count page transitions and table restarts
    bmi findFirstFreeVRamBlock_endFail ; Fail if exhausted
    bra findFirstFreeVRamBlock_highByteLoop ; Continue scanning

findFirstFreeVRamBlock_endFail:
    stz sreg                      ; Return 0 on failure
    stz sreg + 1
    lda #$0
    ldx #$0
    rts                           ; Return

findFirstFreeVRamBlock_handleTerminator:
    ldy BLOCKS_TO_FIND            ; On terminator, restart scanning
    RESET_SPRITE_TABLE_POINTER    ; Reset pointer to table start
    bra findFirstFreeVRamBlock_highByteCheckLoop ; Retry

; Mark the blocks as occupied and calculate VRAM address
findFirstFreeVRamBlock_occupy:
;Step 1: Calculate addresses for occupation and next search
    clc
    txa
    adc findFreeVRamLowByteLoop + 1 ; Add x to the to this value this will mean we start from here next time we search (Note we also need to add one as well that is done futher on otherwise we will be searching from the point we just allocated)
    sta findFreeVRamLowByteLoop + 1 ; Update pointer
    sta findFirstFreeVRamBlock_occupyLoop + 1 ;We use this when calculating the address of the LAST block we are allocating at the point of this label and it will be the same address as above
    lda #$0
    adc findFreeVRamLowByteLoop + 2 ; Compute high byte of table offset
    sta findFreeVRamLowByteLoop + 2
    sta findFirstFreeVRamBlock_occupyLoop + 2 ; Save for loop

    lda BLOCKS_TO_FIND            ; Blocks to occupy
    dec                           ; Count-1 for loop
    sta sreg                      ; Store in sreg

    sec                           ; Prepare for subtract
    lda findFirstFreeVRamBlock_occupyLoop + 1 ; Loop low pointer ;Go to the first block we are allocating by subtracting from the last block the number of blocks minus 1
    sbc sreg                      ; Subtract offset
    sta findFirstFreeVRamBlock_occupyLoop + 1 ; Adjust pointer to start
    lda findFirstFreeVRamBlock_occupyLoop + 2 ; High pointer
    sbc #$0
    sta findFirstFreeVRamBlock_occupyLoop + 2

    lda #$1                       ; Value to mark occupied ;Mark all of the blocks are occupied
    ldy BLOCKS_TO_FIND            ; Number of blocks
    dey                           ; Count-1

;Step 2: Occupy
findFirstFreeVRamBlock_occupyLoop:
    sta _bDSpriteAllocTable, y    ; Mark table entry
    dey
    bpl findFirstFreeVRamBlock_occupyLoop ; Loop

    inc findFreeVRamLowByteLoop + 1 ; Advance pointer past span
    bne findFirstFreeVRamBlock_calculateAddress ; If low didn't wrap
    inc findFreeVRamLowByteLoop + 2 ; Carry to high

; Compare the whole address. A page crossing may leave a smaller low byte.
findFirstFreeVRamBlock_calculateAddress:
    lda findFreeVRamLowByteLoop + 2
    cmp #>stopBeingOptimistic
    bcc @address
    bne @disable
    lda findFreeVRamLowByteLoop + 1
    cmp #<stopBeingOptimistic
    bcc @address
@disable:
    lda #NOP_IMP
    sta findFirstFreeVRamBlock_optimisticSkip
    sta findFirstFreeVRamBlock_optimisticSkip + 1
@address:
    ; Include the VRAM base in the subtraction. The 12-bit block number
    ; splits into bit 11, bits 3..10 and bits 0..2 shifted left five.
    bias = _bDSpriteAllocTable - SPRITE_START / BLOCK_SIZE
    sec
    lda findFirstFreeVRamBlock_occupyLoop + 1
    sbc #<bias
    tay
    sta sreg+1
    lda findFirstFreeVRamBlock_occupyLoop + 2
    sbc #>bias
    .repeat 3
        lsr
        ror sreg+1
    .endrepeat
    sta sreg
    ldx sreg+1
    stz sreg+1
    tya
    .repeat 5
        asl
    .endrepeat
    rts

_bDResetSpriteTablePointer:
    stz overflowPending
    RESET_SPRITE_TABLE_POINTER    ; Reset scanning pointer
    rts

; Re-enable optimistic skipping logic
_bDReenableOptimisticMode:
    lda #BRA_ABS
    sta findFirstFreeVRamBlock_optimisticSkip ; Restore branch opcode
    lda #findFirstFreeVRamBlock_occupy - findFirstFreeVRamBlock_optimisticSkip - 2 ; Compute relative jump
    sta findFirstFreeVRamBlock_optimisticSkip + 1
    rts

; Function: _bDDeleteAllocation
; Frees previously allocated blocks by clearing table entries
_bDDeleteAllocation:
    sta sreg                
    jsr popa ; width a                      
    ldx sreg ;height x                      

    CALC_BLOCKS_TO_ALLOCATE       ; Compute number of blocks to free

    jsr popa                      ; Discard extra
    sta sreg + 1 ;low sreg +1                 ; Save low of block count
    jsr popax                     ; Pull high of block count into X
    stx sreg ;high sreg                      ; Save high
    tax ;mid x                           ; Move mid to X
    lda sreg + 1                  ; Load low count
    tay                          ; Move to Y
    jsr popa                      ; Discard
    tya ;low a                          ; Restore Y

    jsr allocationPointer
    ldy BLOCKS_TO_FIND
    jmp clearBlocks

; A/X/sreg holds a 32-byte aligned VRAM address. Convert once, while
; enqueueing, so the collector needs only a table pointer and count.
allocationPointer:
    .assert <SPRITE_START = 0, error, "page-aligned sprite base"
    tay
    txa
    sec
    sbc #>SPRITE_START
    tax
    lda sreg
    sbc #0
    lsr
    txa
    ror
    tax
    tya
    ror
    .repeat 4
        tay
        txa
        lsr
        tax
        tya
        ror
    .endrepeat
    clc
    adc #<_bDSpriteAllocTable
    sta sreg
    txa
    adc #>_bDSpriteAllocTable
    sta sreg+1
    rts

clearBlocks:
    lda #0
storeBlocks:
    ; Legal spans are powers of two. Batch large clears in groups of eight.
    cpy #8
    bcc @single
@octet:
    .repeat 8
        dey
        sta (sreg),y
    .endrepeat
    bne @octet
    rts
@single:
    dey
    sta (sreg),y
    bne @single
    rts

NO_DELETION_SLOTS = 100
.pushseg
.segment "SPRITEWORK"
deleteLow: .res NO_DELETION_SLOTS
deleteHigh: .res NO_DELETION_SLOTS
deleteCount: .res NO_DELETION_SLOTS
.popseg
_bDMarkForDeletionIndex: .byte 0
overflowPending: .byte 0

.macro MARK_FOR_DELETION ALLOCATION_WIDTH, ALLOCATION_HEIGHT
    sty sreg
    jsr allocationPointer
    lda ALLOCATION_WIDTH
    clc
    adc ALLOCATION_HEIGHT
    jsr queueSprite
.endmacro

_bDMarkForDeletion:
    jsr allocationPointer
    jsr popax
    stx sreg2
    clc
    adc sreg2
queueSprite:
    tax
    lda _bDBlocksBySizeFastLookup,x
    ldx _bDMarkForDeletionIndex
    cpx #NO_DELETION_SLOTS
    bcs @defer
    sta deleteCount,x
    lda sreg
    sta deleteLow,x
    lda sreg+1
    sta deleteHigh,x
    inc _bDMarkForDeletionIndex
    rts
@defer:
    ; The allocator treats 2 as occupied until end of frame. Only a
    ; saturated queue pays for scanning the table at collection time.
    tay
    lda #2
    sta overflowPending
    jmp storeBlocks

_bDRunSpriteGarbageCollector:
    ldx _bDMarkForDeletionIndex
    beq @done
@next:
    dex
    lda deleteLow,x
    sta sreg
    lda deleteHigh,x
    sta sreg+1
    ldy deleteCount,x
    jsr clearBlocks
    txa
    bne @next
    stz _bDMarkForDeletionIndex
    lda overflowPending
    beq @done
    stz overflowPending
    lda #<_bDSpriteAllocTable
    sta sreg
    lda #>_bDSpriteAllocTable
    sta sreg+1
    ldy #0
    ldx #>TOTAL_REAL_BLOCKS
@scan:
    lda (sreg),y
    cmp #2
    bne :+
    lda #0
    sta (sreg),y
:
    iny
    bne @tail
    inc sreg+1
    dex
@tail:
    cpx #0
    bne @scan
    cpy #<TOTAL_REAL_BLOCKS
    bne @scan
@done:
    rts

.endif                            ; End include guard

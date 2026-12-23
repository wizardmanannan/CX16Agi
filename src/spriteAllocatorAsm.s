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

; Keep this build-time override consistent with spriteAllocator.h.
.ifndef SPRITE_MEMORY_LOW_BLOCKS
SPRITE_MEMORY_LOW_BLOCKS = 512 ; Warn at or below 16 KiB free.
.endif
.assert SPRITE_MEMORY_LOW_BLOCKS >= 0 .and SPRITE_MEMORY_LOW_BLOCKS <= $FFFF, error, "Invalid sprite memory threshold"

.segment "DATA"
; These must be available regardless of the selected RAM bank.
_spriteFreeBlocks: .word TOTAL_REAL_BLOCKS
_spriteMemoryLow: .byte $00

.segment "ZEROPAGE"                        ; Zero-page variables for speed
LAST_BLOCK_CHECKED: .byte $0    ; Index of last block checked
BLOCKS_CHECKED_COUNTER: .word $0 ; Counter to limit search iterations
BLOCKS_TO_FIND: .byte $0        ; Number of contiguous blocks requested
CONSECUTIVE_BLOCKS: .byte $0     ; Counter of consecutive free blocks found
FIRST_THREE_BYTE_ALLOC_NUMBER = 176 ; Threshold for using 3-byte VRAM addresses



.segment "BANKRAM0E"
ZP_WIDTH = ZP_TMP_24 ;Starting from 3 as allocate functions use one tmp ZP
ZP_HEIGHT = ZP_TMP_24 + 1
ZP_NUMBER_TO_ALLOCATE = ZP_TMP_25
ZP_ARRAY_COUNTER = ZP_TMP_25 + 1
MAX_BULK_ALLOCATED_SIZE = 256
MAX_BULK_ALLOCATED_SPRITES = MAX_BULK_ALLOCATED_SIZE / 4
; Returns complete 32-bit VRAM addresses in _bEBulkAllocatedAddresses.
; A failed request frees every piece allocated by that request and clears the
; result buffer. A zero-count request succeeds without allocating anything.
; Only ZP_TMP_24/25 and the allocator's own scratch are changed; ZP_TMP_28+
; belongs to the caller and must remain intact.
;boolean bEAllocateSpriteMemoryBulk(SpriteAllocationSize width, SpriteAllocationSize height, byte number);
_bEBulkAllocatedAddresses: .res MAX_BULK_ALLOCATED_SIZE, $0
_bEAllocateSpriteMemoryBulk:
sta ZP_NUMBER_TO_ALLOCATE ;Save the number of sprites to allocate
jsr popax
sta ZP_HEIGHT ;Save the size of the allocation
stx ZP_WIDTH

bEAllocateSpriteMemoryBulkAsm:

stz ZP_ARRAY_COUNTER
lda ZP_NUMBER_TO_ALLOCATE
bne @nonemptyRequest
jmp @emptyRequest
@nonemptyRequest:
cmp #MAX_BULK_ALLOCATED_SPRITES + 1
bcc @validCount
jmp @invalidRequest
@validCount:

lda ZP_WIDTH
jsr @validDimension
bcs @validWidth
jmp @invalidRequest
@validWidth:
lda ZP_HEIGHT
jsr @validDimension
bcs @loop
jmp @invalidRequest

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
; ZP_ARRAY_COUNTER counts the successful outputs before this failure. Walk
; backwards so no partially allocated cel or back buffer leaks VRAM.
lda ZP_ARRAY_COUNTER
beq @invalidRequest
@rollback:
sec
lda ZP_ARRAY_COUNTER
sbc #4
sta ZP_ARRAY_COUNTER
tay
lda _bEBulkAllocatedAddresses + 2,y
sta sreg
lda _bEBulkAllocatedAddresses + 1,y
tax
lda _bEBulkAllocatedAddresses,y
TRAMPOLINE #$D, bDDeleteAllocationAsmCall
lda ZP_ARRAY_COUNTER
bne @rollback

@invalidRequest:
jsr @clearResults
lda #0
rts

@emptyRequest:
jsr @clearResults
lda #1
rts

@clearResults:
ldx #0
lda #0
@clearLoop:
sta _bEBulkAllocatedAddresses,x
inx
bne @clearLoop
rts

@validDimension:
cmp #8
beq @valid
cmp #16
beq @valid
cmp #32
beq @valid
cmp #64
beq @valid
clc
rts
@valid:
sec
rts


.segment "BANKRAM0D"                      ; Main code segment in banked RAM

trap2: .byte $0                       ; Reserved trap byte

; Allocation table: one byte per block (0=free, 1=occupied)
_bDSpriteAllocTable: .res TOTAL_REAL_BLOCKS, $0  ; Initialize all to free
bDSpriteAllocTableTerminator: .byte SPRITE_ALLOC_TERMINATOR ; End marker
stopBeingOptimistic = _bDSpriteAllocTable + TOTAL_REAL_BLOCKS - 64 - 1 ; Optimistic skip threshold

_bDBlocksBySizeFastLookup: .res FAST_LOOKUP_SIZE ; Lookup table for sizes to block counts. The key is the width + height and the value is the number of blocks. No need to clear the carry when looking in this table because the value is duplicated in the address afterwards. See the bDBlocksBySizeFastLookup fast lookup in the C code 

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
    beq @invalidRequest
    cmp #65
    bcs @invalidRequest
    dec
    and BLOCKS_TO_FIND            ; Only nonzero powers of two are valid.
    bne @invalidRequest
    lda _spriteFreeBlocks + 1
    bne @haveCapacity
    lda _spriteFreeBlocks
    cmp BLOCKS_TO_FIND
    bcs @haveCapacity
@invalidRequest:
    jmp findFirstFreeVRamBlock_endFail
@haveCapacity:
    ldx BLOCKS_TO_FIND            ; Load blocks to find
    dex                           ; Zero-based count
    findFirstFreeVRamBlock_optimisticSkip: ;If we are in optimistic mode skip straight to allocate
     bra findFirstFreeVRamBlock_occupy ;This code is dynamically turned into NOP if we are not in optimistic mode

    ldy BLOCKS_TO_FIND            ; Initialize consecutive counter
    ldx #$0                        ; Reset X
    lda #<TOTAL_BLOCKS            ; Low byte of total blocks
    sta BLOCKS_CHECKED_COUNTER    ; Store search limit low
    lda #>TOTAL_BLOCKS            ; High byte
    sta BLOCKS_CHECKED_COUNTER + 1 ; Store high
    stz CONSECUTIVE_BLOCKS        ; Reset consecutive free blocks counter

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
    dec BLOCKS_CHECKED_COUNTER + 1 ; Decrement search limit high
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
    stz CONSECUTIVE_BLOCKS        ; Reset free counter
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

    ; Commit accounting only after marking the successful allocation.
    sec
    lda _spriteFreeBlocks
    sbc BLOCKS_TO_FIND
    sta _spriteFreeBlocks
    lda _spriteFreeBlocks + 1
    sbc #0
    sta _spriteFreeBlocks + 1
    jsr bDUpdateSpriteMemoryLow

    inc findFreeVRamLowByteLoop + 1 ; Advance pointer past span
    bne findFirstFreeVRamBlock_calculateAddress ; If low didn't wrap
    inc findFreeVRamLowByteLoop + 2 ; Carry to high

;Step 3: Calculate VRAM Address
; Work out the block number with a subtraction. The allocated block address minus the address of the first block
findFirstFreeVRamBlock_calculateAddress:
    sec                           ; Compute block index
    lda findFirstFreeVRamBlock_occupyLoop + 1 ; Low index
    sbc #<_bDSpriteAllocTable    ; Subtract table base low
    tay                           ; Save to Y
    lda findFirstFreeVRamBlock_occupyLoop + 2 ; High index
    sbc #>_bDSpriteAllocTable    ;
    tax                           ;If the block number number address is 
    stz sreg               ; High byte of result = 0
    bne findFirstFreeVRamBlock_activateHigh ;We know that are the lowest three byte block number is 176 so therefore if we have have a second byte which is non zero (block number >= 256) the high byte must be set
    cpy #FIRST_THREE_BYTE_ALLOC_NUMBER
    bcc findFirstFreeVRamBlock_multBy32

    ; Multiply index (in X/Y) by BLOCK_SIZE=32 (shift left 5 times)
findFirstFreeVRamBlock_activateHigh:
inc sreg
findFirstFreeVRamBlock_multBy32:
    .repeat 5
tya
asl
tay
txa
rol
tax
.endrepeat
   clc
tya 
adc #<SPRITE_START
tay
txa
adc #>SPRITE_START
tax
tya                          ; Return address in sreg:sreg+1

;Required by C to be set to zero as a long is four bytes but we only need 3.
stz sreg + 1

findFreeVRamStopBeingOptimisticCheckAlreadyStopped:
ldy findFirstFreeVRamBlock_optimisticSkip ;If optimistic mode is already turned off no need to waste cycles, return
cpy #NOP_IMP
beq findFreeVRamOccupyReturn

ldy findFreeVRamLowByteLoop + 2
cpy #>stopBeingOptimistic
bcc findFreeVRamOccupyReturn
bne findFreeVRamStopBeingOptimistic ; A greater high byte is already past it.

findFreeVRamStopBeingOptimisticCheckLow:
ldy findFreeVRamLowByteLoop + 1
cpy #<stopBeingOptimistic
bcs findFreeVRamStopBeingOptimistic
rts

findFreeVRamStopBeingOptimistic:
ldy #NOP_IMP ;Replace the bra with no op (2 bytes)
sty findFirstFreeVRamBlock_optimisticSkip
sty findFirstFreeVRamBlock_optimisticSkip + 1

findFreeVRamOccupyReturn:
rts
_bDResetSpriteTablePointer:
    RESET_SPRITE_TABLE_POINTER    ; Reset scanning pointer
    lda #SPRITE_ALLOC_TERMINATOR
    sta bDSpriteAllocTableTerminator
    rts

; Refresh the byte-sized warning after a committed allocation or free.
; A/X/Y are scratch for callers of this internal helper.
bDUpdateSpriteMemoryLow:
    lda _spriteFreeBlocks + 1
    cmp #>SPRITE_MEMORY_LOW_BLOCKS
    bcc @low
    bne @notLow
    lda _spriteFreeBlocks
    cmp #<SPRITE_MEMORY_LOW_BLOCKS
    bcc @low
    beq @low
@notLow:
    stz _spriteMemoryLow
    rts
@low:
    lda #1
    sta _spriteMemoryLow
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

bDDeleteAllocationAsmCall:
    ; Ignore zero/invalid spans and unaligned addresses.
    pha
    lda BLOCKS_TO_FIND
    beq @invalidPop
    cmp #65
    bcs @invalidPop
    dec
    and BLOCKS_TO_FIND
    bne @invalidPop
    pla
    pha
    and #BLOCK_SIZE - 1
    bne @invalidPop
    pla
    bra @aligned
@invalidPop:
    pla
    rts

@aligned:
    ; Subtract the pool base from the 24-bit VRAM address.
    sec
    sbc #<SPRITE_START
    tay
    txa
    sbc #>SPRITE_START
    tax
    lda sreg
    sbc #0
    bcc @invalid
    cmp #2
    bcs @invalid
    sta sreg

    ; Convert the byte offset to a block index (24-bit value / 32).
    lsr sreg
    txa
    ror
    tax
    tya
    ror
    tay
    .repeat 4
        txa
        lsr
        tax
        tya
        ror
        tay
    .endrepeat
    sty sreg2
    stx sreg2 + 1

    ; The exclusive end of the span must remain inside the real pool.
    clc
    tya
    adc BLOCKS_TO_FIND
    tay
    txa
    adc #0
    cmp #>TOTAL_REAL_BLOCKS
    bcc @inRange
    bne @invalid
    cpy #<TOTAL_REAL_BLOCKS
    bcc @inRange
    beq @inRange
@invalid:
    rts

@inRange:
    clc
    lda sreg2
    adc #<_bDSpriteAllocTable
    sta sreg
    lda sreg2 + 1
    adc #>_bDSpriteAllocTable
    sta sreg + 1

    ; A previously cleared allocation is already free. For an owned
    ; allocation the caller supplies its original size.
    lda (sreg)
    beq @return

    lda BLOCKS_TO_FIND
    cmp #16
    bcc @smallDelete

    ; The valid large sizes are 16, 32 and 64 blocks. Use a compact
    ; version of the original jump table (block count / 8 as index).
    lsr
    lsr
    lsr
    tax
    lda #0
    jmp (@clearUnrolledInstructions - 2,x)

@clearUnrolledInstructions:
    .addr @16, @32, 0, @64

@smallDelete:
    tay
    dey
    lda #0
@smallDeleteLoop:
    sta (sreg),y
    dey
    bpl @smallDeleteLoop
    bra @updateCounter

@updateCounter:
    clc
    lda BLOCKS_TO_FIND
    adc _spriteFreeBlocks
    sta _spriteFreeBlocks
    lda _spriteFreeBlocks + 1
    adc #0
    sta _spriteFreeBlocks + 1
    jmp bDUpdateSpriteMemoryLow
@return:
    rts

; Unrolled stores for large deletes. Each entry falls through to the
; smaller entry points, with exactly one store per allocated block.
@64:
    .repeat 32, I
        ldy #63 - I
        sta (sreg),y
    .endrepeat
@32:
    .repeat 16, I
        ldy #31 - I
        sta (sreg),y
    .endrepeat
@16:
    .repeat 16, I
        ldy #15 - I
        sta (sreg),y
    .endrepeat
    jmp @updateCounter


NO_DELETION_SLOTS = 100

bDMarkedForDeletionTableLow: .res NO_DELETION_SLOTS
bDMarkedForDeletionTableMiddle: .res NO_DELETION_SLOTS
bDMarkedForDeletionTableHigh: .res NO_DELETION_SLOTS
bDMarkedForDeletionAllocationWidth: .res NO_DELETION_SLOTS
bDMarkedForDeletionAllocationHeight: .res NO_DELETION_SLOTS


;
.macro MARK_FOR_DELETION ALLOCATION_WIDTH, ALLOCATION_HEIGHT ;To be used in assembler as it is faster than calling the method below
.local @end
sty sreg

ldy _bDMarkForDeletionIndex
cpy #NO_DELETION_SLOTS
bcs @end

sta bDMarkedForDeletionTableLow,y
txa
sta bDMarkedForDeletionTableMiddle,y
lda sreg
sta bDMarkedForDeletionTableHigh,y

lda ALLOCATION_WIDTH
sta bDMarkedForDeletionAllocationWidth,y

lda ALLOCATION_HEIGHT
sta bDMarkedForDeletionAllocationHeight,y

iny
sty _bDMarkForDeletionIndex

@end:
.endmacro

;void bDMarkForDeletion(SpriteAllocationSize width, SpriteAllocationSize height, VeraSpriteAddress addr)
_bDMarkForDeletion:
ldy _bDMarkForDeletionIndex
cpy #NO_DELETION_SLOTS
bcs @fullRoutine

sta bDMarkedForDeletionTableLow,y
txa
sta bDMarkedForDeletionTableMiddle,y
lda sreg
sta bDMarkedForDeletionTableHigh,y

sty _bDMarkForDeletionIndex
jsr popax
ldy _bDMarkForDeletionIndex
sta bDMarkedForDeletionAllocationHeight,y
txa
sta bDMarkedForDeletionAllocationWidth,y

iny
sty _bDMarkForDeletionIndex

rts
@fullRoutine:
;jsr bDDeleteAllocationAsmCall ; Edge case for when the list is full, not ideal, as it may cause graphical glitches, but hopefully this shouldn't be called
rts

_bDMarkForDeletionIndex: .byte $0

;void bDRunSpriteGarbageCollector()
_bDRunSpriteGarbageCollector:
ldy _bDMarkForDeletionIndex
bne @stuffToDelete

@nothingToDo:
rts

@stuffToDelete:

@stuffToDeleteLoop:

lda bDMarkedForDeletionAllocationHeight - 1,y
tax
lda bDMarkedForDeletionAllocationWidth - 1,y

CALC_BLOCKS_TO_ALLOCATE 

lda bDMarkedForDeletionTableHigh - 1,y
sta sreg
lda bDMarkedForDeletionTableMiddle - 1,y
tax
lda bDMarkedForDeletionTableLow - 1,y

sty _bDMarkForDeletionIndex

jsr bDDeleteAllocationAsmCall
ldy _bDMarkForDeletionIndex
dey
bne @stuffToDeleteLoop
@endLoop:
sty _bDMarkForDeletionIndex
rts

.endif                            ; End include guard

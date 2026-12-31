.include "x16.inc"
.include "x16.inc"

.ifndef  VIEW_INC
VIEW_INC = 1

.import _offsetOfFlags
.import _offsetOfXPos
.import _offsetOfYPos
.import _offsetOfXSize
.import _offsetOfYSize
.import _offsetOfPrevX
.import _offsetOfPrevY
.import _offsetofStopped
.import _offsetOfPriority
.import _offsetOfStepTimeCount
.import _offsetOfStepTime
.import _offsetOfStepSize
.import _offsetOfRepositioned
.import _offsetOfCurrentCel
.import _viewtab
.import _sizeOfViewTab
.import _b9PreComputedPriority
.import _horizon
.import _controlMode
.import _offsetOfNumberOfLoopsVT
.import _offsetOfCurrentLoop
.import _offsetOfNumberOfCelsVT
.import _offsetOfCycleTimeCount
.import _offsetOfCycleTime
.import _offsetOfNoAdvance
.import _offsetOfCycleStatus
.import _b9LoadCelFromViewTab
.import _bBUpdateObjects
.import _bSdPrintAllObjects
.import _spriteDebugBank
.import _var
.import _getViewTab
.import _bADetermineMovement
.import _b11GetNumberOfCels
.import _offsetOfCurrentView
.import _bETerminateSpriteBuffer
.import _agiBlit
.import _offsetOfEntryNum
.import _viewsWithSpriteMem
.import _offsetOfLoopsBank
.import _offsetOfLoops
.import _offsetOfCelsBank
.import _offsetOfCels
.import _sizeOfLoop
.import _sizeOfCel
.import _offsetOfNumberOfCels
.import _offsetOfMaxVeraSlots
.import _offsetOfAllocationWidth
.import _offsetOfAllocationHeight
.import _offsetOfViewMetadataBank
.import _viewTableMetadata
.import _offsetoOfLoopsVeraAddressesPointers
.import _offsetOfViewMetadataBank
.import _memCpyBanked
.import _sizeOfViewTableMetadata
.import _offsetOfViewNum
.import _sizeOfView
.import _loadedViews
.import _offsetOfMaxCels
.import _offsetOfNumberOfLoops
.import _offsetOfloopsVeraAddressesPointers
.import _b10BankedDealloc
.import _offsetOfVeraAddresses
.import _offsetOfBackBuffers
.import _offsetOfBackBufferSize

.ifdef SPRITE_DEBUG
.import _bSdRunNumber
.import _bSdFunctionNumber
.import _interestedRoomNumber
.endif

.segment "ZEROPAGE"
;These need to be preserved when b9LoopThroughAnimatedObjects calls something else, hence the zp
VIEW_POS_LOCAL_VIEW_TAB: .word $0
VIEW_POS_ENTRY_NUM: .byte $0
VIEW_POS_NEW_LOOP: .byte $0
LOOP_THROUGH_ANIMATED_CONDITION: .byte $0
UPDATE_OBJ_NUM_OBJS: .byte $0
UPDATE_OBJECTS_COUNTER: .byte $0
.segment "CODE"

VIEW_POS_LOCAL_VIEW_FLAGS = ZP_TMP_4
VIEW_POS_OTHER_VIEW_TAB = ZP_TMP_5
VIEW_POS_VIEW_POS_OTHER_VIEW_TAB = ZP_TMP_6
VIEW_POS_CAN_BE_HERE = ZP_TMP_7
VIEW_POS_ENTIRELY_ON_WATER = ZP_TMP_7 + 1
VIEW_POS_HIT_SPECIAL = ZP_TMP_8
VIEW_POS_WIDTH = ZP_TMP_8 + 1
VIEW_POS_FLAGS_LOW = ZP_TMP_9
VIEW_POS_COMPLETION_FLAG = ZP_TMP_9 + 1
VIEW_POS_STEP_SIZE = ZP_TMP_10
VIEW_POS_XPOS = ZP_TMP_10 + 1
VIEW_POS_YPOS = ZP_TMP_12
VIEW_POS_CEL_NUM = ZP_TMP_12 + 1
VIEW_POS_LOOP_NUM = ZP_TMP_13
VIEW_POS_THE_CEL = ZP_TMP_14 + 1
VIEW_POS_LAST_CEL = ZP_TMP_16
UPDATE_OBJ_I = ZP_TMP_16 + 1
UPDATE_OBJ_M1 = ZP_TMP_17
UPDATE_OBJ = ZP_TMP_18
UPDATE_OBJ_J = ZP_TMP_19

.segment "CODE"
.ifdef SPRITE_DEBUG
.import _bSdRunSeparator
.import _printf

debugSprites:
php
pha
phx
phy

lda RAM_BANK
pha

lda _spriteDebugBank
sta RAM_BANK
jsr _bSdPrintAllObjects

pla
sta RAM_BANK


ply
plx
pla
plp

rts
debugSpritesNextRun:
php
pha
phx
phy

lda RAM_BANK
pha

; lda _var
; sta sreg
; lda _var + 1
; sta sreg + 1
; lda (sreg)
lda $400
cmp _interestedRoomNumber
bne @exit
lda _spriteDebugBank
sta RAM_BANK

inc _bSdRunNumber
stz _bSdFunctionNumber

lda #<_bSdRunSeparator
ldx #>_bSdRunSeparator
ldy #$0 ;variadic args 0
jsr _printf

@exit:
pla
sta RAM_BANK

ply
plx
pla
plp

rts
.endif

.macro SPRITE_DEBUG
.ifdef SPRITE_DEBUG
jsr debugSprites
.endif
.endmacro
.macro SPRITE_DEBUG_NEXT_RUN
.ifdef SPRITE_DEBUG
jsr debugSpritesNextRun
.endif
.endmacro


.segment "CODE"
.scope

attributeSizetoAllocationSize: .byte 8,16,32,64
; Lookup: attribute size index (0..3) → actual pixel size (8/16/32/64)

clearMetadataLoop:
; Entry point for the per-view loop/cel cleanup (called from _bEClearMetadata)

lda #LOADED_VIEW_BANK
sta RAM_BANK
; Switch to the bank that holds the loaded view table

lda _sizeOfView
ldy VIEW_NUM
jsr mul8x8to16
; VIEW_NUM * sizeOfView → offset into loadedViews table

clc
adc #<_loadedViews
sta VIEW_ADDRESS
txa
adc #>_loadedViews
sta VIEW_ADDRESS + 1
; VIEW_ADDRESS = &loadedViews[VIEW_NUM]

ldy _offsetOfMaxVeraSlots
lda (VIEW_ADDRESS),y
sta sreg
ldy _offsetOfMaxCels
lda (VIEW_ADDRESS),y
ldy sreg
jsr mul8x8to16
sta MAX_VERA_ADDRESSES
stx MAX_VERA_ADDRESSES + 1
; MAX_VERA_ADDRESSES = maxVeraSlots * maxCels
; (total number of VERA address slots used by this view)

ldy _offsetOfLoops
lda (VIEW_ADDRESS),y
sta LOOPS_POINTER
iny
lda (VIEW_ADDRESS),y
sta LOOPS_POINTER + 1
; LOOPS_POINTER = pointer to the loop array for this view

ldy _offsetOfNumberOfLoops    ; Y = offset of NumberOfLoops
lda  (VIEW_ADDRESS),y 
tax
asl
dec
sta LOOP_BYTE_COUNTER
dex
stx NUM_LOOPS
; LOOP_BYTE_COUNTER = (numberOfLoops * 2) - 1
; NUM_LOOPS         = numberOfLoops - 1
; (used for reverse walk of the 2-byte vera-address pointers)

lda NUM_LOOPS
ldy _sizeOfLoop
jsr mul8x8to16
sta FINAL_LOOP_OFFSET
stx FINAL_LOOP_OFFSET + 1
; FINAL_LOOP_OFFSET = (numberOfLoops-1) * sizeOfLoop
; (byte offset from start of loop array to the last loop)

ldy _offsetOfMaxVeraSlots
lda  (VIEW_ADDRESS),y 
sta MAX_VERA_SLOTS
; Cache maxVeraSlots for later back-buffer clearing

ldy _offsetOfLoopsBank
lda (VIEW_ADDRESS),y
sta LOOPS_BANK
; Bank that holds the loop data

lda LOOPS_BANK
sta RAM_BANK
; Switch to the loops bank

clc
lda LOOPS_POINTER
adc FINAL_LOOP_OFFSET
sta LOOPS_POINTER
lda LOOPS_POINTER + 1
adc FINAL_LOOP_OFFSET + 1
sta LOOPS_POINTER + 1
; Point LOOPS_POINTER one past the last loop (ready for reverse walk)

lda VIEW_MD_BANK
sta RAM_BANK
; Switch to the view-metadata bank (holds the vera address pointers)

bra startLoops
; Fall into the reverse loop walk

loops:
; Step backward one loop
sec
lda LOOPS_POINTER
sbc _sizeOfLoop
sta LOOPS_POINTER
lda LOOPS_POINTER + 1
sbc #$0
sta LOOPS_POINTER + 1

startLoops:
; Process the current loop

lda LOOPS_BANK
sta RAM_BANK
; Ensure we are in the loops bank

ldy _offsetOfAllocationWidth
lda (LOOPS_POINTER),y
tax 
lda attributeSizetoAllocationSize,x
sta ALLOCATION_WIDTH
; Translate allocation-width index → pixel width

ldy _offsetOfAllocationHeight
lda (LOOPS_POINTER),y
tax 
lda attributeSizetoAllocationSize,x
sta ALLOCATION_HEIGHT
; Translate allocation-height index → pixel height

lda VIEW_MD_BANK
sta RAM_BANK
; Switch back to metadata bank to read the vera-address pointer for this loop

ldy LOOP_BYTE_COUNTER
lda (LOOP_VERA_ADDRESS_POINTER),y
sta CELS_POINTER + 1
dey 
lda (LOOP_VERA_ADDRESS_POINTER),y
sta CELS_POINTER
; Load the 2-byte pointer to the cel vera-address array for this loop
; (high byte first because we are walking the array backward)

sty LOOP_BYTE_COUNTER
; Advance the loop pointer even when this loop has no address array.

ora CELS_POINTER + 1
bne :+
jmp endCels
:
; If both bytes are zero, this loop has no cels → skip to next loop

lda MAX_VERA_ADDRESSES
sta MAX_VERA_ADDRESSES_COUNTER
lda MAX_VERA_ADDRESSES + 1
sta MAX_VERA_ADDRESSES_COUNTER + 1
ora MAX_VERA_ADDRESSES_COUNTER
beq endCels
; Count addresses, not an 8-bit byte offset: a split view's cel table
; can cross a page even when only a few cels are cached.

cels:
; Walk every 4-byte VERA address with a full 16-bit pointer.

lda VIEW_MD_BANK
sta RAM_BANK
; Ensure metadata bank is active

ldy #2
lda (CELS_POINTER),y
sta TO_DELETE_HIGH
dey
lda (CELS_POINTER),y
sta TO_DELETE_MID
dey 
lda (CELS_POINTER),y
sta TO_DELETE_LOW

clc
lda CELS_POINTER
adc #4
sta CELS_POINTER
bcc :+
inc CELS_POINTER + 1
:
lda TO_DELETE_LOW
ora TO_DELETE_MID
beq checkForZero
; Quick test: if low|mid == 0, go check the high byte as well

nonZero:
ldx #GARBAGE_BANK
stx RAM_BANK
; Switch to the garbage/free bank

lda TO_DELETE_LOW
ldx TO_DELETE_MID
ldy TO_DELETE_HIGH

MARK_FOR_DELETION ALLOCATION_WIDTH, ALLOCATION_HEIGHT
; Mark this VERA address for later free (using the loop’s allocation size)

moreCelsCheck:
lda MAX_VERA_ADDRESSES_COUNTER
bne :+
dec MAX_VERA_ADDRESSES_COUNTER + 1
:
dec MAX_VERA_ADDRESSES_COUNTER
lda MAX_VERA_ADDRESSES_COUNTER
ora MAX_VERA_ADDRESSES_COUNTER + 1
bne cels

endCels:
; Finished all cels for this loop

lda LOOPS_BANK
sta RAM_BANK
; Restore loops bank for the next iteration

dec LOOP_BYTE_COUNTER
bmi endLoops
jmp loops
; Step to the previous loop; stop when the pointer-array counter goes negative

endLoops: 
jmp backBufferClear
; All loops processed → clear the back buffers

checkForZero:
ora TO_DELETE_HIGH
bne nonZero
beq moreCelsCheck
; If high is also zero the whole address is zero → skip the mark
; otherwise fall through to the non-zero path

backBufferClear:
lda MAX_VERA_SLOTS
ldy #$4
jsr mul8x8to8
dec
tay
; Y = (maxVeraSlots * 4) - 1  (last byte of the back-buffer address array)

backBufferClearLoop:
lda VIEW_MD_BANK
sta RAM_BANK

dey
lda (BACK_BUFFERS),y
sta TO_DELETE_HIGH
dey
lda (BACK_BUFFERS),y
sta TO_DELETE_MID
dey
lda (BACK_BUFFERS),y
sta TO_DELETE_LOW
dey
sty MAX_VERA_ADDRESSES_COUNTER
; Load the next 4-byte back-buffer VERA address

ora TO_DELETE_MID
beq checkForZeroBB

nonZeroBB:
ldx #GARBAGE_BANK
stx RAM_BANK

lda TO_DELETE_LOW
ldx TO_DELETE_MID
ldy TO_DELETE_HIGH

MARK_FOR_DELETION BACK_BUFFER_WIDTH, BACK_BUFFER_HEIGHT
; Mark the back-buffer address for deletion (using the cached back-buffer size)

moreBBCheck:
ldy MAX_VERA_ADDRESSES_COUNTER
bpl backBufferClearLoop
; Continue while the counter is still >= 0

lda #SPRITE_METADATA_BANK
sta RAM_BANK
jmp afterClearMetadataLoop
; Done with back buffers → restore sprite-metadata bank and return to caller

checkForZeroBB:
ora TO_DELETE_HIGH
bne nonZeroBB
beq moreBBCheck  
; Same zero-address skip logic as the cel loop

.segment "BANKRAM0E"
; Everything below lives in bank E

; Width lookup table (allocationWidth) — bank E
.export _bEBackBufferSizeToWidth
_bEBackBufferSizeToWidth:
bEBackBufferSizeToWidth:
    .res 16, 0                  ; 0–15
    .byte 8                     ; 16  (8+8)
    .res 7, 0                   ; 17–23
    .byte 8                     ; 24  (8+16)
    .res 7, 0                   ; 25–31
    .byte 16                    ; 32  (16+16)
    .res 7, 0                   ; 33–39
    .byte 8                     ; 40  (8+32)
    .res 7, 0                   ; 41–47
    .byte 16                    ; 48  (16+32)
    .res 15, 0                  ; 49–63
    .byte 32                    ; 64  (32+32)
    .res 7, 0                   ; 65–71
    .byte 8                     ; 72  (8+64)
    .res 7, 0                   ; 73–79
    .byte 16                    ; 80  (16+64)
    .res 15, 0                  ; 81–95
    .byte 32                    ; 96  (32+64)
    .res 31, 0                  ; 97–127
    .byte 64                    ; 128 (64+64)
; Maps a packed back-buffer size value → pixel width

; Height lookup table (allocationHeight) — bank E
.export _bEBackBufferSizeToHeight
_bEBackBufferSizeToHeight:
bEBackBufferSizeToHeight:
    .res 16, 0                  ; 0–15
    .byte 8                     ; 16  (8+8)
    .res 7, 0                   ; 17–23
    .byte 16                    ; 24  (8+16)
    .res 7, 0                   ; 25–31
    .byte 16                    ; 32  (16+16)
    .res 7, 0                   ; 33–39
    .byte 32                    ; 40  (8+32)
    .res 7, 0                   ; 41–47
    .byte 32                    ; 48  (16+32)
    .res 15, 0                  ; 49–63
    .byte 32                    ; 64  (32+32)
    .res 7, 0                   ; 65–71
    .byte 64                    ; 72  (8+64)
    .res 7, 0                   ; 73–79
    .byte 64                    ; 80  (16+64)
    .res 15, 0                  ; 81–95
    .byte 64                    ; 96  (32+64)
    .res 31, 0                  ; 97–127
    .byte 64                    ; 128 (64+64)
; Maps a packed back-buffer size value → pixel height

.export _bEClearMetadata

; Zero-page temporaries used by the routine
VIEW_TAB_MD = ZP_TMP_28
TO_DELETE_LOW = ZP_TMP_30
TO_DELETE_MID = ZP_TMP_30 + 1
TO_DELETE_HIGH = ZP_TMP_31
ENTRY_NUM = ZP_TMP_31 + 1
LOOP_BYTE_COUNTER = ZP_TMP_32
MAX_VERA_ADDRESSES = ZP_TMP_29 ; 16-bit address count per loop
; FINAL_LOOP_OFFSET is no longer needed once the first loop is selected.
MAX_VERA_ADDRESSES_COUNTER = ZP_TMP_40 ; 16-bit remaining address count
VIEW_MD_BANK = ZP_TMP_33 + 1
LOOP_VERA_ADDRESS_POINTER = ZP_TMP_34
CELS_POINTER = ZP_TMP_35
VIEW_ADDRESS = ZP_TMP_36
LOOPS_POINTER = ZP_TMP_37
LOOPS_BANK = ZP_TMP_38
ALLOCATION_WIDTH = ZP_TMP_38 + 1
ALLOCATION_HEIGHT = ZP_TMP_39
NUM_LOOPS = ZP_TMP_39 + 1
FINAL_LOOP_OFFSET = ZP_TMP_40
VIEW_NUM = ZP_TMP_41
MAX_VERA_SLOTS = ZP_TMP_41 + 1
BACK_BUFFERS = ZP_TMP_42
BACK_BUFFER_WIDTH = ZP_TMP_43
BACK_BUFFER_HEIGHT = ZP_TMP_43 + 1

; ----------------------------------------------------------------------------
; void bEClearMetadata(byte entryNum)
;
; Clears the view currently associated with the given view-table entry.
; Walks every loop and cel of that view (and its back buffers), marks
; all of their VERA addresses for later deletion, then zeros the metadata
; fields and frees the banked allocation that held the address pointers.
;
; On entry:
;   A = entryNum (index into viewTableMetadata)
;
; Clobbers: all ZP_TMP_28..43, RAM_BANK, A/X/Y, sreg
; ----------------------------------------------------------------------------
_bEClearMetadata:
sta ENTRY_NUM
; Save the entry number we were called with

ldy ENTRY_NUM
lda _sizeOfViewTableMetadata
jsr mul8x8to16
; entryNum * sizeOfViewTableMetadata

clc
adc #<_viewTableMetadata
sta VIEW_TAB_MD
txa
adc #>_viewTableMetadata
sta VIEW_TAB_MD + 1
; VIEW_TAB_MD = &viewTableMetadata[entryNum]

ldy _offsetoOfLoopsVeraAddressesPointers
lda (VIEW_TAB_MD),y 
iny
ora (VIEW_TAB_MD),y 
bne start
jmp return
; If the loops-vera-addresses pointer is null, nothing to free → early exit

start:
ldy _offsetOfViewNum
lda (VIEW_TAB_MD),y
sta VIEW_NUM
; Cache the view number

ldy _offsetoOfLoopsVeraAddressesPointers
lda (VIEW_TAB_MD),y 
sta LOOP_VERA_ADDRESS_POINTER
iny
lda (VIEW_TAB_MD),y 
sta LOOP_VERA_ADDRESS_POINTER + 1
; Load the pointer to the array of per-loop vera-address pointers

ldy _offsetOfViewMetadataBank    ; Y = offset of NumberOfLoops
lda  (VIEW_TAB_MD),y
sta VIEW_MD_BANK
; Bank that holds the view metadata

ldy _offsetOfBackBuffers
lda (VIEW_TAB_MD),y
sta BACK_BUFFERS
iny
lda (VIEW_TAB_MD),y
sta BACK_BUFFERS + 1
; Pointer to the back-buffer VERA address array

ldy _offsetOfBackBufferSize
lda (VIEW_TAB_MD),y
tax
lda bEBackBufferSizeToWidth,x
sta BACK_BUFFER_WIDTH
lda bEBackBufferSizeToHeight,x
sta BACK_BUFFER_HEIGHT
; Translate the packed back-buffer size into pixel width & height

jmp clearMetadataLoop
; Jump to the common cleanup loop (above)

afterClearMetadataLoop:
; Returned here after all VERA addresses have been marked for deletion

ldy _offsetOfloopsVeraAddressesPointers
iny
lda  (VIEW_TAB_MD),y
tax
lda #$0
sta  (VIEW_TAB_MD),y
dey
lda  (VIEW_TAB_MD),y
jsr pushax
lda #$0
sta (VIEW_TAB_MD),y
; Zero the loops-vera-addresses pointer and push the old value
; (so the banked deallocator can free the block)

lda VIEW_MD_BANK
TRAMPOLINE #BANKED_ALLOC_BANK, _b10BankedDealloc
; Free the metadata block that held the vera-address pointers

ldy _offsetOfVeraAddresses
lda #$0
sta  (VIEW_TAB_MD),y
iny
sta  (VIEW_TAB_MD),y
; Zero the (now-invalid) vera-addresses pointer

ldy _offsetOfViewMetadataBank
sta  (VIEW_TAB_MD),y
; Clear the metadata-bank field

ldy _offsetOfViewNum
sta  (VIEW_TAB_MD),y
; Clear the view-number field

return:
rts
; Done

.endscope


; =============================================================================
; bESetLoop
;
; boolean bESetLoop(
;     ViewTable*          localViewTab,      // Current view table entry
;     ViewTableMetadata*  localMetadata,     // View metadata
;     View*               localView,          // View structure
;     VeraSpriteAddress*  loopVeraAddresses,  // Destination array for VERA addresses
;     byte                entryNum            // Entry number in viewsWithSpriteMem
; );
;
; This routine is part of the sprite memory management system for the
; Sierra AGI interpreter on Commander X16.
;
; Flow:
;   1. Allocates VERA sprite slots for the current loop
;   2. Copies the allocated VERA addresses into the view's loop array
;   3. Copies current cel data into temporary Golden RAM work area
;   4. Copies that data from Golden RAM into _bEToBlitCelArray
;   5. Calls _bECellToVeraBulk to render the cel
;
; Note: 
;   - Golden RAM work area is purely temporary storage.
;   - VERA addresses are stored as 4-byte C longs in loopVeraAddresses.
;   - The fourth byte is always 0 on the X16.
;
; Returns: TRUE on success
; =============================================================================

.scope

; Zero-page temporaries used by this routine
ENTRY_NUM               = ZP_TMP_28
;Vacant ZP_TMP_28 + 1
LOOP_VERA_ADDRESS       = ZP_TMP_29     ; pointer to destination array in RAM
VIEW                    = ZP_TMP_30
VIEW_TABLE_METADATA     = ZP_TMP_31
VIEW_TAB                = ZP_TMP_32
LOOP                    = ZP_TMP_33
CEL                     = ZP_TMP_34
NUMBER_OF_CELS          = ZP_TMP_35
MAX_VERA_SLOTS          = ZP_TMP_35 + 1
ALLOCATION_WIDTH        = ZP_TMP_36
ALLOCATION_HEIGHT       = ZP_TMP_36 + 1
VIEW_TABLE_METADATA_BANK = ZP_TMP_37
VIEW_TABLE_CURRENT_CEL  = ZP_TMP_37 + 1
CEL_BANK                = ZP_TMP_38
LOOP_BANK               = ZP_TMP_39
REUSE_CEL_POINTER       = ZP_TMP_40
REUSE_BLOCKS            = ZP_TMP_41
REUSE_ADDRESS           = ZP_TMP_42

.segment "BANKRAM0E"
; Lookup table: index -> sprite size in pixels (8,16,32,64)
bEAllocateWidthToSpriteSize: .byte 8,16,32,64

; -----------------------------------------------------------------------------
; Entry point for sprite memory allocation
; -----------------------------------------------------------------------------
bEAllocateSpriteMemory:
    ; Prefer another cached cel of this object/loop when this complete cel
    ; would leave the pool at or below the low-memory reserve. Attribute
    ; sizes are exponents: an 8x8 image needs one 32-byte block.
    lda MAX_VERA_SLOTS
    sta REUSE_BLOCKS
    stz REUSE_BLOCKS + 1
    clc
    lda ALLOCATION_WIDTH
    adc ALLOCATION_HEIGHT
    tax
    beq @checkReserve
@countBlocks:
    asl REUSE_BLOCKS
    rol REUSE_BLOCKS + 1
    dex
    bne @countBlocks
@checkReserve:
    sec
    lda _spriteFreeBlocks
    sbc REUSE_BLOCKS
    tay
    lda _spriteFreeBlocks + 1
    sbc REUSE_BLOCKS + 1
    bcc @tryReuse
    cmp #>SPRITE_MEMORY_LOW_BLOCKS
    bcc @tryReuse
    bne @allocate
    cpy #<SPRITE_MEMORY_LOW_BLOCKS
    bcc @tryReuse
    beq @tryReuse
    bra @allocate
@tryReuse:
    jsr bETryReuseCel
    bne success
@allocate:
    lda MAX_VERA_SLOTS
    sta ZP_NUMBER_TO_ALLOCATE

    ldx ALLOCATION_WIDTH
    lda bEAllocateWidthToSpriteSize,x
    sta ZP_WIDTH

    ldx ALLOCATION_HEIGHT
    lda bEAllocateWidthToSpriteSize,x
    sta ZP_HEIGHT
    
    jsr bEAllocateSpriteMemoryBulkAsm
    bne success
    ; A fragmented pool can fail above the reserve. The bulk allocator has
    ; rolled back any partial result, so a compatible donor is still safe.
    jsr bETryReuseCel
    bne success
    lda #FALSE
    rts

success:
    jmp copyAddresses

.segment "CODE"

; Transfer a whole cached cel into the bulk result buffer. The address array
; belongs to this ViewTable entry and this loop, so every donor has exactly
; the requested width, height and number of pieces. Never borrow back buffers
; or another object's cache. Keep interrupts disabled through the reference
; checks and ownership transfer; VERA may still be displaying an older cel.
bETryReuseCel:
    php
    sei
    lda RAM_BANK
    pha

    lda MAX_VERA_SLOTS
    bne @checkSize
    jmp @notFound
@checkSize:
    cmp #MAX_BULK_ALLOCATED_SIZE / 4
    bcc @startScan
    jmp @notFound
@startScan:
    asl
    asl
    sta reuseBytesPerCel
    lda LOOP_VERA_ADDRESS
    sta REUSE_CEL_POINTER
    lda LOOP_VERA_ADDRESS + 1
    sta REUSE_CEL_POINTER + 1
    stz reuseCel

@nextCel:
    lda reuseCel
    cmp NUMBER_OF_CELS
    bcc @checkCel
    jmp @notFound
@checkCel:
    cmp VIEW_TABLE_CURRENT_CEL
    beq @advanceCel
    stz reuseByte

@checkPiece:
    lda VIEW_TABLE_METADATA_BANK
    sta RAM_BANK
    ldy reuseByte
    lda (REUSE_CEL_POINTER),y
    sta REUSE_ADDRESS
    iny
    lda (REUSE_CEL_POINTER),y
    sta REUSE_ADDRESS + 1
    iny
    lda (REUSE_CEL_POINTER),y
    sta sreg
    ora REUSE_ADDRESS
    ora REUSE_ADDRESS + 1
    beq @advanceCel             ; Only complete cached cels are donors.

    lda #SPRITE_ALLOCATOR_BANK
    sta RAM_BANK
    lda REUSE_ADDRESS
    ldx REUSE_ADDRESS + 1
    jsr bEIsSpriteAllocationReferenced
    bne @advanceCel             ; Includes displayed AND queued images.

    clc
    lda reuseByte
    adc #4
    sta reuseByte
    cmp reuseBytesPerCel
    bcc @checkPiece

    ; All pieces passed before any owner is changed. The allocator bitmap
    ; and free-block counter stay unchanged: these blocks remain allocated.
    ldy #0
@transfer:
    lda VIEW_TABLE_METADATA_BANK
    sta RAM_BANK
    lda (REUSE_CEL_POINTER),y
    tax
    lda #0
    sta (REUSE_CEL_POINTER),y
    lda #SPRITE_ALLOCATOR_BANK
    sta RAM_BANK
    txa
    sta _bEBulkAllocatedAddresses,y
    iny
    cpy reuseBytesPerCel
    bcc @transfer
    ldx #TRUE
    bra @return

@advanceCel:
    clc
    lda REUSE_CEL_POINTER
    adc reuseBytesPerCel
    sta REUSE_CEL_POINTER
    bcc @samePage
    inc REUSE_CEL_POINTER + 1
@samePage:
    inc reuseCel
    jmp @nextCel

@notFound:
    ldx #FALSE
@return:
    pla
    sta RAM_BANK
    plp
    txa
    rts

reuseCel: .byte 0
reuseByte: .byte 0
reuseBytesPerCel: .byte 0

.segment "BANKRAM0E"

; -----------------------------------------------------------------------------
; Copy from temporary Golden RAM work area into _bEToBlitCelArray
; (this is the buffer actually used by the bulk renderer)
; -----------------------------------------------------------------------------
bECopyToCelArray:
    ldy _sizeOfCel
    dey
copyToBlitCelArrayLoop:
    lda GOLDEN_RAM_WORK_AREA,y
    sta _bEToBlitCelArray,y
    dey
    bpl copyToBlitCelArrayLoop

    jmp callCelToVeraBulk

; -----------------------------------------------------------------------------
; Public C-callable wrapper
; -----------------------------------------------------------------------------
.export _bESetLoop
_bESetLoop:
    sta ENTRY_NUM               ; entry number for viewsWithSpriteMem flag

    jsr popax
    sta LOOP_VERA_ADDRESS
    stx LOOP_VERA_ADDRESS + 1

    jsr popax
    sta VIEW
    stx VIEW + 1

    jsr popax
    sta VIEW_TABLE_METADATA
    stx VIEW_TABLE_METADATA + 1

    jsr popax
    sta VIEW_TAB
    stx VIEW_TAB + 1

setLoopAsm:
    ldx ENTRY_NUM
    lda #$1 
    sta _viewsWithSpriteMem,x   ; mark view as having sprite memory allocated

    GET_STRUCT_16_STORED_OFFSET _offsetOfLoops, VIEW, LOOP
    GET_STRUCT_8_STORED_OFFSET _offsetOfMaxVeraSlots, VIEW, MAX_VERA_SLOTS
    GET_STRUCT_8_STORED_OFFSET _offsetOfLoopsBank, VIEW, LOOP_BANK 

    jmp setLoop

.segment "CODE"

; -----------------------------------------------------------------------------
; Main logic - resolve structures and allocate sprite memory
; -----------------------------------------------------------------------------
setLoop:
    sta RAM_BANK                        ; switch to view table bank
    GET_STRUCT_8_STORED_OFFSET _offsetOfCurrentLoop, VIEW_TAB 

    ; Calculate pointer to current Loop structure
    ldy _sizeOfLoop
    jsr mul8x8to16
    clc
    adc LOOP
    sta LOOP
    txa
    adc LOOP + 1
    sta LOOP + 1

    GET_STRUCT_8_STORED_OFFSET _offsetOfAllocationWidth,  LOOP, ALLOCATION_WIDTH
    GET_STRUCT_8_STORED_OFFSET _offsetOfAllocationHeight, LOOP, ALLOCATION_HEIGHT

    GET_STRUCT_8_STORED_OFFSET _offsetOfNumberOfCels, LOOP, NUMBER_OF_CELS
    GET_STRUCT_16_STORED_OFFSET _offsetOfCels, LOOP, CEL
    GET_STRUCT_8_STORED_OFFSET  _offsetOfCelsBank, LOOP, CEL_BANK
    sta RAM_BANK

    GET_STRUCT_8_STORED_OFFSET _offsetOfCurrentCel, VIEW_TAB, VIEW_TABLE_CURRENT_CEL 

    ; Calculate pointer to current Cel structure
    ldy _sizeOfCel
    jsr mul8x8to16
    clc
    adc CEL
    sta CEL
    txa
    adc CEL + 1
    sta CEL + 1

    ; Read view metadata bank
    lda #VIEW_TABLE_METADATA_BANK
    sta RAM_BANK
    GET_STRUCT_8_STORED_OFFSET _offsetOfViewMetadataBank, VIEW_TABLE_METADATA, VIEW_TABLE_METADATA_BANK

    lda #SPRITE_ALLOCATOR_BANK
    sta RAM_BANK

    jmp bEAllocateSpriteMemory

; -----------------------------------------------------------------------------
; Copy allocated VERA sprite addresses (as 4-byte C longs) 
; into the loop's address array
; -----------------------------------------------------------------------------
copyAddresses:
    ; Advance the destination to this cel's complete group with 16-bit
    ; arithmetic. Only the offset within one group belongs in Y; keeping
    ; the whole loop's offset there wrapped after 64 address entries.
    lda MAX_VERA_SLOTS
    ldy VIEW_TABLE_CURRENT_CEL
    jsr mul8x8to16
    sta REUSE_CEL_POINTER
    stx REUSE_CEL_POINTER + 1
    asl REUSE_CEL_POINTER
    rol REUSE_CEL_POINTER + 1
    asl REUSE_CEL_POINTER
    rol REUSE_CEL_POINTER + 1
    clc
    lda LOOP_VERA_ADDRESS
    adc REUSE_CEL_POINTER
    sta LOOP_VERA_ADDRESS
    lda LOOP_VERA_ADDRESS + 1
    adc REUSE_CEL_POINTER + 1
    sta LOOP_VERA_ADDRESS + 1

    ; X is the first byte of the final source address; Y is its last byte
    ; in the destination. The supported 16-piece group occupies 64 bytes.
    lda MAX_VERA_SLOTS
    dec
    asl
    asl
    tax
    clc
    adc #3
    tay

copyAddressesLoop:
    ; Load one 3-byte VERA address from bulk allocator.
    ; Fourth byte (high byte of C long) is always 0 on the X16.
    lda _bEBulkAllocatedAddresses + 2,x
    sta sreg2
    lda _bEBulkAllocatedAddresses + 1,x
    sta sreg
    lda _bEBulkAllocatedAddresses,x
    sta sreg + 1

    lda VIEW_TABLE_METADATA_BANK
    sta RAM_BANK

    ; Write the 4-byte long backwards (MSB first)
loopVeraAddress1:
    lda #$0                     ; high byte of long = 0
    sta (LOOP_VERA_ADDRESS),y
    dey

    lda sreg2
    sta (LOOP_VERA_ADDRESS),y
    dey

    lda sreg
    sta (LOOP_VERA_ADDRESS),y
    dey

    lda sreg + 1
    sta (LOOP_VERA_ADDRESS),y
    dey

copyAddressesLoopCheck:
    lda #SPRITE_ALLOCATOR_BANK
    sta RAM_BANK

    dex
    dex
    dex
    dex
    bpl copyAddressesLoop
   
; -----------------------------------------------------------------------------
; Copy current cel into temporary Golden RAM work area
; -----------------------------------------------------------------------------
celCopy:
    lda CEL_BANK
    sta RAM_BANK
    ldy _sizeOfCel
    dey
celCopyToGoldenLoop:
    lda (CEL),y
    sta GOLDEN_RAM_WORK_AREA,y      ; temporary storage only
    dey
    bpl celCopyToGoldenLoop

    lda #SPRITE_METADATA_BANK
    sta RAM_BANK

    jmp bECopyToCelArray

callCelToVeraBulk:
    lda LOOP_BANK
    sta RAM_BANK

    ; Push parameters for _bECellToVeraBulk
    GET_STRUCT_8_STORED_OFFSET _offsetOfAllocationWidth, LOOP
    jsr pusha

    GET_STRUCT_8_STORED_OFFSET _offsetOfAllocationHeight, LOOP
    jsr pusha

    lda #1                      ; noCels = 1 (single cel this call)
    jsr pusha

    GET_STRUCT_8_STORED_OFFSET _offsetOfMaxVeraSlots, VIEW
    jsr pusha

    GET_STRUCT_8_STORED_OFFSET _offsetOfXPos, VIEW_TAB
    jsr pusha

    ; yPos = viewTab->yPos - cel->height + 1
    lda CEL_BANK
    sta RAM_BANK

    ldy _offsetOfCelHeight
    GET_STRUCT_8_STORED_OFFSET _offsetOfCelHeight, CEL, sreg
    GET_STRUCT_8_STORED_OFFSET _offsetOfYPos, VIEW_TAB

    sec
    sbc sreg
    inc
    jsr pusha

    GET_STRUCT_8_STORED_OFFSET _offsetOfPriority, VIEW_TAB

    ldx #SPRITE_ALLOCATOR_BANK
    stx RAM_BANK

    jsr _bECellToVeraBulk

; -----------------------------------------------------------------------------
; Restore previous RAM bank and return
; -----------------------------------------------------------------------------
restoreBank:
    lda #TRUE        
    rts

.endscope

;Don't put anything in 25 used for x and y of canBeHere, or 21 - 24, used for local variables in update position
.segment "BANKRAM09"
;boolean b9Collide(ViewTable* localViewtab, byte entryNum) 
_b9Collide:
sta VIEW_POS_ENTRY_NUM
jsr popax
sta VIEW_POS_LOCAL_VIEW_TAB
stx VIEW_POS_LOCAL_VIEW_TAB + 1

b9CollideAsm:
ldy _offsetOfFlags
lda (VIEW_POS_LOCAL_VIEW_TAB),y
sta VIEW_POS_LOCAL_VIEW_FLAGS
iny
lda (VIEW_POS_LOCAL_VIEW_TAB),y
sta VIEW_POS_LOCAL_VIEW_FLAGS + 1
and #>IGNOREOBJECTS
beq @loadInitialOtherViewtab
jmp @returnFalse

@loadInitialOtherViewtab:
lda #<_viewtab
sta VIEW_POS_OTHER_VIEW_TAB
lda #>_viewtab
sta VIEW_POS_OTHER_VIEW_TAB + 1

stz VIEW_POS_VIEW_POS_OTHER_VIEW_TAB

@viewTabLoop:
ldy _offsetOfFlags
lda (VIEW_POS_OTHER_VIEW_TAB),y
tax

and #ANIMATED
beq @viewTabCheck

txa
and #DRAWN
beq @viewTabCheck

iny
lda (VIEW_POS_OTHER_VIEW_TAB),y
and #>IGNOREOBJECTS
bne @viewTabCheck

lda VIEW_POS_ENTRY_NUM
cmp VIEW_POS_VIEW_POS_OTHER_VIEW_TAB
beq @viewTabCheck

ldy _offsetOfXPos ;We are going with the assumption that not colliding is less common than colliding, therefore it makes more sense to not take extra cycles by store the results for the next calculation
lda (VIEW_POS_LOCAL_VIEW_TAB),y
clc
ldy _offsetOfXSize
adc (VIEW_POS_LOCAL_VIEW_TAB),y
ldy _offsetOfXPos
cmp (VIEW_POS_OTHER_VIEW_TAB),y
bcc @returnFalse

clc
lda (VIEW_POS_OTHER_VIEW_TAB),y
ldy _offsetOfXSize
adc (VIEW_POS_OTHER_VIEW_TAB),y
ldy _offsetOfXPos
cmp (VIEW_POS_LOCAL_VIEW_TAB),y
beq @viewTabCheck
bcc @viewTabCheck

ldy _offsetOfYPos
lda (VIEW_POS_OTHER_VIEW_TAB),y
cmp (VIEW_POS_LOCAL_VIEW_TAB),y
beq @returnTrue
bcs @localYLess

;For these two we have already checked this: localViewtab->yPos > otherViewTab.yPos and localViewtab->yPos < otherViewTab.yPos 
@localYGreater:
ldy _offsetOfPrevY
lda (VIEW_POS_LOCAL_VIEW_TAB),y
cmp (VIEW_POS_OTHER_VIEW_TAB),y
bcs @returnFalse
lda #$1
rts

@localYLess:
ldy _offsetOfPrevY
lda (VIEW_POS_LOCAL_VIEW_TAB),y
cmp (VIEW_POS_OTHER_VIEW_TAB),y
beq @returnFalse
bcc @returnFalse

@returnTrue:
lda #$1
rts

@checkY:


@viewTabCheck:
clc
lda _sizeOfViewTab
adc VIEW_POS_OTHER_VIEW_TAB
sta VIEW_POS_OTHER_VIEW_TAB
lda #$0
adc VIEW_POS_OTHER_VIEW_TAB + 1
sta VIEW_POS_OTHER_VIEW_TAB + 1

inc VIEW_POS_VIEW_POS_OTHER_VIEW_TAB
lda VIEW_POS_VIEW_POS_OTHER_VIEW_TAB
cmp #VIEW_TABLE_SIZE
bcs @return
jmp @viewTabLoop

@return:

@returnFalse:
lda #$0
rts


; ---------------------------------------------------------------------------
; _b9CanBeHere
;
; Purpose:
;   Determines whether a view/object can be placed at its current position.
;   Implements the same logic as the C# method `CanBeHere()`:
;     - Checks if priority is fixed; if not, calculates it based on Y position.
;     - If priority == HIGHEST_PRIORITY (15), skips all control-line testing.
;     - Otherwise scans each pixel along the object's baseline:
;         * Priority 3 = water → contributes to "entirely on water".
;         * Priority 0 = hard block → cannot be here.
;         * Priority 1 = block unless IGNOREBLOCKS flag set.
;         * Priority 2 = marks "hitSpecial".
;     - After scanning:
;         * If entirely on water but "StayOnLand" → cannot be here.
;         * If not entirely on water but "StayOnWater" → cannot be here.
;     - If this is the ego object (entry #0), sets global ONWATER/HITSPEC flags.
;   Returns:
;     - A (accumulator) = 1 if object can be here, 0 if not.
;
; Key scratch variables:
;   X_VAL / Y_VAL = running baseline pixel position
;   VIEW_POS_CAN_BE_HERE      = boolean (default true, cleared if blocked)
;   VIEW_POS_ENTIRELY_ON_WATER= boolean (default false, set true then cleared)
;   VIEW_POS_HIT_SPECIAL      = boolean (set if special pixel seen)
;
; ---------------------------------------------------------------------------
;boolean b9CanBeHere(ViewTable* localViewtab, byte entryNum);
_b9CanBeHere: ;Call this from C, call b9CanBeHereFromAsm
sta VIEW_POS_ENTRY_NUM            ; A = object/entry index (ego == 0)

jsr popax                         ; pop pointer to view table into A/X
sta VIEW_POS_LOCAL_VIEW_TAB       ;   low byte of pointer
stx VIEW_POS_LOCAL_VIEW_TAB + 1   ;   high byte

b9CanBeHereAsm:
.scope
X_VAL = ZP_TMP_25                 ; scratch: current X being scanned along baseline
Y_VAL = ZP_TMP_25 + 1             ; scratch: Y of the baseline

lda #$1
sta VIEW_POS_CAN_BE_HERE          ; canBeHere = true
stz VIEW_POS_ENTIRELY_ON_WATER    ; entirelyOnWater = false
stz VIEW_POS_HIT_SPECIAL          ; hitSpecial = false

; --- Check FixedPriority flag ---
ldy _offsetOfFlags
lda (VIEW_POS_LOCAL_VIEW_TAB),y
sta VIEW_POS_FLAGS_LOW
and #FIXEDPRIORITY
bne @checkIfHighestPriority        ; skip recompute if fixed priority

; --- Calculate priority from Y (CalculatePriority) ---
ldy _offsetOfYPos
lda (VIEW_POS_LOCAL_VIEW_TAB),y
tay
lda _b9PreComputedPriority,y
ldy _offsetOfPriority
sta (VIEW_POS_LOCAL_VIEW_TAB),y

@checkIfHighestPriority: ; if priority == HIGHEST_PRIORITY, skip baseline check
ldy _offsetOfPriority
lda (VIEW_POS_LOCAL_VIEW_TAB),y
cmp #HIGHEST_PRIORITY
bne @calculateIfCanBeHere
jmp @setEgoWaterSpecialFlags

@calculateIfCanBeHere: ; setup for baseline scan loop
inc VIEW_POS_ENTIRELY_ON_WATER    ; assume entirely on water

ldy _offsetOfXPos
lda (VIEW_POS_LOCAL_VIEW_TAB),y
sta X_VAL                         ; start X

ldy _offsetOfYPos
lda (VIEW_POS_LOCAL_VIEW_TAB),y
sta Y_VAL                         ; Y coordinate of baseline

ldy _offsetOfXSize
lda (VIEW_POS_LOCAL_VIEW_TAB),y
clc
adc X_VAL
sta VIEW_POS_WIDTH                ; end X
lda X_VAL
bra @postIncrement

@checkAgainstControlLoopCheck: ; loop body increment
lda X_VAL
inc

@postIncrement: ; check loop exit condition
cmp VIEW_POS_WIDTH
beq @endCheckAgainstControlLoop
sta X_VAL

GET_PRIORITY                      ; A = priority at (X_VAL,Y_VAL)

; 





@compareWater:
; --- Priority == WATER (3) ---
cmp #WATER
beq @checkAgainstControlLoopCheck ; still water, continue
stz VIEW_POS_ENTIRELY_ON_WATER    ; saw non-water → entirelyOnWater=false

@checkPriority0: ; if priority == 0 (hard block)
cmp #$0
bne @checkPriority1
stz VIEW_POS_CAN_BE_HERE
bra @checkAgainstControlLoopCheck

@checkPriority1: ; if priority == 1 (soft block, unless IGNOREBLOCKS)
cmp #$1
bne @checkPriority2
tax
lda VIEW_POS_FLAGS_LOW
and #IGNOREBLOCKS
bne @checkAgainstControlLoopCheck ; ignore blocks → continue
stz VIEW_POS_CAN_BE_HERE          ; else blocked
bra @endCheckAgainstControlLoop   ; break

@checkPriority2: ; if priority == 2 (special hit)
cmp #2
bne @checkAgainstControlLoopCheck
lda #$1
sta VIEW_POS_HIT_SPECIAL
bra @checkAgainstControlLoopCheck

@endCheckAgainstControlLoop: ; loop finished

@checkEntirelyOnWater: ; post-check: entirely on water case
lda VIEW_POS_ENTIRELY_ON_WATER
beq @checkHitSpecial
ldy _offsetOfFlags
iny
lda (VIEW_POS_LOCAL_VIEW_TAB),y
and #>ONLAND
beq @setEgoWaterSpecialFlags
stz VIEW_POS_CAN_BE_HERE          ; StayOnLand but entirely on water → fail
bra @setEgoWaterSpecialFlags

@checkHitSpecial: ; post-check: not entirely on water case
ldy _offsetOfFlags
iny
lda (VIEW_POS_LOCAL_VIEW_TAB),y
and #>ONWATER
beq @setEgoWaterSpecialFlags
stz VIEW_POS_CAN_BE_HERE          ; StayOnWater but not entirely on water → fail

@setEgoWaterSpecialFlags: ; ego-specific flag setting
lda VIEW_POS_ENTRY_NUM
bne @return                       ; skip if not ego

lda VIEW_POS_ENTIRELY_ON_WATER
sta FLAG_OFFSET + FLAG_ON_WATER

lda VIEW_POS_HIT_SPECIAL
sta FLAG_OFFSET + FLAG_HIT_SPECIAL

@return: ; return value
lda VIEW_POS_CAN_BE_HERE
rts
.endscope


; -----------------------------------------------------------------------------
; b9GoodPositionAsm
; 
; Purpose:
;   Validate that a VIEW's (X,Y) and size (XSize,YSize) lie within screen
;   bounds and horizon rules, mirroring:
;     return ( X >= MINX
;              && (X + XSize) <= MAXX + 1
;              && (Y - YSize) >= MINY - 1
;              && Y <= MAXY
;              && (IgnoreHorizon || Y > Horizon) );
;
; Contract:
;   - Returns: A = $01 (TRUE) if valid, A = $00 (FALSE) otherwise. RTS.
;   - Clobbers: A, X, Y, and flags (NZVC).
;   - Reads from: VIEW_POS_LOCAL_VIEW_TAB + offsets (X, XSize, Y, YSize, Flags)
;   - Constants:
;       PICTURE_WIDTH,  PICTURE_HEIGHT
;       IGNOREHORIZON bit mask
;   - Horizon:
;       Separate check: pass if IgnoreHorizon set; otherwise require Y > Horizon.
;
; 6502 nuance:
;   - CMP is unsigned. To approximate signed lower-bound checks (e.g. allow -1),
;     code uses sentinel ranges:
;       * For X lower bound: treat values >= PICTURE_WIDTH+64 as "wrapped negatives"
;         and reject (heuristic since 6502 can't distinguish negatives directly).
;       * For (Y - YSize) >= -1: explicit compare to $FF (i.e., -1) as a pass.
;   - C (carry) must be set before SBC; BEQ/BCS/BCC follow unsigned semantics.
; -----------------------------------------------------------------------------
b9GoodPositionAsm:
    ; ---- C0: X >= MINX (with "wrapped negative" guard) -----------------------
    ; Load X
    ldy _offsetOfXPos                    ; Y := offset of X in Viewtab
    lda (VIEW_POS_LOCAL_VIEW_TAB),y      ; A := X

    ; Heuristic: if A >= (PICTURE_WIDTH + 64), assume it's an invalid "negative"
    ; (i.e., underflow wrap interpreted as a large unsigned). Reject.
    cmp #PICTURE_WIDTH + 64              ; X >= WIDTH+64 ? -> reject
    bcs @returnFalse

    ; ---- C1: (X + XSize) <= PICTURE_WIDTH -----------------------------------
    ; Note: C# uses (X + XSize) <= MAXX + 1 to allow right edge inclusive.
    ; Here, compare to PICTURE_WIDTH (same effect).
    ldy _offsetOfXSize                   ; Y := offset of XSize
    adc (VIEW_POS_LOCAL_VIEW_TAB),y      ; A := X + XSize  (adc uses C from prior cmp: carry unaffected by CMP)
                                         ; (CMP does not change C to a meaningful add carry; but adding size
                                         ;  after comparing is fine because we only rely on A result for CMP below)

    cmp #PICTURE_WIDTH                   ; (X + XSize) ? PICTURE_WIDTH
    beq @checkY                          ; equal is OK
    bcs @returnFalse                     ; greater -> reject

@checkY:  ;Substitute for ((this.Y - this.YSize) >= Defines.MINY - 1). Works around the issue of being unable to the difference between large positives and low negatives
    ldy _offsetOfYPos                  ; Y := offset of YSize
    lda (VIEW_POS_LOCAL_VIEW_TAB),y      ; A := Y - YSize
    clc
    adc #$1
    ldy _offsetOfYSize
    cmp (VIEW_POS_LOCAL_VIEW_TAB),y 
    bcc @returnFalse
  
@checkLessThanMaxY:
    ; ---- C3: Y <= PICTURE_HEIGHT  -------------------------------------------
    ldy _offsetOfYPos
    lda (VIEW_POS_LOCAL_VIEW_TAB),y                                 ;
    cmp #PICTURE_HEIGHT                  ; Y ? PICTURE_HEIGHT
    beq @checkHorizon                    ; equal is OK
    bcs @returnFalse                     ; greater -> reject

@checkHorizon:
    ; ---- C4: IgnoreHorizon || (Y > Horizon)  --------------------------------
    ; If IgnoreHorizon flag set, pass immediately.
    ldy _offsetOfFlags                   ; Y := offset of flags
    lda (VIEW_POS_LOCAL_VIEW_TAB),y      ; A := flags
    and #IGNOREHORIZON                   ; test IgnoreHorizon bit
    bne @returnTrue                      ; set -> pass

    ; Otherwise require Y > Horizon (strictly greater).
    ; Load Y again and compare to _horizon:
    ldy _offsetOfYPos                    ; Y := offset of Y (comment kept aligned with code)
    lda (VIEW_POS_LOCAL_VIEW_TAB),y      ; A := Y
    cmp _horizon                         ; Y ? Horizon
    beq @returnFalse                     ; Y == Horizon -> fail (not strictly greater)
    bcc @returnFalse                     ; Y < Horizon  -> fail

@returnTrue:
    lda #$1                              ; TRUE
    rts

@returnFalse:
    lda #$0                              ; FALSE
    rts

; -----------------------------------------------------------------------------
; _b9FindPosition
;
; Purpose:
;   Attempt to place a VIEW object at a valid (X,Y) coordinate in the picture.
;   Mirrors C# FindPosition():
;     - Adjust Y below horizon if needed.
;     - If current position is good (no collision, can be here), return.
;     - Otherwise, scan outward in a spiral pattern (left, down, right, up),
;       expanding the leg length as needed until a valid position is found.
;
; Inputs:
;   - A: entryNum
;   - Stack: pointer to Viewtab (popax restores it into A/X)
;   - Globals: _horizon, VIEW_POS_LOCAL_VIEW_TAB, VIEW_POS_ENTRY_NUM
;   - Offsets: _offsetOfFlags, _offsetOfXPos, _offsetOfYPos
;   - Functions called:
;       b9GoodPositionAsm (geometry bounds check)
;       b9CollideAsm      (collision check)
;       b9CanBeHereAsm      (environment rule check)
;
; Outputs:
;   - Adjusts Viewtab’s X/Y in place until constraints satisfied.
;   - Returns: RTS (no explicit value).
;
; Registers clobbered:
;   A, X, Y
;
; Locals (ZP scratch):
;   LEG_LEN = ZP_TMP_9 + 1   ; spiral leg length
;   LEG_DIR = ZP_TMP_10      ; current leg direction (0=left,1=down,2=right,3=up)
;   LEG_CNT = ZP_TMP_10 + 1  ; remaining steps in this leg
; -----------------------------------------------------------------------------
; extern boolean b9FindPosition(ViewTable* localViewTab, byte entryNum);

_b9FindPosition:
LEG_LEN = ZP_TMP_9 + 1
LEG_DIR = ZP_TMP_10
LEG_CNT = ZP_TMP_10 + 1

    ; Save entry number and local view pointer
    sta VIEW_POS_ENTRY_NUM
    jsr popax
    sta VIEW_POS_LOCAL_VIEW_TAB         ; pointer low byte
    stx VIEW_POS_LOCAL_VIEW_TAB + 1     ; pointer high byte

_b9FindPositionAsm:
@checkIgnoreHorizon:
    ; If IgnoreHorizon is set, skip horizon adjustment
    ldy _offsetOfFlags
    lda (VIEW_POS_LOCAL_VIEW_TAB),y
    and #IGNOREHORIZON
    bne @checkAlreadyGoodPosition

    ; Otherwise, ensure Y > horizon
    lda _horizon
    tax                                  ; save horizon in X
    ldy _offsetOfYPos
    cmp (VIEW_POS_LOCAL_VIEW_TAB),y      ; compare horizon to Y

    beq @setYToHorizon                   ; if Y == horizon, bump it
    bcc @checkAlreadyGoodPosition        ; if Y < horizon, already OK

@setYToHorizon:
    inx                                  ; horizon + 1
    txa
    sta (VIEW_POS_LOCAL_VIEW_TAB),y      ; Y := horizon+1

@checkAlreadyGoodPosition:
    ; If position is already valid (bounds, no collision, allowed), return
    jsr b9GoodPositionAsm
    beq @findGoodPositionLoopInit
    jsr b9CollideAsm
    bne @findGoodPositionLoopInit
    jsr b9CanBeHereAsm
    beq @findGoodPositionLoopInit

@alreadyGoodPosition:
    rts

@findGoodPositionLoopInit:
    ; Initialize spiral search:
    ; legLen=1, legDir=0 (left), legCnt=1
    lda #$1
    sta LEG_LEN
    stz LEG_DIR
    sta LEG_CNT

@findGoodPositionLoop:
    ; Check if current spot is valid
    jsr b9GoodPositionAsm
    beq @findGoodPositionLoopBody
    jsr b9CollideAsm
    bne @findGoodPositionLoopBody
    jsr b9CanBeHereAsm
    beq @findGoodPositionLoopBody

    ; Success → return
    bra @return

@findGoodPositionLoopBody:
    ; Spiral movement depending on LEG_DIR
    lda LEG_DIR

@case0:
    bne @case1
    ; --- Case 0: Move left (X--) ---
    ldy _offsetOfXPos
    lda (VIEW_POS_LOCAL_VIEW_TAB),y
    dec
    sta (VIEW_POS_LOCAL_VIEW_TAB),y

    dec LEG_CNT
    bne @findGoodPositionLoop            ; continue leg

    lda #$1
    sta LEG_DIR                          ; next direction: down
    lda LEG_LEN
    sta LEG_CNT
    bra @findGoodPositionLoop

@case1:
    cmp #$1
    bne @case2
    ; --- Case 1: Move down (Y++) ---
    ldy _offsetOfYPos
    lda (VIEW_POS_LOCAL_VIEW_TAB),y
    inc
    sta (VIEW_POS_LOCAL_VIEW_TAB),y

    dec LEG_CNT
    bne @findGoodPositionLoop

    lda #$2
    sta LEG_DIR                          ; next direction: right
    lda LEG_LEN
    inc
    sta LEG_LEN                          ; increase leg length
    sta LEG_CNT
    bne @findGoodPositionLoop

@case2:
    cmp #$2
    bne @case3
    ; --- Case 2: Move right (X++) ---
    ldy _offsetOfXPos
    lda (VIEW_POS_LOCAL_VIEW_TAB),y
    inc
    sta (VIEW_POS_LOCAL_VIEW_TAB),y

    dec LEG_CNT
    bne @findGoodPositionLoop

    lda #$3
    sta LEG_DIR                          ; next direction: up
    lda LEG_LEN
    sta LEG_CNT
    bne @findGoodPositionLoop

@case3:
    ; --- Case 3: Move up (Y--) ---
    ldy _offsetOfYPos
    lda (VIEW_POS_LOCAL_VIEW_TAB),y
    dec
    sta (VIEW_POS_LOCAL_VIEW_TAB),y

    dec LEG_CNT
    bne @findGoodPositionLoop

    stz LEG_DIR                          ; wrap to direction 0 (left)
    lda LEG_LEN
    inc
    sta LEG_LEN                          ; increase leg length
    sta LEG_CNT
    bra @findGoodPositionLoop

@return:
    rts

;void b9StartMoveObj(ViewTable* localViewTab, byte entryNum, byte x, byte y, byte stepSize, byte completionFlag)
_b9StartMoveObj:
 ; Save entry number and local view pointer
sta VIEW_POS_COMPLETION_FLAG

jsr popa 
sta VIEW_POS_STEP_SIZE

jsr popax
sta VIEW_POS_YPOS
stx VIEW_POS_XPOS

jsr popa
sta VIEW_POS_ENTRY_NUM
jsr popax
sta VIEW_POS_LOCAL_VIEW_TAB         ; pointer low byte
stx VIEW_POS_LOCAL_VIEW_TAB + 1     ; pointer high byte

b9StartMoveObjAsm:
ldy _offsetOfMotion
lda  #MOTION_MOVETO
sta (VIEW_POS_LOCAL_VIEW_TAB),y

ldy _offsetOfParam1
lda VIEW_POS_XPOS
sta (VIEW_POS_LOCAL_VIEW_TAB),y 

ldy _offsetOfParam2
lda VIEW_POS_YPOS
sta (VIEW_POS_LOCAL_VIEW_TAB),y 

ldy _offsetOfStepSize
lda (VIEW_POS_LOCAL_VIEW_TAB),y 
ldy _offsetOfParam3
sta (VIEW_POS_LOCAL_VIEW_TAB),y 

lda VIEW_POS_STEP_SIZE
beq @setMotionParam4

@nonZeroStepSize:
ldy _offsetOfStepSize
sta (VIEW_POS_LOCAL_VIEW_TAB),y 

@setMotionParam4:
lda VIEW_POS_COMPLETION_FLAG
ldy _offsetOfParam4
sta (VIEW_POS_LOCAL_VIEW_TAB),y 
RESET_FLAG_NON_INTERPRETER sreg

ldy _offsetOfFlags
lda (VIEW_POS_LOCAL_VIEW_TAB),y 
ora #UPDATE
sta (VIEW_POS_LOCAL_VIEW_TAB),y 

@checkifEgo:
lda VIEW_POS_ENTRY_NUM
bne @moveTo

lda #PROGRAM_CONTROL
sta _controlMode

@moveTo:

lda VIEW_POS_LOCAL_VIEW_TAB
ldx VIEW_POS_LOCAL_VIEW_TAB + 1
jsr pushax
lda VIEW_POS_ENTRY_NUM
TRAMPOLINE #MOVEMENT_BANK, _bAMoveTo

rts

b9EndMoveObj:
ldy _offsetOfParam3
lda (VIEW_POS_LOCAL_VIEW_TAB),y

ldy _offsetOfStepSize
sta (VIEW_POS_LOCAL_VIEW_TAB),y

ldy _offsetOfParam4
lda (VIEW_POS_LOCAL_VIEW_TAB),y
SET_FLAG_NON_INTERPRETER sreg

ldy _offsetOfMotion
lda #MOTION_NORMAL
sta (VIEW_POS_LOCAL_VIEW_TAB),y

lda VIEW_POS_ENTRY_NUM
bne @end

lda #PLAYER_CONTROL
sta _controlMode

lda #EGODIR
ldx #$0
SET_VAR_NON_INTERPRETER sreg

@end:
rts

VIEW_TOP_BORDER = 1
VIEW_RIGHT_BORDER = 2
VIEW_BOTTOM_BORDER = 3
VIEW_LEFT_BORDER = 4

xs_tab:
    .byte 0, 0, 1, 1, 1, 0, $FF, $FF, $FF
ys_tab:
    .byte 0, $FF, $FF, 0, 1, 1, 1, 0, $FF

_b9UpdatePosition:
sta VIEW_POS_ENTRY_NUM
jsr popax
sta VIEW_POS_LOCAL_VIEW_TAB         ; pointer low byte
stx VIEW_POS_LOCAL_VIEW_TAB + 1     ; pointer high byte

sta VIEW_POS_ENTRY_NUM
jsr popax
sta VIEW_POS_LOCAL_VIEW_TAB
stx VIEW_POS_LOCAL_VIEW_TAB + 1

b9UpdatePositionAsm:
.scope
BORDER = ZP_TMP_21
OX = ZP_TMP_21 + 1
PX = ZP_TMP_22
OY = ZP_TMP_22 + 1
PY = ZP_TMP_23
OD = ZP_TMP_24 
OS = ZP_TMP_24 + 1

; php
; pha
; phx
; phy
; lda VIEW_POS_ENTRY_NUM 
; cmp #15
; bne @continue
; stp
; @continue:
; ply
; plx
; pla
; plp


ldy _offsetOfStepTimeCount
lda (VIEW_POS_LOCAL_VIEW_TAB),y

beq @resetStepTimeClock

dec
sta (VIEW_POS_LOCAL_VIEW_TAB),y
beq @resetStepTimeClock
rts


@resetStepTimeClock:
ldy _offsetOfStepTime
lda (VIEW_POS_LOCAL_VIEW_TAB),y
ldy _offsetOfStepTimeCount
sta (VIEW_POS_LOCAL_VIEW_TAB),y

stz BORDER

ldy _offsetOfXPos
lda (VIEW_POS_LOCAL_VIEW_TAB),y
sta OX
sta PX

ldy _offsetOfYPos
lda (VIEW_POS_LOCAL_VIEW_TAB),y
sta OY
sta PY

stz OD
stz OS

ldy _offsetOfRepositioned
lda (VIEW_POS_LOCAL_VIEW_TAB),y
bne @checkBorders

ldy _offsetOfStepSize
lda (VIEW_POS_LOCAL_VIEW_TAB),y
sta OS

ldy _offsetOfDirection
lda (VIEW_POS_LOCAL_VIEW_TAB),y
sta OD
tax

@determineMovementX:
lda xs_tab,x
beq @determineMovementY
bmi @subX

@addX:
clc
lda OX
adc OS
sta OX

bra @determineMovementY

@subX:
sec
lda OX
sbc OS
sta OX

@determineMovementY:
lda ys_tab,x

beq @checkBorders
bmi @subY

@addY:
clc
lda OY
adc OS
sta OY
bra @checkBorders

@subY:
sec
lda OY
sbc OS
sta OY

@checkBorders:
lda OX
@checkLessThanXMin:
cmp #PICTURE_WIDTH + 64
bcc @checkGreaterThanXMax
@setMinLeft:
stz OX
lda #VIEW_LEFT_BORDER
sta BORDER

@checkGreaterThanXMax:
ldy _offsetOfXSize
lda (VIEW_POS_LOCAL_VIEW_TAB),y
sta sreg
clc
lda OX
adc sreg
cmp #PICTURE_WIDTH + 1
bcc @checkLessThanYMin

lda #PICTURE_WIDTH
sec
sbc sreg
sta OX
lda #VIEW_RIGHT_BORDER
sta BORDER

@checkLessThanYMin:
ldy _offsetOfYSize
lda (VIEW_POS_LOCAL_VIEW_TAB),y
sta sreg

sec
lda OY
sbc sreg

cmp #PICTURE_HEIGHT + 64
bcc @checkGreaterThanYMax
cmp #$FF
beq @checkGreaterThanYMax

lda #$FF
clc
adc sreg
sta OY
lda #VIEW_TOP_BORDER
sta BORDER
bra @updatePosition

@checkGreaterThanYMax:
lda OY
cmp #PICTURE_HEIGHT + 1
bcc @checkLessThanHorizon

lda #PICTURE_HEIGHT - 1
sta OY
lda #VIEW_BOTTOM_BORDER
sta BORDER
bra @updatePosition

@checkLessThanHorizon:
ldy _offsetOfFlags
lda (VIEW_POS_LOCAL_VIEW_TAB),y
and #IGNOREHORIZON
bne @updatePosition

lda _horizon
cmp OY
bcc @updatePosition

inc
sta OY

lda #VIEW_TOP_BORDER
sta BORDER

@updatePosition:
ldy _offsetOfXPos
lda OX
sta (VIEW_POS_LOCAL_VIEW_TAB),y

ldy _offsetOfYPos
lda OY
sta (VIEW_POS_LOCAL_VIEW_TAB),y

SPRITE_DEBUG ;10
jsr b9CollideAsm
bne @callFindPosition
jsr b9CanBeHereAsm
bne @checkBorderCollision

@callFindPosition:
ldy _offsetOfXPos
lda PX
sta (VIEW_POS_LOCAL_VIEW_TAB),y

ldy _offsetOfYPos
lda PY
sta (VIEW_POS_LOCAL_VIEW_TAB),y

stz BORDER
jsr _b9FindPositionAsm

@checkBorderCollision:
SPRITE_DEBUG ;11

lda BORDER ;Even though the C# said greater than 0, not zero is better in 6502, as there are less instructions
beq @setRepositioned

@borderHandling:
lda VIEW_POS_ENTRY_NUM
bne @nonEgoBorderHandling

@egoBorderHandling:
lda #EGOEDGE
ldx BORDER
SET_VAR_NON_INTERPRETER sreg
bra @checkMotionType

@nonEgoBorderHandling:
lda #OBJHIT
ldx VIEW_POS_ENTRY_NUM
SET_VAR_NON_INTERPRETER sreg

lda #OBJEDGE
ldx BORDER
SET_VAR_NON_INTERPRETER sreg

@checkMotionType:
ldy _offsetOfMotion
lda #MOTION_MOVETO
cmp (VIEW_POS_LOCAL_VIEW_TAB),y
bne @setRepositioned

@endMoveObj:
SPRITE_DEBUG ;12
jsr b9EndMoveObj
SPRITE_DEBUG ;13

@setRepositioned:

ldy _offsetOfRepositioned
lda #$0
sta (VIEW_POS_LOCAL_VIEW_TAB),y

rts
.endscope

_b9SetCel:
    sta VIEW_POS_CEL_NUM
    jsr popa
    sta VIEW_POS_ENTRY_NUM
    jsr popax
    sta VIEW_POS_LOCAL_VIEW_TAB
    stx VIEW_POS_LOCAL_VIEW_TAB + 1
; void b9SetCel(ViewTable* localViewTab, byte entryNum, byte celNum)
; WARNING: Non-conventional calling. Assumes arguments are pre-loaded in zero page:
; - VIEW_POS_LOCAL_VIEW_TAB: Pointer to the view table (localViewTab)
; - VIEW_POS_CEL_NUM: Cel number to set (celNum)
; - entryNum is not used in this routine
b9SetCelAsm:    
   ; Set the current cel number in the view table
    lda VIEW_POS_CEL_NUM            ; Load cel number from zero page
    ldy _offsetOfCurrentCel         ; Y = offset of CurrentCel in view table
    sta (VIEW_POS_LOCAL_VIEW_TAB),y ; Store cel number in CurrentCel

    ; Validate CurrentLoop < NumberOfLoops
    ldy _offsetOfCurrentLoop        ; Y = offset of CurrentLoop
    lda (VIEW_POS_LOCAL_VIEW_TAB),y ; A = CurrentLoop
    ldy _offsetOfNumberOfLoopsVT    ; Y = offset of NumberOfLoops
    cmp (VIEW_POS_LOCAL_VIEW_TAB),y ; Compare CurrentLoop with NumberOfLoops
    bcc @chckCurrentCelLtNc
    jmp @return                     ; If CurrentLoop >= NumberOfLoops, return

    @chckCurrentCelLtNc:
    ; Validate CurrentCel < NumberOfCels
    ldy _offsetOfCurrentCel         ; Y = offset of CurrentCel
    lda (VIEW_POS_LOCAL_VIEW_TAB),y ; A = CurrentCel
    ldy _offsetOfNumberOfCelsVT     ; Y = offset of NumberOfCels
    cmp (VIEW_POS_LOCAL_VIEW_TAB),y ; Compare CurrentCel with NumberOfCels
    bcs @return                     ; If CurrentCel >= NumberOfCels, return

@borderCollision:
    ; Check X-axis border collision: XPos + XSize > PICTURE_WIDTH
    ldy _offsetOfXPos               ; Y = offset of XPos
    lda (VIEW_POS_LOCAL_VIEW_TAB),y ; A = XPos
    clc                             ; Clear carry for addition
    ldy _offsetOfXSize              ; Y = offset of XSize
    adc (VIEW_POS_LOCAL_VIEW_TAB),y ; A = XPos + XSize
    cmp #PICTURE_WIDTH + 64         ; Check for wraparound (overflow in 8-bit arithmetic)
    bcs @checkY                     ; If >= PICTURE_WIDTH + 64, skip to Y check (handles negative wrap)
    cmp #PICTURE_WIDTH              ; Compare with PICTURE_WIDTH
    beq @checkY                     ; If = PICTURE_WIDTH, skip to Y check
    bcc @checkY                     ; If < PICTURE_WIDTH, skip to Y check

@setRepositionedBasedOnX:
    ; Set Repositioned flag for X-axis collision
    ldy _offsetOfRepositioned       ; Y = offset of Repositioned
    lda #$1                         ; A = 1 (true)
    sta (VIEW_POS_LOCAL_VIEW_TAB),y ; Set Repositioned = true

@clampToMaxX:
   ; Clamp XPos to PICTURE_WIDTH - 1 - XSize
    sec                             ; Set carry for subtraction
    lda #PICTURE_WIDTH         ; A = PICTURE_WIDTH - 1 (equivalent to Defines.MAXX)
    ldy _offsetOfXSize              ; Y = offset of XSize
    sbc (VIEW_POS_LOCAL_VIEW_TAB),y ; A = PICTURE_WIDTH - 1 - XSize
    ldy _offsetOfXPos               ; Y = offset of XPos
    sta (VIEW_POS_LOCAL_VIEW_TAB),y ; Set XPos = PICTURE_WIDTH - 1 - XSize

@checkY:
    ; Check Y-axis border collision: YPos - YSize < Defines.MINY - 1 (assumed 255)
    ldy _offsetOfYPos
    lda (VIEW_POS_LOCAL_VIEW_TAB),y
    ldy _offsetOfYSize
    cmp (VIEW_POS_LOCAL_VIEW_TAB),y
    bcs @return

@setRepositionedBasedOnY:
    ; Set Repositioned flag for Y-axis collision
    ldy _offsetOfRepositioned       ; Y = offset of Repositioned
    lda #$1                         ; A = 1 (true)
    sta (VIEW_POS_LOCAL_VIEW_TAB),y ; Set Repositioned = true

    ; Adjust YPos to Defines.MINY - 1 + YSize (assumes Defines.MINY - 1 = 255)
    clc                             ; Clear carry for addition
    lda #$FF                        ; A = 255 (Defines.MINY - 1)
    ldy _offsetOfYSize              ; Y = offset of YSize
    adc (VIEW_POS_LOCAL_VIEW_TAB),y ; A = 255 + YSize (mod 256, effectively YSize - 1)
    ldy _offsetOfYPos               ; Y = offset of YPos
    sta (VIEW_POS_LOCAL_VIEW_TAB),y ; Set YPos = 255 + YSize

@clampToMaxY:
    ; Check if YPos is below or at horizon
    ldy _offsetOfYPos               ; Y = offset of YPos
    lda (VIEW_POS_LOCAL_VIEW_TAB),y ; A = YPos
    cmp _horizon                    ; Compare YPos with horizon
    beq @checkIgnoreHorizon         ; If YPos = horizon, check IgnoreHorizon flag
    bcs @return                     ; If YPos > horizon, return

@checkIgnoreHorizon:
    ; Check if IgnoreHorizon flag is set
    ldy _offsetOfFlags              ; Y = offset of Flags
    lda (VIEW_POS_LOCAL_VIEW_TAB),y ; A = Flags
    and #IGNOREHORIZON              ; Check IgnoreHorizon bit
    bne @return                     ; If IgnoreHorizon is set, return

@clampToHorizon:
    ; Clamp YPos to horizon + 1
    lda _horizon                    ; A = horizon
    inc                             ; A = horizon + 1
    ldy _offsetOfYPos               ; Y = offset of YPos
    sta (VIEW_POS_LOCAL_VIEW_TAB),y ; Set YPos = horizon + 1

@return:
    lda VIEW_POS_LOCAL_VIEW_TAB
    ldx VIEW_POS_LOCAL_VIEW_TAB + 1
    jsr pushax
    lda VIEW_POS_CEL_NUM
    jsr _b9LoadCelFromViewTab
    rts                             ; Return from subroutine

; void b9SetLoop(ViewTable* localViewTab, byte entryNum, byte loopNum)
_b9SetLoop:
sta VIEW_POS_LOOP_NUM
jsr popa
sta VIEW_POS_ENTRY_NUM
jsr popax
sta VIEW_POS_LOCAL_VIEW_TAB
stx VIEW_POS_LOCAL_VIEW_TAB + 1

b9SetLoopAsm:
; void b9SetLoop(ViewTable* localViewTab, byte entryNum, byte loopNum)
; WARNING: Non-conventional calling. Assumes arguments are pre-loaded in zero page:
; - VIEW_POS_LOCAL_VIEW_TAB: Pointer to the view table (localViewTab)
; - VIEW_POS_LOOP_NUM: Loop number to set (loopNum)
; - entryNum is not used in this routine

ldy _offsetOfCurrentView
lda (VIEW_POS_LOCAL_VIEW_TAB),y 
jsr pusha
lda VIEW_POS_LOOP_NUM
TRAMPOLINE #LOADED_VIEW_BANK, _b11GetNumberOfCels
ldy _offsetOfNumberOfCelsVT
sta (VIEW_POS_LOCAL_VIEW_TAB),y 

lda VIEW_POS_LOOP_NUM
ldy _offsetOfCurrentLoop
sta (VIEW_POS_LOCAL_VIEW_TAB),y 


; php
; pha
; phx
; phy
; lda VIEW_POS_ENTRY_NUM
; bne @continue
; stp
; @continue:
; ply
; plx
; pla
; plp


ldy _offsetOfCurrentCel
lda (VIEW_POS_LOCAL_VIEW_TAB),y 
sta VIEW_POS_CEL_NUM

ldy _offsetOfCurrentLoop
lda (VIEW_POS_LOCAL_VIEW_TAB),y 
ldy _offsetOfNumberOfLoopsVT
cmp (VIEW_POS_LOCAL_VIEW_TAB),y 
bcs @setCurrentCelToZero

ldy _offsetOfCurrentCel
lda (VIEW_POS_LOCAL_VIEW_TAB),y 
ldy _offsetOfNumberOfCelsVT
cmp (VIEW_POS_LOCAL_VIEW_TAB),y 
bcc @setCel

@setCurrentCelToZero:
ldy _offsetOfCurrentCel
lda #$0
sta (VIEW_POS_LOCAL_VIEW_TAB),y 
sta VIEW_POS_CEL_NUM

@setCel:
jsr b9SetCelAsm
rts


; b9UpdateLoopAndCel
; ------------------
; void _b9UpdateLoopAndCel(ViewTable* localViewTab, byte entryNum, byte loopNum)
; Purpose: Updates the animation loop and cel (frame) of a view object based on its direction,
; number of loops, and timing conditions. Used in a game engine to manage sprite animations,
; ensuring correct animation sequences (e.g., walking left, right, or stopped) are displayed.
; WARNING: Non-conventional calling. Assumes arguments are pre-loaded in zero page
; Inputs:
;   - VIEW_POS_LOCAL_VIEW_TAB: Pointer to the view table containing object properties
;     (direction, number of loops, flags, step time count, cycle time count, current loop).
;   - Y register: Used to index into the view table at specific offsets.
; Outputs:
;   - Updates VIEW_POS_NEW_LOOP with the new loop number based on direction.
;   - Updates VIEW_POS_LOOP_NUM when a new loop is set.
;   - Modifies cycle time count and advances cel in the view table when appropriate.
;   - Calls b9SetLoop and b9AdvanceCel subroutines to apply changes.
; Flow:
;   1. Initializes new loop to Stopped state.
;   2. Checks for fixed loop flag; skips loop selection if set.
;   3. Determines number of loops (2, 3, or 4) and selects new loop from lookup tables (twoLoop or fourLoop).
;   4. Updates loop if step time allows and new loop differs from current loop.
;   5. If cycling, manages cycle time count and advances cel when count reaches zero.
;   6. Resets cycle time and returns.
; Notes:
;   - Likely part of a game engine (e.g., Sierra's AGI system).
;   - Skips a 'kq4 check' (possibly King's Quest IV-specific logic).
;   - Assumes b9SetLoop and b9AdvanceCel subroutines handle low-level updates.

_b9UpdateLoopAndCel:
sta VIEW_POS_LOOP_NUM
jsr popa
sta VIEW_POS_ENTRY_NUM
jsr popax
sta VIEW_POS_LOCAL_VIEW_TAB
stx VIEW_POS_LOCAL_VIEW_TAB

b9UpdateLoopAndCelAsm:
.scope
    ; Constants for movement directions and states
    S = 4  ; Stopped
    R = 0  ; Right
    L = 1  ; Left
    F = 2  ; Forward
    B = 3  ; Backward


bra @start
    ; Define the twoLoop table
    ; Maps direction to loop number for objects with 2 or 3 loops
@twoLoop:
       .byte S, S, R, R, R, S, L, L, L  ; Lookup table for loop selection

    ; Define the fourLoop table
    ; Maps direction to loop number for objects with 4 loops
@fourLoop:
        .byte S, B, R, R, R, F, L, L, L  ; Lookup table for loop selection

    ; Initialize new loop to Stopped state
@start:
    lda #S
    sta VIEW_POS_NEW_LOOP

@checkFixedLoop:
    ; Check if the object has a fixed loop flag set
    ldy _offsetOfFlags
    iny
    lda (VIEW_POS_LOCAL_VIEW_TAB),y
    and #>FIXEDLOOP
    bne @checkIfLoopShouldBeSet  ; Skip to loop setting if fixed loop is set

@getNewLoopBasedOnDirection:
    ; Get the number of loops for the current view
    ldy _offsetOfNumberOfLoopsVT
    lda (VIEW_POS_LOCAL_VIEW_TAB),y

@checkForTwoOrThreeLoops:
    ; Check if the view has 2 loops  
    cmp #$2
    beq @twoOrThreeLoop
    ; Check if the view has 3 loops
    cmp #$3
    bne @checkForFourLoops
@twoOrThreeLoop:   
    ; For 2 or 3 loops, get the direction and map to new loop using twoLoop table
    ldy _offsetOfDirection
    lda (VIEW_POS_LOCAL_VIEW_TAB),y
    tay
    lda @twoLoop,y
    sta VIEW_POS_NEW_LOOP
    bra @checkIfLoopShouldBeSet

@checkForFourLoops:
    ; Check if the view has 4 loops
    cmp #$4
    bne @checkIfLoopShouldBeSet
    ; For 4 loops, get the direction and map to new loop using fourLoop table    
    ldy _offsetOfDirection
    lda (VIEW_POS_LOCAL_VIEW_TAB),y
    tay
    lda @fourLoop,y
    sta VIEW_POS_NEW_LOOP
    ; Note: Skips kq4 check (commented as not implemented)

@checkIfLoopShouldBeSet:  
    ; Check if step time count is 1 (time to update loop)
    ldy _offsetOfStepTimeCount
    lda (VIEW_POS_LOCAL_VIEW_TAB),y
    cmp #$1
    bne @checkIfCelShouldBeAdvanced  ; Skip if not time to update
    ; Check if new loop is Stopped
    lda VIEW_POS_NEW_LOOP
    cmp #S
    beq @checkIfCelShouldBeAdvanced  ; Skip if new loop is Stopped
    ; Compare current loop with new loop
    ldy _offsetOfCurrentLoop
    lda (VIEW_POS_LOCAL_VIEW_TAB),y
    cmp VIEW_POS_NEW_LOOP
    beq @checkIfCelShouldBeAdvanced  ; Skip if they're the same
    ; Update the loop number and call subroutine to set it
    lda VIEW_POS_NEW_LOOP
    sta VIEW_POS_LOOP_NUM
    
    SPRITE_DEBUG ;2
    jsr b9SetLoopAsm
    SPRITE_DEBUG ;5

@checkIfCelShouldBeAdvanced:
    ; Check if the object is cycling (animation active)
    ldy _offsetOfFlags
    lda (VIEW_POS_LOCAL_VIEW_TAB),y
    and #CYCLING
    beq @return  ; Exit if not cycling
 
    ; Check cycle time count
    ldy _offsetOfCycleTimeCount
    lda (VIEW_POS_LOCAL_VIEW_TAB),y
    beq @return  ; Exit if cycle time is zero
    
    @callAdvanceCel:
    ; Decrease cycle time count
    dec
    sta (VIEW_POS_LOCAL_VIEW_TAB),y
    bne @return  ; Exit if cycle time count is not zero
    ; Advance to next cel (animation frame)
    SPRITE_DEBUG ;6
    jsr b9AdvanceCel
    SPRITE_DEBUG ;7

    ; Reset cycle time count to initial cycle time
    ldy _offsetOfCycleTime
    lda (VIEW_POS_LOCAL_VIEW_TAB),y
    ldy _offsetOfCycleTimeCount
    sta (VIEW_POS_LOCAL_VIEW_TAB),y

@return:
    ; Return from subroutine
    rts
.endscope

; b9AdvanceCel
; -------------
; Purpose:
;   Advance the sprite's cel (frame) according to CycleType:
;     - Normal:        ++cel, wrap to 0 past last
;     - EndLoop:       advance until last cel, then set flag + stop cycling
;     - ReverseLoop:   decrement until 0, then set flag + stop cycling
;     - Reverse:       --cel, wrap to last from 0
;
; Parity:
;   This routine directly mirrors the AdvanceCel() logic from the C# version.
;
; Calling/Assumptions:
;   - VIEW_POS_LOCAL_VIEW_TAB points to the per-view state table (zero-page pointer).
;   - Offsets (_offsetOf*) index fields within that table via (VIEW_POS_LOCAL_VIEW_TAB),Y.
;   - VIEW_POS_THE_CEL is a working register for the cel index.
;   - VIEW_POS_LAST_CEL is used as a scratch register (NumberOfCels - 1).
;
; Inputs:
;   - NoAdvance: non-zero → skip advance for this frame, then clear.
;   - CurrentCel: current cel index.
;   - NumberOfCels: total cel count.
;   - CycleType: 0=Normal, 1=EndLoop, 2=ReverseLoop, 3=Reverse.
;   - Flags: bitfield containing CYCLING.
;   - Param1: flag index for EndLoop/ReverseLoop finish signaling.
;
; Outputs/Side Effects:
;   - Advances cel per CycleType with wrap or stop behavior.
;   - On EndLoop/ReverseLoop finish: sets state.Flags[Param1]=true,
;     clears CYCLING bit, sets Direction=0 and CycleType=Normal.
;   - Updates VIEW_POS_CEL_NUM and calls b9SetCel.
;
; Notes:
;   - Requires constant CYCLING_INV = $FF ^ CYCLING (bitwise inverse mask).
;   - 65C02-only (uses STZ, BRA). No TRB used because TRB doesn’t support (zp),Y.

b9AdvanceCel:
.scope
    bra @start                     ; skip over jump table

; ------------------------------------------------------------------
; Jump table: CycleType * 2 → handler address
; 0 = Normal, 1 = EndLoop, 2 = ReverseLoop, 3 = Reverse
; ------------------------------------------------------------------
@b9AdvanceCelJmpTable:
    .addr @normal
    .addr @endLoop
    .addr @reverseLoop
    .addr @reverse

; ------------------------------------------------------------------
@start:
    ; Early-out if NoAdvance is set this frame; also clear it for next frame.
    
    ldy _offsetOfNoAdvance
    lda (VIEW_POS_LOCAL_VIEW_TAB),y
    beq @advanceCel                ; 0 = advance, non-zero = skip

@setNoAdvanceAndReturn:
    lda #$00
    sta (VIEW_POS_LOCAL_VIEW_TAB),y
    rts

; ------------------------------------------------------------------
@advanceCel:
    ; theCel ← CurrentCel (into working register)

    ldy _offsetOfCurrentCel
    lda (VIEW_POS_LOCAL_VIEW_TAB),y
    sta VIEW_POS_THE_CEL

    ; lastCel ← NumberOfCels - 1 (scratch)
    ldy _offsetOfNumberOfCelsVT
    lda (VIEW_POS_LOCAL_VIEW_TAB),y
    dec A
    sta VIEW_POS_LAST_CEL

    ; Dispatch to handler by CycleType
    ldy _offsetOfCycleStatus
    lda (VIEW_POS_LOCAL_VIEW_TAB),y
    asl A                          ; multiply by 2 for 16-bit table
    tay
    lda @b9AdvanceCelJmpTable,y
    sta sreg
    lda @b9AdvanceCelJmpTable+1,y
    sta sreg+1
    jmp (sreg)

; ------------------------------------------------------------------
@normal:
    ; Normal: ++cel, wrap to 0 if > lastCel
    lda VIEW_POS_THE_CEL
    inc A
    cmp VIEW_POS_LAST_CEL          ; sets carry if >= lastCel
    sta VIEW_POS_THE_CEL           ; store incremented value
    beq @setCel                    ; if == lastCel → stop increment
    bcc @setCel                    ; if < lastCel → keep value
    stz VIEW_POS_THE_CEL           ; if > lastCel → wrap to 0
    bra @setCel

; ------------------------------------------------------------------
@endLoop:
    ; EndLoop: advance until lastCel, then finish (set flag, stop cycling)
    lda VIEW_POS_THE_CEL
    cmp VIEW_POS_LAST_CEL
    bcs @endLoopAction             ; already at/past last → finish

    lda VIEW_POS_THE_CEL
    inc A
    cmp VIEW_POS_LAST_CEL
    sta VIEW_POS_THE_CEL
    bne @setCel                    ; not yet last → continue

@endLoopAction:
    ; state.Flags[Param1] = true
    ldy _offsetOfParam1
    lda (VIEW_POS_LOCAL_VIEW_TAB),y
    SET_FLAG_NON_INTERPRETER sreg

    ; Cycle=false → clear CYCLING bit in Flags
    ldy _offsetOfFlags
    lda (VIEW_POS_LOCAL_VIEW_TAB),y

    and #CYCLING ^ $FF
    sta (VIEW_POS_LOCAL_VIEW_TAB),y

    ; Direction = 0
    ldy _offsetOfDirection
    lda #$00
    sta (VIEW_POS_LOCAL_VIEW_TAB),y

    ; CycleType = Normal
    ldy _offsetOfCycleStatus
    lda #MOTION_NORMAL
    sta (VIEW_POS_LOCAL_VIEW_TAB),y
    bra @setCel

; ------------------------------------------------------------------
@reverseLoop:
    ; ReverseLoop: decrement until 0, then finish (set flag, stop cycling)
    lda VIEW_POS_THE_CEL
    beq @endLoopAction             ; already 0 → finish
    dec                            ; decrement accumulator
    sta VIEW_POS_THE_CEL
    bne @setCel                    ; not yet 0 → continue
    bra @endLoopAction             ; now 0 → finish

; ------------------------------------------------------------------
@reverse:
    ; Reverse: --cel, wrap from 0 → lastCel
    lda VIEW_POS_THE_CEL
    beq @setCelToLastCel           ; if 0 → wrap
@minusCel:
    dec VIEW_POS_THE_CEL           ; else decrement
    bra @setCel
@setCelToLastCel:
    lda VIEW_POS_LAST_CEL
    sta VIEW_POS_THE_CEL           ; wrap to last

; ------------------------------------------------------------------
@setCel:
    ; Apply: write cel and call setter
    lda VIEW_POS_THE_CEL
    sta VIEW_POS_CEL_NUM

SPRITE_DEBUG ;3
    jsr b9SetCelAsm
SPRITE_DEBUG ;4
@return:
    rts
.endscope
b9ObjectList: .res VIEW_TABLE_SIZE * 2
b9RedrawOnly: .byte FALSE

; =============================================================================
; void b9UpdateObjects()
; -----------------------------------------------------------------------------
;   Purpose:
;       Updates all currently visible animated objects (sprites/actors).
;       This is the main per-frame update routine for the sprite/object system.
;
;   Parameters:
;       None
;
;   Returns:
;       Nothing (void)
;
;   Description:
;       1. Builds a list of all objects marked as DRAWN (visible).
;       2. Sorts the list by drawing priority:
;            - Primary key: Priority field (higher value = drawn later = appears on top)
;            - Tie-breaker: When priorities are equal, Y position is used.
;              Lower Y position = drawn first (appears behind)
;              Higher Y position = drawn later (appears in front)
;       3. Blits (draws) all objects in the final sorted order using the AGI blit system.
;       4. For each object, updates its previous X/Y position and sets the "stopped" flag
;          (1 if the object did not move this frame, 0 if it did move).
;
;   Notes:
;       - Uses a lightweight insertion-sort style (bubble) algorithm, efficient for small
;         numbers of on-screen objects.
;       - Sound and timer IRQs remain available while graphics IRQ work is deferred.
;         The complete sprite queue is terminated before graphics IRQs can resume.
;       - Calls into the AGI engine for actual blitting (_agiBlit).
; =============================================================================

; A blocking command can need the current DRAWN set before the animation
; pass. Blit it in the usual priority order without committing movement.
b9RedrawObjects:
        lda #TRUE
        bra b9BuildSpriteBatch

b9UpdateObjects:
        lda #FALSE
b9BuildSpriteBatch:
        sta b9RedrawOnly

        jsr _beginPictureUpdate
        pha                             ; Preserve the caller's I state for the whole batch

        stz UPDATE_OBJ_NUM_OBJS         ; Reset number of objects to update this frame

        ; Set indirect jump target to the routine that populates the object list
        lda #<b9PrepareUpdateObjectsList
        sta loopMethodToCall + 1
        lda #>b9PrepareUpdateObjectsList
        sta loopMethodToCall + 2

        ; Populate b9ObjectList with all objects that have the DRAWN flag set
        lda #DRAWN
        jsr b9LoopThroughAnimatedObjects

        lsr UPDATE_OBJ_NUM_OBJS         ; Adjust count (list stores 2-byte pointers)
        beq @exit                       ; No objects to process → exit early

        ldx #$1                        ; Start from second element (index 1)

@outerLoopCheck:
        cpx UPDATE_OBJ_NUM_OBJS
        bcs @outerLoopEnd               ; X >= num objects → sorting finished

        stx UPDATE_OBJ_I                ; Save outer loop index

@innerLoopCheck:
        cpx #$0
        beq @innerLoopEnd               ; Reached start of list

        ; Load pointers for two adjacent objects in the list
        txa
        asl                             ; X * 2 because each entry is a 16-bit pointer
        tay

        lda b9ObjectList - 2,y          ; Previous object (M1)
        sta UPDATE_OBJ_M1
        lda b9ObjectList - 1,y
        sta UPDATE_OBJ_M1 + 1

        lda b9ObjectList,y              ; Current object
        sta UPDATE_OBJ
        lda b9ObjectList + 1,y
        sta UPDATE_OBJ + 1

        SPRITE_DEBUG_NEXT_RUN           ; Debug hook (usually NOP in release builds)

        sty UPDATE_OBJ_J                ; Save current list offset for potential swap

        ; === Main priority comparison ===
        ; Higher priority value = drawn later = appears on top of lower priority objects
        ldy _offsetOfPriority
        lda (UPDATE_OBJ),y              ; Current object's priority
        cmp (UPDATE_OBJ_M1),y           ; vs previous object's priority
        bcc @innerLoopEnd               ; Current < previous → correct order, stop bubbling
        beq @tieBreak                   ; Priorities equal → use Y position as tie-breaker

@swap:
        ; Swap the two pointers so the higher-priority object moves toward the end of the list
        ldy UPDATE_OBJ_J
        lda UPDATE_OBJ_M1
        sta b9ObjectList,y
        lda UPDATE_OBJ_M1 + 1
        sta b9ObjectList + 1, y

        lda UPDATE_OBJ
        sta b9ObjectList - 2,y
        lda UPDATE_OBJ + 1
        sta b9ObjectList - 1, y

        dex                             ; Continue bubbling the higher priority object right
        bra @innerLoopCheck

@innerLoopEnd:
        ldx UPDATE_OBJ_I                ; Restore outer index
        inx
        bra @outerLoopCheck

@outerLoopEnd:
        jsr b9AgiBlitLoop               ; Draw all objects in final sorted order

@exit:
        JSRFAR _bETerminateSpriteBuffer, SPRITE_UPDATES_BANK
        pla
        jsr _endPictureUpdate           ; The entire sprite queue is ready to commit
        rts


; -----------------------------------------------------------------------------
; Tie-breaker for objects with equal priority
; When priority values are identical, Y position is used as tie-breaker:
;   - Lower Y position = drawn first (appears behind)
;   - Higher Y position = drawn later (appears in front)
;
; Objects with the FIXEDPRIORITY flag set use a pre-computed priority table
; instead of their raw screen Y coordinate.
; -----------------------------------------------------------------------------
@tieBreak:
        phx                             ; Preserve X

        ; Get effective Y for current object → sreg2
        lda UPDATE_OBJ
        sta sreg
        lda UPDATE_OBJ + 1
        sta sreg + 1
        jsr @getY
        sta sreg2

        ; Get effective Y for previous object (M1) → sreg2+1
        lda UPDATE_OBJ_M1
        sta sreg
        lda UPDATE_OBJ_M1 + 1
        sta sreg + 1
        jsr @getY
        sta sreg2 + 1

        plx

        lda sreg2 + 1                   ; Previous object's effective Y
        cmp sreg2                       ; vs current object's effective Y
        bcs @innerLoopEnd               ; Previous Y >= current Y → already correct order
        bcc @swap                       ; Previous Y < current Y → swap (current should be drawn later)


; Helper: Return the effective Y value used for tie-breaking
@getY:
        ldy _offsetOfYPos
        lda (sreg),y
        tax                             ; X = raw Y coordinate

        ldy _offsetOfFlags
        lda (sreg),y
        and #FIXEDPRIORITY
        bne @getPriorityBase            ; Fixed priority objects use lookup table

        txa                             ; Normal objects use raw Y position
        rts

@getPriorityBase:
        lda _b9PreComputedPriority,x    ; Lookup precomputed base priority
        rts


; =============================================================================
; b9AgiBlitLoop
; -----------------------------------------------------------------------------
; Blits every object in the sorted b9ObjectList using the AGI blit routine.
; Also updates each object's previous X/Y position and "stopped" flag.
;
; The "stopped" flag indicates whether the object changed position this frame.
; It is set to 1 if the object did not move, and 0 if it did move.
; =============================================================================

b9AgiBlitLoop:
        stz UPDATE_OBJECTS_COUNTER      ; Reset counter

        ; Double the object count (each list entry is 2 bytes)
        lda UPDATE_OBJ_NUM_OBJS
        asl
        sta UPDATE_OBJ_NUM_OBJS

        ldy #$0

@agiBlitLoopDo:
        ; Load current object pointer into VIEW_POS_LOCAL_VIEW_TAB
        lda b9ObjectList,y
        sta VIEW_POS_LOCAL_VIEW_TAB
        lda b9ObjectList + 1,y
        sta VIEW_POS_LOCAL_VIEW_TAB + 1

        ; Call AGI blit routine: _agiBlit(entryNum, 0)
        ldy _offsetOfEntryNum
        lda (VIEW_POS_LOCAL_VIEW_TAB),y
        jsr pusha
        lda #$0
        jsr _agiBlit
        ; TODO: Handle blit failure gracefully

        lda b9RedrawOnly
        bne @agiBlitLoopWhile           ; Leave previous X/Y and stopped for the animation pass

        ; Detect if object moved this frame by comparing current vs previous position
        ldy _offsetOfXPos
        lda (VIEW_POS_LOCAL_VIEW_TAB),y
        ldy _offsetOfPrevX
        cmp (VIEW_POS_LOCAL_VIEW_TAB),y
        bne @resetPrevious

        ldy _offsetOfYPos
        lda (VIEW_POS_LOCAL_VIEW_TAB),y
        ldy _offsetOfPrevY
        cmp (VIEW_POS_LOCAL_VIEW_TAB),y
        bne @resetPrevious

@stopped:
        ; Object did not move this frame → set stopped flag to 1
        ldy _offsetOfStopped
        lda #$1
        sta (VIEW_POS_LOCAL_VIEW_TAB),y
        bra @agiBlitLoopWhile

@resetPrevious:
        ; Object moved this frame → update previous X/Y and clear stopped flag (set to 0)
        ldy _offsetOfXPos
        lda (VIEW_POS_LOCAL_VIEW_TAB),y
        ldy _offsetOfPrevX
        sta (VIEW_POS_LOCAL_VIEW_TAB),y

        ldy _offsetOfYPos
        lda (VIEW_POS_LOCAL_VIEW_TAB),y
        ldy _offsetOfPrevY
        sta (VIEW_POS_LOCAL_VIEW_TAB),y

        ldy _offsetOfStopped
        lda #$0
        sta (VIEW_POS_LOCAL_VIEW_TAB),y

@agiBlitLoopWhile:
        ; Advance to next object (step by 2 bytes)
        ldy UPDATE_OBJECTS_COUNTER
        iny
        iny
        sty UPDATE_OBJECTS_COUNTER
        cpy UPDATE_OBJ_NUM_OBJS
        bcc @agiBlitLoopDo

        rts


; =============================================================================
; void b9PrepareUpdateObjectsList(void)
; -----------------------------------------------------------------------------
; C-style function header:
;
;   Purpose:
;       Adds the current object (pointed to by VIEW_POS_LOCAL_VIEW_TAB) to the
;       list of objects that will be updated and drawn this frame.
;
;   Parameters:
;       None (uses global state)
;
;   Returns:
;       Nothing (void)
;
;   Description:
;       This routine is called from inside b9LoopThroughAnimatedObjects (which is
;       invoked via an indirect jump from b9UpdateObjects). It appends the current
;       object pointer to b9ObjectList and increments the object counter.
;
;       It is designed to be called repeatedly in a loop elsewhere in the engine.
;       Each call adds one 16-bit object pointer to the list.
;
;   Side effects:
;       - Modifies b9ObjectList[] (appends a new entry)
;       - Increments UPDATE_OBJ_NUM_OBJS by 2 (since each entry is 2 bytes)
;
;   Notes:
;       This is a very lightweight "list builder" helper. The actual looping and
;       decision-making (which objects to include) happens in the calling loop
;       (b9LoopThroughAnimatedObjects).
; =============================================================================

b9PrepareUpdateObjectsList:
        ldy UPDATE_OBJ_NUM_OBJS         ; Load current list insertion index

        ; Store the 16-bit pointer to the current object
        lda VIEW_POS_LOCAL_VIEW_TAB
        sta b9ObjectList,y
        lda VIEW_POS_LOCAL_VIEW_TAB + 1
        sta b9ObjectList + 1,y

        iny                             ; Advance index by 2 bytes (for next pointer)
        iny
        sty UPDATE_OBJ_NUM_OBJS         ; Update the total object count

        rts

; _b9AnimateObjects
; ----------------
; Purpose:
;   Implements the two–pass object-update pipeline for all animated views.
;   Pass 1 calls b9UpdateLoopAndCel for each active object.
;   Pass 2 calls b9UpdatePositionAsm for each active object.
;
; Parity:
;   Mirrors the C# AnimateObjects() method:
;       1. For each AnimatedObject → UpdateLoopAndCel()
;       2. Reset EGOEDGE / OBJHIT / OBJEDGE
;       3. For each AnimatedObject → UpdatePosition()
;       4. Clear Ego’s “StayOnLand/StayOnWater” flags
;   The per-entry guard `(ANIMATED | UPDATE | DRAWN)` is identical to
;   the C# caller-side guard; both passes use the same condition.
;
; Calling/Assumptions:
;   - _viewtab points to the start of the 256-entry view table.
;   - VIEW_POS_LOCAL_VIEW_TAB is a zero-page pointer into that table.
;   - Each entry has fixed stride `_sizeOfViewTab`.
;   - _offsetOfFlags gives the offset of the flag byte within an entry.
;   - loopMethodToCall is patched with the target subroutine for the pass.
;   - 256 entries exactly; X rolls 0→255→0 as in AGI.
;
; Inputs:
;   - Global view table (_viewtab) containing per-object state.
;   - Each object’s flag bits determine inclusion in the update.
;
; Outputs/Side Effects:
;   - Updates loops/cels and then positions for all active objects.
;   - Clears per-frame EGOEDGE / OBJHIT / OBJEDGE variables.
;   - Clears Ego’s ONLAND/ONWATER constraint bits.
;
; Notes:
;   - Both passes share b9LoopThroughAnimatedObjects for iteration.
;   - STZ clears VIEW_POS_NEW_LOOP only in Pass 1 to match C#.
;   - Self-modifying JSR operands (loopMethodToCall) must reside in RAM.
; ---------------------------------------------------------------------

_b9AnimateObjects:
    SPRITE_DEBUG ;1

    ; Point shared loop at b9UpdateLoopAndCel
    lda #<b9UpdateLoopAndCelAsm
    sta loopMethodToCall + 1
    lda #>b9UpdateLoopAndCelAsm
    sta loopMethodToCall + 2
    
    lda #ANIMATED | UPDATE | DRAWN
    jsr b9LoopThroughAnimatedObjects
    SPRITE_DEBUG ;8

@resetEgoEdgeValues:
    ; Reset per-frame variables (EGOEDGE, OBJHIT, OBJEDGE)
    ldx #$0
    lda #EGOEDGE
    SET_VAR_NON_INTERPRETER sreg
    ldx #$0
    lda #OBJHIT
    SET_VAR_NON_INTERPRETER sreg
    ldx #$0
    lda #OBJEDGE
    SET_VAR_NON_INTERPRETER sreg
    

    SPRITE_DEBUG ;9
    ; --- Pass 2: Update position ---
    lda #<b9UpdatePositionAsm
    sta loopMethodToCall + 1
    lda #>b9UpdatePositionAsm
    sta loopMethodToCall + 2

    lda #ANIMATED | UPDATE | DRAWN
    jsr b9LoopThroughAnimatedObjects
    SPRITE_DEBUG ;14


    jsr b9UpdateObjects

    ; --- Final: clear Ego land/water bits (StayOnLand/StayOnWater) ---
    lda #<_viewtab
    sta VIEW_POS_LOCAL_VIEW_TAB
    lda #>_viewtab
    sta VIEW_POS_LOCAL_VIEW_TAB + 1
    ; If Ego is not the first entry, advance pointer by EgoIndex * _sizeOfViewTab

    lda #(>ONLAND | >ONWATER) ^ $FF     ; Invert mask for clear
    ldy _offsetOfFlags            ; High-byte flags
    iny
    and (VIEW_POS_LOCAL_VIEW_TAB),y
    sta (VIEW_POS_LOCAL_VIEW_TAB),y

    SPRITE_DEBUG ;15
    SPRITE_DEBUG_NEXT_RUN
    rts


; AGI block() is independent of both picture control lines and other objects.
; Keep its state with the view table in bank 9.
b9BlockActive: .byte FALSE
b9BlockLeft:   .byte 0
b9BlockTop:    .byte 0
b9BlockRight:  .byte 0
b9BlockBottom: .byte 0

.export _b9ClearBlock
_b9ClearBlock:
    stz b9BlockActive
    rts

b9UpdateObjectDirection:
    GET_STRUCT_8_STORED_OFFSET _offsetOfStepTimeCount, VIEW_POS_LOCAL_VIEW_TAB
    cmp #1
    bne @return
    GET_STRUCT_8_STORED_OFFSET _offsetOfMotion, VIEW_POS_LOCAL_VIEW_TAB
    beq @checkBlock                 ; Player-directed movement also observes blocks.

    ; Completing move.obj can point VIEW_POS_LOCAL_VIEW_TAB at a temporary
    ; copy. Restore the iterator's pointer before reading the chosen direction.
    lda VIEW_POS_LOCAL_VIEW_TAB
    pha
    lda VIEW_POS_LOCAL_VIEW_TAB + 1
    pha
    lda VIEW_POS_ENTRY_NUM
    TRAMPOLINE #MOVEMENT_BANK, _bADetermineMovement
    pla
    sta VIEW_POS_LOCAL_VIEW_TAB + 1
    pla
    sta VIEW_POS_LOCAL_VIEW_TAB

@checkBlock:
    lda b9BlockActive
    beq @return
    GET_STRUCT_8_STORED_OFFSET _offsetOfFlags, VIEW_POS_LOCAL_VIEW_TAB
    and #IGNOREBLOCKS
    bne @return
    GET_STRUCT_8_STORED_OFFSET _offsetOfDirection, VIEW_POS_LOCAL_VIEW_TAB
    beq @return
    tax
    jmp b9CheckBlock
@return:
    rts

; void b9CheckBlock(ViewTable *obj, byte direction)
; VIEW_POS_LOCAL_VIEW_TAB points to obj, X holds direction.
; Before the logic scan, check the left end of the baseline:
;   nextX = x + xs_tab[direction] * obj->stepSize;
;   nextY = y + ys_tab[direction] * obj->stepSize;
;   if (inside(x, y) != inside(nextX, nextY)) {
;       obj->direction = 0;
;       if (obj == ego) var[6] = 0;
;   }
b9CheckBlock:
    GET_STRUCT_8_STORED_OFFSET _offsetOfXPos, VIEW_POS_LOCAL_VIEW_TAB, sreg
    GET_STRUCT_8_STORED_OFFSET _offsetOfYPos, VIEW_POS_LOCAL_VIEW_TAB, sreg + 1
    jsr @inside
    pha

    lda sreg
    ldy xs_tab,x
    jsr @stepAxis
    sta sreg
    lda sreg + 1
    ldy ys_tab,x
    jsr @stepAxis
    sta sreg + 1
    jsr @inside
    sta sreg
    pla
    cmp sreg
    beq @done
    ldy _offsetOfDirection
    lda #0
    sta (VIEW_POS_LOCAL_VIEW_TAB),y
    lda VIEW_POS_ENTRY_NUM
    bne @done
    stz SET_VAR_OFFSET + EGODIR    ; b6Interpret reloads ego's direction from v6.
@done:
    rts

; A is the coordinate, Y is -1, 0 or +1. A step beyond the byte range
; cannot end inside any block. Return 0 in that case to avoid wrapping.
@stepAxis:
    cpy #0
    beq @stepped
    bmi @subtract
    ldy _offsetOfStepSize
    clc
    adc (VIEW_POS_LOCAL_VIEW_TAB),y
    bcc @stepped
    bra @outOfRange
@subtract:
    ldy _offsetOfStepSize
    sec
    sbc (VIEW_POS_LOCAL_VIEW_TAB),y
    bcs @stepped
@outOfRange:
    lda #0
@stepped:
    rts

; The edges are outside, so the player can reach a trigger on the boundary.
@inside:
    lda b9BlockLeft
    cmp sreg
    bcs @no
    lda sreg
    cmp b9BlockRight
    bcs @no
    lda b9BlockTop
    cmp sreg + 1
    bcs @no
    lda sreg + 1
    cmp b9BlockBottom
    bcs @no
    lda #TRUE
    rts
@no:
    lda #FALSE
    rts

; void b9LoopThroughAnimatedObjects(uint8_t requiredFlagsMask)
; -----------------------------------------------------------------------------
; Purpose:
; Iterate over the view table (VIEW_TABLE_SIZE entries, currently 20).
;
; For each view object:
;   - Load its flags byte at offset _offsetOfFlags
;   - AND it with the value in LOOP_THROUGH_ANIMATED_CONDITION
;   - If the result exactly equals LOOP_THROUGH_ANIMATED_CONDITION,
;     then the object matches → proceed to call the per-object routine
;   - Otherwise, skip to the next entry
;
; The actual processing for matching objects is performed by the routine
; whose address is currently patched into the jsr instruction at loopMethodToCall.
; This address is dynamically updated by the caller depending on the processing
; phase/pass (e.g. update position & cel, draw, animate cycle, etc.).
;
b9LoopThroughAnimatedObjects:
    
    sta LOOP_THROUGH_ANIMATED_CONDITION
    
    ; Initialize table pointer
    lda #<_viewtab
    sta VIEW_POS_LOCAL_VIEW_TAB
    lda #>_viewtab
    sta VIEW_POS_LOCAL_VIEW_TAB + 1

    ldx #$0

animatedObjectsLoop:
    ; Test for ANIMATED|UPDATE|DRAWN
    lda LOOP_THROUGH_ANIMATED_CONDITION
    ldy _offsetOfFlags
    and (VIEW_POS_LOCAL_VIEW_TAB),y
    cmp LOOP_THROUGH_ANIMATED_CONDITION
    bne calculateNextAddress

updateLoopAndCel:
    ; Prepare entry index
    stx VIEW_POS_ENTRY_NUM

    ; Clear VIEW_POS_NEW_LOOP (harmless in Pass 2; C# parity OK)
    stz VIEW_POS_NEW_LOOP

loopMethodToCall:
    jsr b9UpdateLoopAndCelAsm              ; Patched per pass

    ; Restore X from saved entry index
    ldx VIEW_POS_ENTRY_NUM

calculateNextAddress:
    ; Advance pointer to next entry
    clc
    lda _sizeOfViewTab
    adc VIEW_POS_LOCAL_VIEW_TAB
    sta VIEW_POS_LOCAL_VIEW_TAB
    lda #$0
    adc VIEW_POS_LOCAL_VIEW_TAB + 1
    sta VIEW_POS_LOCAL_VIEW_TAB + 1
    inx

    cpx #VIEW_TABLE_SIZE
    bne animatedObjectsLoop

    rts


_b9UpdateObjectDirections:
lda #<b9UpdateObjectDirection
sta loopMethodToCall + 1
lda #>b9UpdateObjectDirection
sta loopMethodToCall + 2

lda #ANIMATED | UPDATE | DRAWN
jsr b9LoopThroughAnimatedObjects
    
rts

.endif


; Split a cel into row-major pieces of at most 32 AGI pixels by 64 rows.
; The public Cel layout is unchanged: a same-bank table of 16-bit pointers,
; followed by one ordinary RLE stream per piece. Mirroring remains a renderer
; operation; these streams always retain the source pixel order.
.ifndef SPLITVIEW_INC
SPLITVIEW_INC = 1
.include "global.s"

.import _b10BankedAlloc
; Also used by the other assembly modules included by main.s.
.import _b5RefreshBuffer
.import _memCpyBankedBetween

MAX_SPLIT_SEGMENTS = 16
POINTER_TO_SPLIT_DATA_SIZE = MAX_SPLIT_SEGMENTS * 2
SPLIT_BUFFER_SIZE = 4000

; These temporaries are private to this guarded preprocessing operation.
SPL_WIDTH = ZP_TMP_2
SPL_HEIGHT = ZP_TMP_2 + 1
SPL_SOURCE_BANK = ZP_TMP_3
SPL_READ_POINTER = ZP_TMP_4
SPL_ALLOC_BANK = ZP_TMP_5
SPL_ALLOC_POINTER = ZP_TMP_6
SPL_TOTAL_SIZE = ZP_TMP_7
SPL_SOURCE_POINTER = ZP_TMP_8
SPL_WRITE_PASS = ZP_TMP_9
SPL_COLUMNS = ZP_TMP_9 + 1
SPL_SEGMENTS = ZP_TMP_10
SPL_POINTER_BYTES = ZP_TMP_10 + 1
SPL_ROWS = ZP_TMP_12
SPL_INVALID = ZP_TMP_12 + 1
SPL_CEL_POINTER = ZP_TMP_13
SPL_ROW = ZP_TMP_14
SPL_ROW_BASE = ZP_TMP_14 + 1
SPL_COLUMN = ZP_TMP_16
SPL_X = ZP_TMP_16 + 1
SPL_RUN_LEFT = ZP_TMP_17
SPL_RUN_COLOUR = ZP_TMP_17 + 1
SPL_CHUNK = ZP_TMP_18
SPL_OUTPUT_VALUE = ZP_TMP_18 + 1
SPL_OUTPUT_POINTER = ZP_TMP_19
SPL_NEXT_POINTER = ZP_TMP_20

.segment "BANKRAM0E"
; The bulk renderer caches at most sixteen pointers here.
bESplitAddressesBuffer: .res POINTER_TO_SPLIT_DATA_SIZE
splitSavedIrqState: .byte 0

; void bESplitCel(Cel *cel)
; cel is in unbanked RAM, as supplied by b9LoadViewFile. The first pass only
; counts bytes; the second writes into one exact-size banked allocation. No
; piece is limited to an equal share of the old 4000-byte scratch buffer.
_bESplitCel:
    pha
    phx
    jsr _beginPictureUpdate
    sta splitSavedIrqState
    plx
    pla
    sta SPL_CEL_POINTER
    stx SPL_CEL_POINTER + 1

    GET_STRUCT_8_STORED_OFFSET _offsetOfCelWidth, SPL_CEL_POINTER, SPL_WIDTH
    GET_STRUCT_8_STORED_OFFSET _offsetOfCelHeight, SPL_CEL_POINTER, SPL_HEIGHT
    lda SPL_WIDTH
    bne :+
    jmp @invalidDimensions
:
    lda SPL_HEIGHT
    bne :+
    jmp @invalidDimensions
:

    ; Work in AGI pixels: doubling a byte width first would wrap at 128.
    lda SPL_WIDTH
    dec
    lsr
    lsr
    lsr
    lsr
    lsr
    inc
    sta SPL_COLUMNS
    lda SPL_HEIGHT
    dec
    lsr
    lsr
    lsr
    lsr
    lsr
    lsr
    inc
    sta SPL_ROWS

    lda #0
    ldx SPL_ROWS
@countPieces:
    clc
    adc SPL_COLUMNS
    dex
    bne @countPieces
    cmp #MAX_SPLIT_SEGMENTS + 1
    bcc :+
    jmp @invalidDimensions
:
    sta SPL_SEGMENTS
    asl
    sta SPL_POINTER_BYTES

    GET_STRUCT_16_STORED_OFFSET _offsetOfBmp, SPL_CEL_POINTER, SPL_SOURCE_POINTER
    GET_STRUCT_8_STORED_OFFSET _offsetOfBmpBank, SPL_CEL_POINTER, SPL_SOURCE_BANK
    TRAMPOLINE #SPLIT_BUFFER_BANK, bCCountSplit
    sta SPL_TOTAL_SIZE
    stx SPL_TOTAL_SIZE + 1
    ora SPL_TOTAL_SIZE + 1
    beq @invalidDimensions

    lda SPL_TOTAL_SIZE
    ldx SPL_TOTAL_SIZE + 1
    jsr pushax
    lda #<SPL_ALLOC_BANK
    ldx #>SPL_ALLOC_BANK
    TRAMPOLINE #BANKED_ALLOC_BANK, _b10BankedAlloc
    sta SPL_ALLOC_POINTER
    stx SPL_ALLOC_POINTER + 1

    TRAMPOLINE #SPLIT_BUFFER_BANK, bCWriteSplit

    ; Publish only after the table and all streams have been written.
    lda SPL_ALLOC_POINTER
    ldx SPL_ALLOC_POINTER + 1
    SET_STRUCT_16_STORED_OFFSET_VALUE_IN_REG _offsetOfSplitCelPointers, SPL_CEL_POINTER
    lda SPL_ALLOC_BANK
    SET_STRUCT_8_STORED_OFFSET_VALUE_IN_REG _offsetOfSplitCelBank, SPL_CEL_POINTER
    lda SPL_SEGMENTS
    SET_STRUCT_8_STORED_OFFSET_VALUE_IN_REG _offsetOfSplitSegments, SPL_CEL_POINTER

@invalidDimensions:
    lda splitSavedIrqState
    jsr _endPictureUpdate
    rts

.segment "BANKRAM0C"
; Keep the exported scratch symbol and reservation for existing consumers.
; Only the first 32 bytes hold sizes now; encoded pixels are never staged here.
_bCSplitBuffer: .res SPLIT_BUFFER_SIZE
splitSizes = _bCSplitBuffer
bCSplitBufferSegments: .res POINTER_TO_SPLIT_DATA_SIZE

bCCountSplit:
    ldx #POINTER_TO_SPLIT_DATA_SIZE - 1
@clearSizes:
    stz splitSizes,x
    dex
    bpl @clearSizes
    stz SPL_WRITE_PASS
    jsr _bCSplitCel
    lda SPL_INVALID
    bne @invalid

    lda SPL_POINTER_BYTES
    sta SPL_TOTAL_SIZE
    stz SPL_TOTAL_SIZE + 1
    ldy #0
@sumSizes:
    clc
    lda SPL_TOTAL_SIZE
    adc splitSizes,y
    sta SPL_TOTAL_SIZE
    iny
    lda SPL_TOTAL_SIZE + 1
    adc splitSizes,y
    sta SPL_TOTAL_SIZE + 1
    iny
    cpy SPL_POINTER_BYTES
    bne @sumSizes
    lda SPL_TOTAL_SIZE
    ldx SPL_TOTAL_SIZE + 1
    rts
@invalid:
    lda #0
    tax
    rts

bCWriteSplit:
    lda SPL_ALLOC_POINTER
    sta SPL_OUTPUT_POINTER
    clc
    adc SPL_POINTER_BYTES
    sta SPL_NEXT_POINTER
    lda SPL_ALLOC_POINTER + 1
    sta SPL_OUTPUT_POINTER + 1
    adc #0
    sta SPL_NEXT_POINTER + 1

    ldy #0
@writePointers:
    lda SPL_NEXT_POINTER
    sta bCSplitBufferSegments,y
    jsr splitWriteByte
    iny
    lda SPL_NEXT_POINTER + 1
    sta bCSplitBufferSegments,y
    jsr splitWriteByte
    dey

    clc
    lda SPL_NEXT_POINTER
    adc splitSizes,y
    sta SPL_NEXT_POINTER
    iny
    lda SPL_NEXT_POINTER + 1
    adc splitSizes,y
    sta SPL_NEXT_POINTER + 1
    iny
    cpy SPL_POINTER_BYTES
    bne @writePointers

    lda #1
    sta SPL_WRITE_PASS
    jmp _bCSplitCel

; Replay the original rows. A run may straddle a horizontal piece boundary;
; every piece in the current row band gets exactly one row terminator. An
; omitted transparent tail therefore needs no explicit padding runs.
_bCSplitCel:
    lda SPL_SOURCE_POINTER
    sta SPL_READ_POINTER
    lda SPL_SOURCE_POINTER + 1
    sta SPL_READ_POINTER + 1
    stz SPL_ROW
    stz SPL_ROW_BASE
    stz SPL_COLUMN
    stz SPL_X
    stz SPL_INVALID

@nextRun:
    jsr splitReadByte
    cmp #0
    beq @endRow
    tax
    and #$F0
    sta SPL_RUN_COLOUR
    txa
    and #$0F
    sta SPL_RUN_LEFT
    beq @nextRun

@splitRun:
    lda #32
    sec
    sbc SPL_X
    cmp SPL_RUN_LEFT
    bcc @haveChunk
    lda SPL_RUN_LEFT
@haveChunk:
    sta SPL_CHUNK
    ora SPL_RUN_COLOUR
    jsr bCEmitSplitByte
    lda SPL_INVALID
    bne @finished

    lda SPL_RUN_LEFT
    sec
    sbc SPL_CHUNK
    sta SPL_RUN_LEFT
    lda SPL_X
    clc
    adc SPL_CHUNK
    cmp #32
    bcc @withinPiece
    lda #0
    inc SPL_COLUMN
@withinPiece:
    sta SPL_X
    lda SPL_RUN_LEFT
    bne @splitRun
    bra @nextRun

@endRow:
    stz SPL_COLUMN
@terminatePieces:
    lda #0
    jsr bCEmitSplitByte
    inc SPL_COLUMN
    lda SPL_COLUMN
    cmp SPL_COLUMNS
    bcc @terminatePieces

    inc SPL_ROW
    lda SPL_ROW
    cmp SPL_HEIGHT
    beq @finished
    and #63
    bne @sameRowBand
    lda SPL_ROW_BASE
    clc
    adc SPL_COLUMNS
    sta SPL_ROW_BASE
@sameRowBand:
    stz SPL_COLUMN
    stz SPL_X
    jmp @nextRun
@finished:
    rts

; A is an encoded run or zero terminator. Count or append to the current
; row-major piece. Bounds checks precede all size/pointer table accesses.
bCEmitSplitByte:
    sta SPL_OUTPUT_VALUE
    lda SPL_COLUMN
    cmp SPL_COLUMNS
    bcs @invalid
    clc
    adc SPL_ROW_BASE
    cmp SPL_SEGMENTS
    bcs @invalid
    asl
    tay
    lda SPL_WRITE_PASS
    bne @write
    lda splitSizes,y
    inc
    sta splitSizes,y
    bne @done
    lda splitSizes + 1,y
    inc
    sta splitSizes + 1,y
@done:
    rts
@write:
    lda bCSplitBufferSegments,y
    sta SPL_OUTPUT_POINTER
    lda bCSplitBufferSegments + 1,y
    sta SPL_OUTPUT_POINTER + 1
    lda SPL_OUTPUT_VALUE
    jsr splitWriteByte
    lda SPL_OUTPUT_POINTER
    sta bCSplitBufferSegments,y
    lda SPL_OUTPUT_POINTER + 1
    sta bCSplitBufferSegments + 1,y
    rts
@invalid:
    lda #1
    sta SPL_INVALID
    rts

.segment "CODE"
; Bank changes must execute outside the bank window. These helpers preserve
; X/Y and return to preprocessing bank C. The graphics guard allows the real
; sound/timer IRQ to interrupt either banked data access safely.
splitReadByte:
    lda SPL_SOURCE_BANK
    sta RAM_BANK
    lda (SPL_READ_POINTER)
    pha
    inc SPL_READ_POINTER
    bne @readAdvanced
    inc SPL_READ_POINTER + 1
@readAdvanced:
    lda #SPLIT_BUFFER_BANK
    sta RAM_BANK
    pla
    rts

splitWriteByte:
    pha
    lda SPL_ALLOC_BANK
    sta RAM_BANK
    pla
    sta (SPL_OUTPUT_POINTER)
    inc SPL_OUTPUT_POINTER
    bne @writeAdvanced
    inc SPL_OUTPUT_POINTER + 1
@writeAdvanced:
    lda #SPLIT_BUFFER_BANK
    sta RAM_BANK
    rts
.endif

.setcpu "65C02"

.import wordsReadByte, wordsReadBuffer, wordsReadOffset, wordsPreviousLength, readCount
.import _wordsDecoded, _wordsRecordSynonym, _wordsRecordOrder
.export readWordRecord

MAX_RECORD_LENGTH = 79
READ_ERROR = $fe
INVALID_RECORD = $ff

; The boot scan keeps bank $0B mapped through every refill.
.segment "BANKRAM0B"

; Only cross the call boundary when the current 255-byte chunk is empty.
.macro nextWordByte onEnd
    cpx readCount
    bne :+
    jsr wordsReadByte
    bcs onEnd
:
    lda wordsReadBuffer,x
    inx
.endmacro

; X is the input cursor on entry and return. A is length, EOF (0) or error.
; A retained prefix is already in place. Compare the overwritten suffix
; with the old word until the first difference.
.proc readWordRecord
    nextWordByte inputEnd
    cmp wordsPreviousLength
    bcc prefixValid
    beq prefixValid
    bra invalid
inputEnd:
    cmp #0
    beq :+
    lda #READ_ERROR
:
    rts
prefixValid:
    tay
    stz _wordsRecordOrder
suffix:
    nextWordByte suffixEnd
    cpy #MAX_RECORD_LENGTH
    bcs invalid
    eor #$7f
    and #$7f
    beq invalid
    cmp _wordsDecoded,y
    beq same
    sta _wordsDecoded,y         ; STA preserves the comparison carry.
    bcc smaller
different:
    iny
    bit wordsReadBuffer-1,x
    bpl decode
    bra terminate
smaller:
    dec _wordsRecordOrder       ; $ff: sorts before the previous word.
    bra different
suffixEnd:
    cmp #0
    bne inputEnd
    cpy #0                      ; Sierra's lone zero prefix at EOF.
    beq inputEnd
invalid:
    lda #INVALID_RECORD
    rts
    ; Once order is known, only decode and check bounds.
decode:
    nextWordByte suffixEnd
    cpy #MAX_RECORD_LENGTH
    bcs invalid
    eor #$7f                    ; retain the suffix terminator in bit 7
    bmi last
    beq invalid
    sta _wordsDecoded,y
    iny
    bra decode
last:
    and #$7f
    beq invalid
    sta _wordsDecoded,y
    iny
    bra terminate
same:
    iny                         ; the previous word already has this byte
    bit wordsReadBuffer-1,x
    bpl suffix
    cpy wordsPreviousLength
    bcs terminate
    dec _wordsRecordOrder
terminate:
    lda #0
    sta _wordsDecoded,y
    cpy #1
    bne synonym
    sta _wordsDecoded+2         ; Zero padding for the three-byte search key.
    bra synonym
readError:
    lda #READ_ERROR
    rts
synonym:
    nextWordByte readError
    sta _wordsRecordSynonym+1
    nextWordByte readError
    sta _wordsRecordSynonym
    sty wordsPreviousLength
    tya
    rts
.endproc

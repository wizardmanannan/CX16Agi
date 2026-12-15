.setcpu "65C02"
.include "goldenRamWorkArea.s"

.include "cbm_kernal.inc"
.import readBankSpan
.export wordsReadByte, wordsReadBuffer, wordsReadOffset, readCount, _b12ResetWordReader
.export _wordsDecoded, _wordsRecordSynonym, _wordsRecordOrder, wordsPreviousLength

SEQUENTIAL_LFN = 2
BUFFER_SIZE = 255
DECODED_SIZE = 80

; Startup owns this work area until publication. The IRQ does not use it.
wordsReadBuffer     = GOLDEN_RAM_WORK_AREA
_wordsDecoded       = wordsReadBuffer + BUFFER_SIZE
_wordsRecordSynonym = _wordsDecoded + DECODED_SIZE
_wordsRecordOrder   = _wordsRecordSynonym + 2
wordsPreviousLength = _wordsRecordOrder + 1
wordsReadOffset     = wordsPreviousLength + 1
readCount           = wordsReadOffset + 1
.export _wordText, _wordKeys, _wordAddresses, _wordSynonyms
.importzp ptr1, ptr2, ptr3, ptr4, tmp1
; Copy the four pointers as one span. The bank numbers stay fixed.
.export _wordTextBank, _wordKeysBank, _wordAddressesBank, _wordSynonymsBank
_wordText      = readCount + 1
_wordKeys      = _wordText + 2
_wordAddresses = _wordKeys + 2
_wordSynonyms  = _wordAddresses + 2
_wordTextBank = _wordSynonyms + 2
_wordKeysBank = _wordTextBank + 1
_wordAddressesBank = _wordKeysBank + 1
_wordSynonymsBank = _wordAddressesBank + 1
.export _wordSlotsLeft, _wordBytesLeft, _wordHighSynonym, _b12ScanWords
.import readWordRecord
_wordSlotsLeft   = _wordSynonymsBank + 1
_wordBytesLeft   = _wordSlotsLeft + 2
_wordHighSynonym = _wordBytesLeft + 2
.assert _wordHighSynonym+1 <= GOLDEN_RAM_WORK_AREA_END, error, "WORDS.TOK scratch exceeds work area"

.segment "BANKRAM0B"

; The big-endian offset includes its own two bytes. Keep the first records
; in the refill buffer, even when the header spans several short reads.
.proc readHeader
    jsr _b12ResetWordReader
    jsr wordsReadByte
    bcs readError
    ldy wordsReadBuffer
    inx
    cpx readCount
    bne offset
    jsr wordsReadByte           ; Y survives a refill.
    bcs readError
offset:
    lda wordsReadBuffer,x
    cpy #0
    bne valid
    cmp #2
    bcc invalid
valid:
    cpx #1                      ; X=0 if the high byte came from a prior refill.
    sbc #0                      ; Subtract that one byte from the file offset.
    bcs skip
    dey
skip:
    cpy #0
    bne subtract
    cmp readCount
    bcc ready
    beq ready
subtract:
    sec
    sbc readCount
    bcs :+
    dey
:
    pha
    jsr wordsReadByte
    tax
    pla
    bcc skip
    cpx #0
    beq invalid                 ; EOF before the advertised record offset.
readError:
    lda #$fe
    rts
invalid:
    lda #$ff
    rts
ready:
    tax                         ; first record cursor, possibly at refill
    lda #0
    rts
.endproc

; Before sprite initialization, use $10000..$136af as a sequential queue.
; The loading IRQ uses port 0. Preserve port 1 and CTRL on every exit.
; Each record costs its text size (length replaces NUL) plus four bytes.
DATA1 = $9f24
; Deduct the NUL-inclusive length before writing. Leave it in Y and
; carry set for the three-byte key advance during publication.
.macro chargeText onOverflow
    .local charged
    tay
    eor #$ff
    sec
    adc _wordBytesLeft
    sta _wordBytesLeft
    bcs charged
    lda _wordBytesLeft+1
    beq onOverflow
    dec _wordBytesLeft+1
    sec
charged:
.endmacro

.proc _b12ScanWords
    tax
    lda $9f25
    pha
    lda #1
    sta $9f25
    ldy #0
savePort:
    lda $9f20,y
    pha
    iny
    cpy #3
    bne savePort
    stz $9f20
    stz $9f21
    lda #$11
    sta $9f22
    stz $9f25
    jsr scan
    tax
    lda #1
    sta $9f25
    ldy #2
restorePort:
    pla
    sta $9f20,y
    dey
    bpl restorePort
    pla
    sta $9f25
    txa
    ldx #0
    rts
scan:
    txa
    beq measure
    ; Only publication needs the four cursors. No more I/O until return.
    .assert ptr2 = ptr1+2 .and ptr3 = ptr1+4 .and ptr4 = ptr1+6, lderror, "cc65 pointer layout"
    ldx #7
cursor:
    lda _wordText,x
    sta ptr1,x
    dex
    bpl cursor
    jmp publish
badLength:
    cmp #$fe
    beq eof
invalid:
    lda #$ff
eof:
    rts
measure:
    ; No keyboard or other file I/O until the scan returns. Release the
    ; channel on every exit, including malformed records and CHKIN failure.
    ldx #SEQUENTIAL_LFN
    jsr CHKIN
    lda #$fe
    bcs release
    jsr measureWords
release:
    pha
    jsr CLRCHN
    pla
    rts
measureWords:
    jsr readHeader
    bne eof
    stz _wordHighSynonym
    stz _wordHighSynonym+1
next:
    jsr readWordRecord
    beq eof                     ; decoder returns Z set only at EOF
    cmp #41
    bcs badLength
    bit _wordsRecordOrder
    bmi invalid
    inc a                       ; include the terminating NUL
    chargeText invalid
    lda _wordSlotsLeft
    bne :+
    lda _wordSlotsLeft+1
    beq invalid
    dec _wordSlotsLeft+1
:
    dec _wordSlotsLeft
    ; Store in the order the resident scatter loop consumes the bytes.
    sty DATA1
    dey
    dey
letters:
    lda _wordsDecoded,y
    sta DATA1
    dey
    bpl letters
    lda _wordsDecoded+1
    sta DATA1
    lda _wordsDecoded+2
    sta DATA1
    lda _wordsRecordSynonym+1
    sta DATA1
    ldy _wordsRecordSynonym
    sty DATA1
    cmp _wordHighSynonym+1
    bcc next
    bne candidate
    cpy _wordHighSynonym
    bcc next
    beq next
candidate:
    cmp #>9999                  ; AGI rest-of-line wildcard
    bne save
    cpy #<9999
    beq next
save:
    sta _wordHighSynonym+1
    sty _wordHighSynonym
    bra next
.endproc

.segment "CODE"

; Stay resident until all records are published. No I/O or C calls
; can reuse the four cursors or table offset during this pass.
.proc publish
    tableOffset = tmp1
    .macro selectOutput bank
        lda bank
        sta $00
    .endmacro
    .macro advanceOutput dest
        adc dest
        sta dest
        bcc :+
        inc dest+1
:
    .endmacro
    lda $00
    pha
    stz tableOffset
    ; Publish the partial group first, then groups of 256 words.
    inc _wordSlotsLeft
nextWord:
    dec _wordSlotsLeft
    bne copy
    lda _wordSlotsLeft+1
    beq finish
    dec _wordSlotsLeft+1
    bra copy
invalid:
    lda #$ff
finish:
    plx
    stx $00
    rts
copy:
    lda DATA1
    cmp #2
    bcc invalid
    cmp #42
    bcs invalid
    tax
    chargeText invalid
    selectOutput _wordTextBank
    dey
    lda #0
    sta (ptr1),y
    dey                         ; Every validated word has at least one letter.
text:
    lda DATA1
    sta (ptr1),y
    dey
    bpl text
    ; Reuse the first letter in A for the search key.
    ldy _wordKeysBank
    sty $00
    sta (ptr2)
    ldy #1
    lda DATA1
    sta (ptr2),y
    iny
    lda DATA1
    sta (ptr2),y
    tya                         ; Y=2 plus carry from chargeText advances 3.
    advanceOutput ptr2
    selectOutput _wordAddressesBank
    ldy tableOffset
    lda ptr1
    sta (ptr3),y
    iny
    lda ptr1+1
    sta (ptr3),y
    selectOutput _wordSynonymsBank
    lda DATA1
    sta (ptr4),y
    dey
    lda DATA1
    sta (ptr4),y
    ; Both tables have two-byte entries, even when their bases differ.
    iny
    iny
    sty tableOffset
    bne :+
    inc ptr3+1
    inc ptr4+1
:
    txa
    clc
    advanceOutput ptr1
    jmp nextWord
.endproc

; The disk scanner owns bank $0B until publication. Standalone record
; readers using cbm_read can enter with a different bank selected.
.segment "BANKRAM0B"
.proc _b12ResetWordReader
    stz wordsReadOffset
    stz readCount
    stz wordsPreviousLength
    stz _wordsDecoded
    rts
.endproc

; Refill only. Return X=0 and carry clear, or carry set with A=0 for
; EOF and A=$FF for a read error. Preserve the suffix index in Y.
.proc wordsReadByte
    phy
    ; The scan has no live publication cursors. The shared reader advances
    ; ptr2 by at most 255 bytes, so the low-byte difference is exact.
    lda #BUFFER_SIZE
    sta ptr1
    stz ptr1+1
    lda #<wordsReadBuffer
    sta ptr2
    lda #>wordsReadBuffer
    sta ptr2+1
    ldx $00
    ldy #0
    jsr readBankSpan
    ply
    cmp #0
    beq received
    cmp #$40
    bne readError
received:
    ldx #0
    lda ptr2
    sec
    sbc #<wordsReadBuffer
    sta readCount
    cmp #0
    beq end
    clc
    rts
readError:
    lda #$ff
end:
    sec
    rts
.endproc

.segment "BANKRAM12"
.import _numWords
.import _wordsTextStart
.import _wordPointers, _wordsPointersBank, _wordsDataBank
.import _synonymsList, _synonymsListBank

USER_WORD_ADDR = ZP_TMP_2
TOP = ZP_TMP_3
BOTTOM = ZP_TMP_4
MID = ZP_TMP_5
TMP = ZP_TMP_6
WORDS_TEXT_START = ZP_TMP_7

; Search [bottom, top). TMP holds twice the word index for both tables.
.export _b12FindSynonymNum
_b12FindSynonymNum:
    jsr copyParserToken
    bcs @notFound
    lda #<GOLDEN_RAM_WORK_AREA
    ldx #>GOLDEN_RAM_WORK_AREA
    bra _b12FindSynonymNumSearch
@notFound:
    lda #$ff
    tax
    rts

_b12FindSynonymNumSearch:
    sta USER_WORD_ADDR
    stx USER_WORD_ADDR+1
    lda _numWords
    sta TOP
    lda _numWords+1
    sta TOP+1
    stz BOTTOM
    stz BOTTOM+1
@search:
    lda BOTTOM
    cmp TOP
    bne @mid
    lda BOTTOM+1
    cmp TOP+1
    bne @mid
    lda #$ff
    tax
    rts
@mid:
    clc
    lda BOTTOM
    adc TOP
    sta MID
    lda BOTTOM+1
    adc TOP+1
    lsr
    sta MID+1
    ror MID

    lda MID
    asl
    sta TMP
    lda MID+1
    rol
    sta TMP+1
    ; At most 1500 entries, so doubling the index cleared carry.
    lda TMP
    adc MID
    sta WORDS_TEXT_START
    lda TMP+1
    adc MID+1
    tax
    clc
    lda WORDS_TEXT_START
    adc #<_wordsTextStart
    sta WORDS_TEXT_START
    txa
    adc #>_wordsTextStart
    sta WORDS_TEXT_START+1

    ldy #0
@prefix:
    lda (USER_WORD_ADDR),y
    cmp (WORDS_TEXT_START),y
    bne @different
    tax
    beq @match
    iny
    cpy #3
    bne @prefix
    jsr compareWordSuffix
    beq @match
@different:
    bcs @greater
    lda MID
    sta TOP
    lda MID+1
    sta TOP+1
    bra @search
@greater:
    lda MID
    adc #0
    sta BOTTOM
    lda MID+1
    adc #0
    sta BOTTOM+1
    bra @search
@match:
    lda _synonymsList
    ldx _synonymsList+1
    ldy _synonymsListBank
    jmp readWordEntry

.segment "CODE"
; Copy only the live bytes of the parser's 41-byte token.
copyParserToken:
    pha
    jsr popax
    sta USER_WORD_ADDR
    stx USER_WORD_ADDR+1
    pla
    sta RAM_BANK
    ldy #0
    clc
@copy:
    lda (USER_WORD_ADDR),y
    sta GOLDEN_RAM_WORK_AREA,y
    beq @done
    iny
    cpy #41
    bcc @copy
@done:
    lda #$12
    sta RAM_BANK
    rts

; Only equal prefixes need banked text. No candidate copy or synonym
; read on a mismatch. Restore the caller's bank without changing C/Z.
compareWordSuffix:
    lda _wordPointers
    ldx _wordPointers+1
    ldy _wordsPointersBank
    jsr readWordEntry
    sta WORDS_TEXT_START
    stx WORDS_TEXT_START+1
    lda _wordsDataBank
    sta RAM_BANK
    ldx #$12
    ldy #3
@next:
    lda (USER_WORD_ADDR),y
    cmp (WORDS_TEXT_START),y
    bne @done
    cmp #0
    beq @done
    iny
    bra @next
@done:
    stx RAM_BANK
    rts

readWordEntry:
    clc
    adc TMP
    sta WORDS_TEXT_START
    txa
    adc TMP+1
    sta WORDS_TEXT_START+1
    sty RAM_BANK
    ldy #1
    lda (WORDS_TEXT_START),y
    tax
    lda (WORDS_TEXT_START)
    ldy #$12
    sty RAM_BANK
    rts
.segment "BANKRAM12"

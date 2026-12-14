.segment "BANKRAM03"

headerPrefix:
    .byte $4d,$45,$4b,$53          ; MEKS
    .word 5, 24                   ; format version and header length

; A/X points to the resident header with count, size, and payload CRC filled.
.proc _b6FinishSaveHeader
    phx
    pha
    jsr _b6SaveGameDirectoryChecksum
    tay
    pla
    sta ptr1
    pla
    sta ptr1+1
    tya
    ldy #14
    sta (ptr1),y
    iny
    txa
    sta (ptr1),y
    ldy #13
gameId:
    lda _gameId-8,y
    sta (ptr1),y
    dey
    cpy #7
    bne gameId
prefix:
    lda headerPrefix,y
    sta (ptr1),y
    dey
    bpl prefix
    jsr headerCrc
    lda tmp1
    sta (ptr1),y
    iny
    lda tmp2
    sta (ptr1),y
    rts
.endproc

; Check all six game-ID bytes (including padding), format, and CRC before
; the restore path starts its directory scan or reads a payload.
.proc _b6MatchSaveHeader
    sta ptr1
    stx ptr1+1
    ldy #13
gameId:
    lda (ptr1),y
    cmp _gameId-8,y
    bne invalid
    dey
    cpy #7
    bne gameId
prefix:
    lda (ptr1),y
    cmp headerPrefix,y
    bne invalid
    dey
    bpl prefix
    jsr headerCrc
    lda tmp1
    cmp (ptr1),y
    bne invalid
    iny
    lda tmp2
    cmp (ptr1),y
    bne invalid
    lda #1
    rts
invalid:
    jmp return0
.endproc

; Both prefix loops finish with Y = $ff. Return Y at the first CRC byte.
.proc headerCrc
    sty tmp1
    sty tmp2
    iny
    ldx #22
    jmp crcSpan
.endproc

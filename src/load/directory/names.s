.import _version3GameName, return0
.export _b6ClassifyDirectoryName

; A/X is cc65 readdir's name (up to 16 bytes plus NUL).
; Normalize into _version3GameName. Return ignored=0, valid=1, too long=2.
.proc _b6ClassifyDirectoryName
    sta ptr1
    stx ptr1+1
    ldy #$FF
scan:
    iny
    lda (ptr1),y
    bne scan
    cpy #4
    bcc ignored

    ; The listing can contain PETSCII or HostFS ASCII.
    dey
    lda (ptr1),y
    jsr normalizeDirectoryLetter
    cmp #$52
    bne ignored
    dey
    lda (ptr1),y
    jsr normalizeDirectoryLetter
    cmp #$49
    bne ignored
    dey
    lda (ptr1),y
    jsr normalizeDirectoryLetter
    cmp #$44
    bne ignored
    cpy #9
    bcs tooLong

    lda #0
    sta _version3GameName,y
    tya
    tax
    dey
copyPrefix:
    lda (ptr1),y
    jsr normalizeDirectoryLetter
    sta _version3GameName,y
    dey
    bpl copyPrefix

    cpx #3
    bcc valid
    cpx #5
    bcs valid
    ldx #0
checkLegacy:
    ldy #0
compare:
    lda legacyPrefixes,x
    cmp _version3GameName,y
    bne nextLegacy
    cmp #0
    beq ignored
    inx
    iny
    bra compare
nextLegacy:
    inx
    lda legacyPrefixes-1,x
    bne nextLegacy
    cpx #legacyPrefixesEnd-legacyPrefixes
    bcc checkLegacy
valid:
    lda #1
    bra done
tooLong:
    lda #2
done:
    ldx #0
    rts
ignored:
    jmp return0
.endproc

; Use the PETSCII lowercase encoding ($41..$5A) for volume opens.
.proc normalizeDirectoryLetter
    cmp #$61
    bcc done
    cmp #$7B
    bcc asciiLower
    cmp #$C1
    bcc done
    cmp #$DB
    bcs done
    and #$7F
    rts
asciiLower:
    and #$DF
done:
    rts
.endproc

.pushseg
.segment "RODATA"
legacyPrefixes:
    .byte $4C, $4F, $47, 0           ; LOG
    .byte $50, $49, $43, 0           ; PIC
    .byte $56, $49, $45, $57, 0      ; VIEW
    .byte $53, $4E, $44, 0           ; SND
legacyPrefixesEnd:
.popseg

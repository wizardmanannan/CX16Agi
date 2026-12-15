.segment "BANKRAM12"

.import readSaveBankSpan, fdtab

; The inspector has just read the header on this unbuffered cc65 input
; stream. Reflect EOF in the CBM descriptor for the final fgetc, and
; propagate media failures to ferror so rollback files are preserved.
; Y = snapshot span. The caller keeps its index on the hardware stack.
.proc readPayloadSpan
    lda address_low,y
    sta ptr2
    lda address_high,y
    sta ptr2+1
    ldx banks,y
    lda (c_sp)
    sta ptr1
    ldy #1
    lda (c_sp),y
    sta ptr1+1
    ; Y = 1 leaves the last byte to ACPTR for R49 EOF.
    jsr readSaveBankSpan
    cmp #0
    beq complete
    cmp #$40
    bne error
    lda (ptr4)
    tax
    lda fdtab,x
    ora #$80                    ; filedes.inc LFN_EOF
    sta fdtab,x
    lda ptr1
    ora ptr1+1
    bne short
complete:
    sec
    rts
error:
    ldy #_FILE::f_flags
    lda (ptr4),y
    ora #_FERROR
    sta (ptr4),y
short:
    jsr CLRCHN
    clc
    rts
.endproc

; Fastcall A/X = FILE*. The caller is in bank 12.
.proc _b6ReadSavePayload
    count = 0
    digest = 2
    file = 4
    expected = 6
    remaining = 8

    php
    stz _b6CrcVerifiedStream
    stz _b6CrcVerifiedStream+1
    jsr pushax
    jsr decsp4
    lda #$ff
    ldy #digest
    sta (c_sp),y
    iny
    sta (c_sp),y

    ldy #remaining
    lda (c_sp),y
    cmp #<(SNAPSHOT_CAPACITY+1)
    iny
    lda (c_sp),y
    sbc #>(SNAPSHOT_CAPACITY+1)
    bcs failed
    lda (c_sp),y
    dey
    ora (c_sp),y
    beq verify
    ; No other I/O occurs during the in-memory CRC. Keep the input
    ; channel selected until the last span or the first failure.
    ldy #file+1
    jsr ldaxysp
    sta ptr4
    stx ptr4+1
    lda (ptr4)
    tax
    lda fdtab,x
    bmi failed
    txa
    clc
    adc #3                      ; filedes.inc LFN_OFFS
    tax
    jsr CHKIN
    bcc :+
    jsr readPayloadSpan::error
    bra failed
:
    ldx #0
    bra spanReady

verify:
    ldy #digest
    lda (c_sp),y
    ldy #expected
    cmp (c_sp),y
    bne failed
    ldy #digest+1
    lda (c_sp),y
    ldy #expected+1
    cmp (c_sp),y
    bne failed
    lda #1
    bra finish
failed:
    lda #0
finish:
    plp
    ldx #0
    ldy #remaining+2
    jmp addysp

spanReady:
    ldy #remaining
    lda (c_sp),y
    cmp size_low,x
    iny
    lda (c_sp),y
    sbc size_high,x
    bcc lastSpan
    lda size_low,x
    ldy size_high,x
    bra haveCount
lastSpan:
    lda (c_sp),y
    pha
    ldy #remaining
    lda (c_sp),y
    ply
haveCount:
    phy
    sta (c_sp)
    ldy #1
    pla
    sta (c_sp),y

    phx
    txa
    tay
    jsr readPayloadSpan
    ply
    bcc failed
    phy
    jsr readSpan
    plx

    ldy #remaining
    lda (c_sp),y
    sbc (c_sp)
    sta (c_sp),y
    ldy #count+1
    lda (c_sp),y
    eor #$ff
    ldy #remaining+1
    adc (c_sp),y
    sta (c_sp),y
    dey
    ora (c_sp),y
    beq close
    inx
    lda (ptr4)
    tay
    lda fdtab,y
    bpl spanReady               ; EOI on a non-final boundary is short.
    jsr CLRCHN
    bra failed
close:
    jsr CLRCHN
    jmp verify

.segment "CODE"

; Read and digest only an exact span while its snapshot bank is mapped.
readSpan:
    lda banks,y
    sta RAM_BANK
    lda address_low,y
    sta ptr1
    lda address_high,y
    sta ptr1+1
    ldy #digest+1
    jsr ldaxysp
    sta tmp1
    stx tmp2
    ldy #count+1
    lda (c_sp),y
    ldy #0
    tax
    beq tail
    jsr crcPages
tail:
    lda (c_sp)
    beq hashed
    tax
    jsr crcSpan
hashed:
    ldy #digest
    lda tmp1
    sta (c_sp),y
    iny
    lda tmp2
    sta (c_sp),y
    lda #$12
    sta RAM_BANK
    sec
    rts
.endproc

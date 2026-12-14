.segment "BANKRAM12"

; Fastcall A/X = FILE*. The caller is in bank 12.
.proc _b6ReadSavePayload
    count = 0
    digest = 2
    file = 4
    expected = 6
    remaining = 8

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
    ldx #0

nextSpan:
    ldy #remaining
    lda (c_sp),y
    iny
    ora (c_sp),y
    bne spanReady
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
    ldx #0
    ldy #remaining+2
    jmp addysp

spanReady:
    dey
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
    tay
    pha
    ldy #remaining
    lda (c_sp),y
    ply
haveCount:
    phy
    ldy #count
    sta (c_sp),y
    iny
    pla
    sta (c_sp),y

    phx
    txa
    tay
    ldx address_high,y
    lda address_low,y
    jsr pushax
    lda #1
    jsr pusha0
    ldy #count+7
    jsr pushwysp
    ldy #file+7
    jsr ldaxysp
    ply
    phy
    jsr readSpan
    plx
    bcc failed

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
    inx
    jmp nextSpan

.segment "CODE"

; Read and digest only an exact span while its snapshot bank is mapped.
readSpan:
    php
    phy
    pha
    lda banks,y
    sta RAM_BANK
    pla
    jsr _fread
    cmp (c_sp)
    bne shortRead
    ldy #count+1
    txa
    cmp (c_sp),y
    bne shortRead
    ply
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
    ldy #$12
    sty RAM_BANK
    plp
    sec
    rts
shortRead:
    ply
    ldy #$12
    sty RAM_BANK
    plp
    clc
    rts
.endproc

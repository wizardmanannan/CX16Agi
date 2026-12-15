.setcpu "65C02"

.import _b6ResourceLoadStatus, _version3, _version3GameName, incsp1
.importzp c_sp, ptr1
.export _b6CheckVolumeLocation, _b6BuildVolumeName

.segment "CODE"

; A/X points to a nonnull AGIFilePosType. The caller assigns default failures.
.proc _b6CheckVolumeLocation
    sta ptr1
    stx ptr1+1
    ldx #0
    ldy #4
    lda (ptr1),y
    bne invalid
    dey
    lda (ptr1),y
    cmp #$0F
    bcc volume
    bne invalid
    ; Within $0Fxxxx, only two $FF bytes mark an empty entry.
    dey
    lda (ptr1),y
    dey
    and (ptr1),y
    ina
    bne volume
    lda #4
    sta _b6ResourceLoadStatus
invalid:
    txa
    rts
volume:
    lda (ptr1)
    cmp #16
    bcs invalid
    lda #1
    rts
.endproc

; A/X names a 15-byte destination. The stacked volume is already in 0..15.
.proc _b6BuildVolumeName
    sta ptr1
    stx ptr1+1
    ldy #0
    lda _version3
    beq suffix
prefix:
    lda _version3GameName,y
    beq suffix
    cpy #8
    beq tooLong
    sta (ptr1),y
    iny
    bra prefix
suffix:
    ldx #0
copySuffix:
    lda volumeSuffix,x
    sta (ptr1),y
    iny
    inx
    cpx #4
    bne copySuffix
    lda (c_sp)
    cmp #10
    bcc digit
    lda #$31
    sta (ptr1),y
    iny
    lda (c_sp)
    sbc #10
digit:
    clc
    adc #$30
    sta (ptr1),y
    iny
    lda #0
    sta (ptr1),y
    ina
done:
    ldx #0
    jmp incsp1
tooLong:
    lda #0
    bra done
.endproc

volumeSuffix: .byte "vol."

.import _B6_OPEN_FLAGS, popptr1
.importzp ptr2
.export _b6BuildSeekOpenName

.segment "CODE"

; A/X names the 25-byte destination and the source pointer is stacked.
.proc _b6BuildSeekOpenName
    sta ptr2
    stx ptr2+1
    jsr popptr1                 ; Source in ptr1, Y = 0.
copyName:
    lda (ptr1),y
    beq suffix
    cpy #20
    beq tooLong
    sta (ptr2),y
    iny
    bra copyName
suffix:
    ldx #0
copySuffix:
    lda _B6_OPEN_FLAGS,x
    sta (ptr2),y
    beq accepted
    iny
    inx
    bra copySuffix
accepted:
    tax                         ; The copied terminator is zero.
    ina
    rts
tooLong:
    lda #0
    tax
    rts
.endproc

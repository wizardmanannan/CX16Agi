.setcpu "65C02"
.include "x16.s"
.importzp c_sp
.import incsp6
.export _b9ValidateViewRle

; Both callers validate offsets against the VIEW size. The descriptor is
; visible in the caller's bank. Read all its fields before mapping the data.
.import popptr1
.importzp ptr1, ptr2
.export _b9ViewResourceByte, _b9ViewResourceWord
.segment "CODE"
_b9ViewResourceWord:
    jsr mapViewField
    ldy #1
    lda (ptr2),y
    tay                         ; High byte of the little-endian word.
    bra readViewLow
_b9ViewResourceByte:
    jsr mapViewField
    ldy #0
readViewLow:
    lda (ptr2)
    stx RAM_BANK
    phy
    plx
    rts

.proc mapViewField
    pha                         ; Offset in A/X, AGIFile pointer on c_sp.
    jsr popptr1                 ; Preserves X.
    pla
    ldy #4                      ; AGIFile.code, then codeBank.
    clc
    adc (ptr1),y
    sta ptr2
    iny
    txa
    adc (ptr1),y
    sta ptr2+1
    iny
    lda (ptr1),y
    ldx RAM_BANK
    sta RAM_BANK
    rts
.endproc

; A/X = checked offset. Stack = descriptor, bounded remaining length.
; Keep the caller bank in X and map the description once, including its NUL.
.export _b9ViewHasTerminator
.proc _b9ViewHasTerminator
    jsr mapViewField
    jsr popptr1                 ; Length in ptr1, Y = 0, X preserved.
    lda ptr1+1
    beq tail
page:
    lda (ptr2),y
    beq found
    iny
    bne page
    inc ptr2+1
    dec ptr1+1
    bne page
    lda #0
tail:
    cpy ptr1
    beq done                    ; A stays zero until a match.
    cmp (ptr2),y
    beq found
    iny
    bra tail
found:
    ina
done:
    stx RAM_BANK
    rts
.endproc

; Fastcall bank in A. Stack: height, width, end address, start address.
; Only the foreground loader uses this routine. Its patched operands live in
; resident RAM, so an IRQ can borrow both the resource bank and scratch ZP.
.segment "DATA"
.proc _b9ValidateViewRle
    ldx RAM_BANK
    phx
    sta RAM_BANK
    ldy #5
    lda (c_sp),y
    sta readByte+2
    dey
    lda (c_sp),y
    tax                         ; X advances through the aligned source page.
    dey
    lda (c_sp),y
    sta endPage+1
    dey
    lda (c_sp),y
    sta next+1
    dey
    lda (c_sp),y
    eor #$ff                    ; A row starts at 255 - width.
    sta row+1
    lda (c_sp)
    tay                         ; Rows still to finish.
row:
    lda #0
    sta addRun+1
next:
    cpx #0
    bne readByte
    lda readByte+2
endPage:
    cmp #0
    beq invalid
readByte:
    lda $a000,x
    beq rowEnd
    and #$0f
    beq invalid
    clc
addRun:
    adc #0                      ; Carry iff the row exceeds its declared width.
    bcs invalid
    sta addRun+1
    inx
    bne next
    inc readByte+2
    bra next
rowEnd:
    dey
    beq valid                   ; The remainder of a short row is transparent.
    inx
    bne row
    inc readByte+2
    bra row
invalid:
    lda #0
    bra done
valid:
    lda #1
done:
    plx
    stx RAM_BANK
    jmp incsp6
.endproc

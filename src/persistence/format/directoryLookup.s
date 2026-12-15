.segment "LOWCODE"

; A/X is the signed count. Only the four offset bytes require the directory bank.
.proc _b6SaveDirectoryHasResource
    cpx #0
    bmi outside
    bne lookup
    cmp (c_sp)
    bcc outside
    beq outside
lookup:
    jsr popa
    ldx #0
    jsr mulax5
    jsr tosaddax
    sta ptr1
    stx ptr1+1
    ldx RAM_BANK
    lda #$10
    sta RAM_BANK
    ldy #1                      ; Skip fileNum. EMPTY is FF FF 0F 00.
    lda (ptr1),y
    iny
    and (ptr1),y
    ina
    bne present
    iny
    lda (ptr1),y
    eor #$0f
    iny
    ora (ptr1),y
    beq done
present:
    lda #1
done:
    stx RAM_BANK
    ldx #0                      ; cc65 promotes the boolean result in A/X.
    rts
outside:
    lda #0
    tax
    jmp incsp3
.endproc

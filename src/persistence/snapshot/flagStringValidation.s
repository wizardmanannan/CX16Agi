.segment "CODE"

; A/X points to the first string. Both spans are wholly in the first snapshot bank.
.proc _b6ValidateSnapshotFlagsAndStrings
    sta ptr1
    stx ptr1+1
    lda RAM_BANK
    pha
    lda #FIRST_BANK
    sta RAM_BANK

    ldy #0
@flag:
    lda _saveSnapshot+256,y
    cmp #2
    bcs @invalid
    iny
    bne @flag

    ldx #12
@byte:
    lda (ptr1),y
    beq @next_slot
    iny
    cpy #40
    bcc @byte

@invalid:
    lda #0
    tax
    bra @restore

@next_slot:
    dex
    beq @valid
    clc
    lda ptr1
    adc #40
    sta ptr1
    bcc :+
    inc ptr1+1
:
    ldy #0
    bra @byte

@valid:
    inc a                       ; The terminator and exhausted slot count left A/X zero.
@restore:
    ply
    sty RAM_BANK
    rts
.endproc

.segment "BANKRAM0A"

; cc65 fastcall: length in A/X, then pointer and CRC on the C stack.
.proc _b6SaveCrc16Bytes
    pha
    phx
    jsr popax
    sta ptr1
    stx ptr1+1
    jsr popax
    sta tmp1
    stx tmp2
    ldy #0
    plx
    beq @tail
    jsr crcPages
@tail:
    plx
    beq @done
    jsr crcSpan
@done:
    lda tmp1
    ldx tmp2
    rts
.endproc

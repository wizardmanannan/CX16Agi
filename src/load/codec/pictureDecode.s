.setcpu "65C02"

.import addysp, callptr4, decsp2, pushax
.importzp c_sp, ptr4
.export _b6ExpandAGIv3Picture

; cc65 software stack after saving outputSize and reserving two bytes.
VALUE = 0
PREVIOUS_HIGH = 1
OUTPUT_LEFT = 2
WRITE_CONTEXT = 4
WRITE_FN = 6
INPUT_LEFT = 8
READ_CONTEXT = 10
READ_FN = 12
FRAME_SIZE = 14

.segment "BANKRAM06"

; Callbacks execute in this bank and can overwrite cc65 scratch registers.
.proc _b6ExpandAGIv3Picture
    jsr pushax
    jsr decsp2
    ldy #OUTPUT_LEFT
    lda (c_sp),y
    iny
    ora (c_sp),y
    beq fail
    ldy #INPUT_LEFT
    lda (c_sp),y
    iny
    ora (c_sp),y
    beq fail
    ldy #READ_FN
    lda (c_sp),y
    iny
    ora (c_sp),y
    beq fail
    ldy #WRITE_FN
    lda (c_sp),y
    iny
    ora (c_sp),y
    bne aligned
fail:
    lda #0
finish:
    ldy #FRAME_SIZE
    jmp addysp

aligned:
    jsr readNext
    bcc endOfRead
    cmp #$f0
    beq alignedColor
    cmp #$f2
    beq alignedColor
    jsr emit
    bne aligned
    bra fail

alignedColor:
    jsr emit
    beq fail
    jsr readNext
    bcc fail
    lsr a
    lsr a
    lsr a
    lsr a
    jsr emit
    beq fail

saveLowNibble:
    lda (c_sp)
    asl a
    asl a
    asl a
    asl a
    ldy #PREVIOUS_HIGH
    sta (c_sp),y
shifted:
    jsr readNext
    bcc endOfRead
    lsr a
    lsr a
    lsr a
    lsr a
    ldy #PREVIOUS_HIGH
    ora (c_sp),y
    cmp #$f0
    beq shiftedColor
    cmp #$f2
    beq shiftedColor
    jsr emit
    bne saveLowNibble
    bra fail

shiftedColor:
    jsr emit
    beq fail
    lda (c_sp)
    and #$0f
    jsr emit
    bne aligned
    bra fail

endOfRead:
    cmp #1
    bne fail
    ldy #OUTPUT_LEFT
    lda (c_sp),y
    iny
    ora (c_sp),y
    bne fail
    lda #1
    bra finish

; Carry set returns a byte. Carry clear returns 1 at the declared input
; boundary or 0 if the callback failed before that boundary.
readNext:
    ldy #INPUT_LEFT
    lda (c_sp),y
    bne takeInput
    iny
    lda (c_sp),y
    beq inputExhausted
    dec a
    sta (c_sp),y
    dey
    lda #0
takeInput:
    dec a
    sta (c_sp),y
    ldy #READ_CONTEXT
    jsr pushContext
    lda c_sp
    clc
    adc #2+VALUE
    ldx c_sp+1
    bcc callReader
    inx
callReader:
    jsr callptr4
    cmp #0
    beq readFailed
    lda (c_sp)
    sec
    rts
inputExhausted:
    lda #1
readFailed:
    clc
    rts

; Check the output limit before calling the writer. Leave Z set on failure.
emit:
    pha
    ldy #OUTPUT_LEFT
    lda (c_sp),y
    bne takeOutput
    iny
    lda (c_sp),y
    beq outputExhausted
    dec a
    sta (c_sp),y
    dey
    lda #0
takeOutput:
    dec a
    sta (c_sp),y
    ldy #WRITE_CONTEXT
    jsr pushContext
    pla
    jsr callptr4
    cmp #0
    rts
outputExhausted:
    pla
    lda #0
    rts

; On the C stack the context comes immediately before the function pointer.
pushContext:
    lda (c_sp),y
    pha
    iny
    lda (c_sp),y
    tax
    iny
    lda (c_sp),y
    sta ptr4
    iny
    lda (c_sp),y
    sta ptr4+1
    pla
    jmp pushax
.endproc

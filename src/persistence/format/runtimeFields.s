.import _horizon, _dirnOfEgo, _controlMode, _score, _picFNum, _showPicCalled
.import _b6Hund, timerHundredthsToPhase
.import _priorityBase, _callC1, _callC2, _b6PictureBaseValid, _bAPopulatePrecomputedPriorityTable

.segment "BANKRAM0A"

; A/X = output buffer, C stack = captured timer. Pack MEKS v5 field order.
.proc _b6PackSaveRuntime
    sta ptr1
    stx ptr1+1
    ldy #0
    .macro pack field
        lda field
        sta (ptr1),y
        iny
    .endmacro
    pack _horizon
    pack _dirnOfEgo
    pack _dirnOfEgo+1
    pack _controlMode
    pack _score
    pack _score+1
    pack _picFNum
    pack _picFNum+1
    pack _showPicCalled
    lda (c_sp)
    sta (ptr1),y
    ldy #1
    lda (c_sp),y
    ldy #10
    sta (ptr1),y
    jmp incsp2
.endproc

; Decode MEKS v5 fields in stream order. Apply each complete field, even on
; a later short read. The shared byte transfer owns the CRC and position.
.proc _b6ReadSaveRuntime
    .macro applyValue field, width, zeroExtend
        .local skip
        sta tmp1
        ldy #24                 ; SaveStream.apply
        lda (ptr1),y
        beq skip
        lda tmp1
        sta field
        .if width = 2
            stx field+1
        .elseif zeroExtend
            stz field+1
        .endif
skip:
    .endmacro

    .macro streamWord offset
        ldy #offset
        sta (ptr1),y
        pha
        txa
        iny
        sta (ptr1),y
        pla
    .endmacro

    sta ptr1
    stx ptr1+1
    ldy #2
    jsr subysp
    jsr transferByte
    bcc fail
    applyValue _horizon, 1, 0
    jsr readWord
    bcc fail
    applyValue _dirnOfEgo, 2, 0
    jsr transferByte
    bcc fail
    applyValue _controlMode, 1, 1
    bra score
fail:
    lda #0
    tax
    jmp incsp2
score:
    jsr readWord
    bcc fail
    applyValue _score, 2, 0
    jsr readWord
    bcc fail
    streamWord 21               ; SaveStream.picture
    applyValue _picFNum, 2, 0
    jsr transferByte
    bcc fail
    cmp #2
    bcs fail
    ldy #25                     ; SaveStream.pictureShown
    sta (ptr1),y
    applyValue _showPicCalled, 1, 0
    jsr readWord
    bcc fail
    streamWord 29               ; SaveStream.timer
    ldy #24                     ; SaveStream.apply
    lda (ptr1),y
    beq timerDone
    cpx #0
    bne lastPhase
    ldy #29
    lda (ptr1),y
    cmp #99
    bcs lastPhase
    tay
    lda timerHundredthsToPhase,y
    bra setPhase
lastPhase:
    lda #59                     ; Legacy out-of-range words saturate.
setPhase:
    sta _b6Hund
timerDone:
    lda #1
    ldx #0
    jmp incsp2

readWord:
    jsr transferByte
    bcc done
    ldy #1
    sta (c_sp),y               ; Hold the low byte until its partner arrives.
    jsr transferByte
    bcc done
    tax
    ldy #1
    lda (c_sp),y
    rts
transferByte:
    lda c_sp
    sta ptr2
    lda c_sp+1
    sta ptr2+1
    lda ptr1
    ldx ptr1+1
    jsr pushax
    jsr _b6TransferSaveByte::transfer
    cmp #1
    bcc done
    lda (ptr2)
done:
    rts
.endproc

; The operation count follows picture preflight in the caller.
.proc _b6TransferSavePictureControls
    sta ptr1
    stx ptr1+1
    ldy #2
    jsr subysp
    lda _priorityBase
    jsr transfer
    bcc fail
    bne call1
    cmp #169
    bcs fail
    sta tmp1
    ldy #24                     ; SaveStream.apply
    lda (ptr1),y
    beq call1
    lda tmp1
    sta _priorityBase
    lda ptr1
    ldx ptr1+1
    jsr pushax
    jsr _bAPopulatePrecomputedPriorityTable
    jsr popax
    sta ptr1
    stx ptr1+1
    bra call1
fail:
    lda #0
    tax
    jmp incsp2
call1:
    lda _callC1
    jsr transfer
    bcc fail
    bne call2
    cmp #2
    bcs fail
    applyValue _callC1, 1, 0
call2:
    lda _callC2
    jsr transfer
    bcc fail
    bne pictureBase
    cmp #2
    bcs fail
    applyValue _callC2, 1, 0
pictureBase:
    lda _b6PictureBaseValid
    jsr transfer
    bcc fail
    bne success
    cmp #2
    bcs fail
    ldy #26                     ; SaveStream.pictureBaseValid
    sta (ptr1),y
    applyValue _b6PictureBaseValid, 1, 0
success:
    lda #1
    ldx #0
    jmp incsp2
transfer:
    sta (c_sp)
    jsr _b6ReadSaveRuntime::transferByte
    bcc done
    pha
    ldy #23                     ; Return with Z set for a successful read.
    lda (ptr1),y
    tax
    pla
    cpx #0
done:
    rts
.endproc

.setcpu "65C02"
.include "cbm_kernal.inc"

.import _cbm_k_open, _cbm_read, _cbm_k_close
.import addysp, pusha, pushax, subysp
.importzp c_sp, sreg

.ifdef VERBOSE
.export _b6SeekVolume
.else
.export _b6Cx16_fseek := _b6SeekVolume
.endif

.segment "CODE"

REPLY_SIZE = 41
COMMAND_LFN = 15
DOS_DEVICE = 8

; Offset arrives in A/X/sreg and the channel byte is on the C stack.
.proc _b6SeekVolume
    php
    pha
    ; Reuse the stacked channel as the last byte of the reply buffer.
    ldy #REPLY_SIZE-1
    jsr subysp
    lda (c_sp),y
    ldy #1
    sta (c_sp),y
    iny
    pla
    sta (c_sp),y
    iny
    txa
    sta (c_sp),y
    iny
    lda sreg
    sta (c_sp),y
    iny
    lda sreg+1
    sta (c_sp),y
    lda #$50                    ; PETSCII P, followed by the channel and offset.
    sta (c_sp)
    lda #6
    ldx c_sp
    ldy c_sp+1
    jsr SETNAM
    lda #COMMAND_LFN
    ldx #DOS_DEVICE
    tay
    jsr SETLFS
    jsr _cbm_k_open
    cmp #0
    beq readReply
    cmp #5                      ; Only device-not-present leaves a file entry.
    bne failed
    lda #COMMAND_LFN
    jsr _cbm_k_close
    bra failed

readReply:
    lda #COMMAND_LFN
    jsr pusha
    lda c_sp
    ldx c_sp+1
    ina
    bne :+
    inx
:
    jsr pushax
    lda #REPLY_SIZE
    ldx #0
    jsr _cbm_read
    phx
    pha
    lda #COMMAND_LFN
    jsr _cbm_k_close
    pla
    ply
    bne failed                  ; A valid signed length has a zero high byte.
    cmp #4
    bcc failed
    cmp #REPLY_SIZE+1
    bcs failed
    tay
    dey
    lda (c_sp),y
    cmp #$0D
    bne failed
    ldy #2
    lda (c_sp),y
    cmp #$2C
    bne failed
    dey
    lda (c_sp),y
    cmp #$30
    bne failed
    lda (c_sp)
    eor #$30                    ; A matching first digit is also the success value.
    beq done

failed:
    lda #$FF
done:
    tax
    ldy #REPLY_SIZE
    jsr addysp
    plp                         ; Serial fallback can leave interrupts enabled.
    rts
.endproc

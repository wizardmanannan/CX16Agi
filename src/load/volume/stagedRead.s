.setcpu "65C02"
.include "goldenRamWorkArea.s"

.import addysp, decsp2, incsp4, pusha, pushax
.importzp c_sp, ptr1
.import _cbm_read, _b6VolumeReadError, _memCpyBanked
.export _b6ReadExactly, _b6ReadStagedVolume

.segment "CODE"

SEQUENTIAL_LFN = 2

; A/X = requested size, stack = destination. Retain both across cbm_read.
.proc _b6ReadExactly
    jsr pushax
    ldy #1
    lda (c_sp),y
    ora (c_sp)
    beq done
next:
    lda #SEQUENTIAL_LFN
    jsr pusha
    ; The one-byte LFN is above the saved size and destination.
    ldy #4
    lda (c_sp),y
    tax
    dey
    lda (c_sp),y
    jsr pushax
    ldy #4
    lda (c_sp),y
    tax
    dey
    lda (c_sp),y
    jsr _cbm_read

    ; Reject negative results, EOF and counts above the requested remainder.
    cpx #$80
    bcs readError
    sta ptr1
    txa
    ora ptr1
    beq readError
    sec
    lda (c_sp)
    sbc ptr1
    sta (c_sp)
    stx ptr1+1
    ldy #1
    lda (c_sp),y
    sbc ptr1+1
    bcc readError
    sta (c_sp),y
    ora (c_sp)
    beq done

    iny
    clc
    lda (c_sp),y
    adc ptr1
    sta (c_sp),y
    iny
    lda (c_sp),y
    adc ptr1+1
    sta (c_sp),y
    bra next
done:
    ldx #0
    lda #1
    jmp incsp4
readError:
    jsr incsp4
    jmp _b6VolumeReadError
.endproc

.segment "BANKRAM06"

; A/X = size, stack = bank and destination. Keep frame state across calls.
.proc _b6ReadStagedVolume
    AMOUNT = 0
    REMAINING = 2
    BANK = 4
    DESTINATION = 5
    FRAME_SIZE = 7

    jsr pushax
    jsr decsp2
chunk:
    ldy #REMAINING+1
    lda (c_sp),y
    tax
    dey
    ora (c_sp),y
    bne chooseAmount
    lda #1
finish:
    ldy #FRAME_SIZE
    jmp addysp
chooseAmount:
    lda (c_sp),y
    cpx #>LOCAL_WORK_AREA_SIZE
    bcc saveAmount
    bne fullChunk
    cmp #<LOCAL_WORK_AREA_SIZE
    bcc saveAmount
fullChunk:
    lda #<LOCAL_WORK_AREA_SIZE
    ldx #>LOCAL_WORK_AREA_SIZE
saveAmount:
    sta (c_sp)
    txa
    ldy #AMOUNT+1
    sta (c_sp),y

    lda #<GOLDEN_RAM_WORK_AREA
    ldx #>GOLDEN_RAM_WORK_AREA
    jsr pushax
    ldy #AMOUNT+3
    lda (c_sp),y
    tax
    dey
    lda (c_sp),y
    jsr _b6ReadExactly
    cmp #0
    beq finish

    ldy #DESTINATION+1
    lda (c_sp),y
    tax
    dey
    lda (c_sp),y
    jsr pushax
    lda #<GOLDEN_RAM_WORK_AREA
    ldx #>GOLDEN_RAM_WORK_AREA
    jsr pushax
    ldy #BANK+4
    lda (c_sp),y
    jsr pusha
    ldy #AMOUNT+6
    lda (c_sp),y
    tax
    dey
    lda (c_sp),y
    jsr _memCpyBanked

    ldy #REMAINING
    sec
    lda (c_sp),y
    sbc (c_sp)
    sta (c_sp),y
    iny
    lda (c_sp),y
    ldy #AMOUNT+1
    sbc (c_sp),y
    ldy #REMAINING+1
    sta (c_sp),y
    ldy #DESTINATION
    clc
    lda (c_sp),y
    adc (c_sp)
    sta (c_sp),y
    iny
    lda (c_sp),y
    ldy #AMOUNT+1
    adc (c_sp),y
    ldy #DESTINATION+1
    sta (c_sp),y
    jmp chunk
.endproc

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

.include "cbm_kernal.inc"
.importzp ptr2
MACPTR = $FF44

; X selects a single bank, ptr2 is the destination and ptr1 the remaining
; length. The caller owns CHKIN/CLRCHN. Return READST (or $ff on a bad
; count) so the caller can distinguish a short EOF from a device error.
.segment "CODE"
.export readBankSpan, readSaveBankSpan
.importzp tmp1
readBankSpan:
    ldy #0
readSaveBankSpan:
    sty tmp1
; R49 may defer EOI until the next block. Keep the actual remaining count.
.proc transferSpan
    lda $00
    pha
    stx $00
    jsr READST
    bne status
next:
    ; A zero request permits up to 512 bytes, possibly past the buffer.
    lda ptr1
    ldx ptr1+1
    bne full
    sec
    sbc tmp1                    ; Save reads leave the final byte for R49 EOI.
    beq byteRead
    bra :+
full:
    lda #255
:
    ldx ptr2
    ldy ptr2+1
    clc
    jsr MACPTR
    bcs byteRead
    tya
    bne failed
    txa
    beq empty
    adc ptr2                    ; MACPTR clears carry when supported.
    sta ptr2
    bcc :+
    inc ptr2+1
:
    txa
    eor #$ff
    sec
    adc ptr1
    sta ptr1
    lda ptr1+1
    sbc #0
    bcc failed
    sta ptr1+1
    jsr READST
    bne status
    lda ptr1
    ora ptr1+1
    bne next
restore:
    plx
    stx $00
    rts
byteRead:
    ; Count the initial partial page as a page. DEC can then test the
    ; low byte directly, touching the high byte only at a boundary.
    lda ptr1
    beq read
    inc ptr1+1
read:
    ; Only count valid bytes. A directory read error must report the exact
    ; prefix so the loader can distinguish a broken record from a missing one.
    ; CHKIN already selected disk and READST gates every transfer.
    ; Skip CHRIN's keyboard/screen dispatch, as R49's own LOAD does.
    jsr ACPTR
    sta (ptr2)
    jsr READST
    beq valid
    jsr checkEnd
    cmp #$40
    bne short
valid:
    inc ptr2
    bne :+
    inc ptr2+1
:
    dec ptr1
    bne :+
    dec ptr1+1
    beq restore
:
    tax                         ; A still holds READST, including final EOI.
    beq read
short:
    ldx ptr1                    ; Undo the partial page on early exit.
    beq restore
    dec ptr1+1
    bra restore
empty:
    jsr READST                  ; Deferred EOF can arrive without a byte.
    bne status
failed:
    lda #$ff
    bra restore
status:
    plx
    stx $00
; R49 can report EOI with a talk error and no valid final byte.
checkEnd:
    cmp #$40
    bne :+
    lda $0268
    and #$60
    cmp #$60
    lda #$40
    bcc :+
    lda #$ff
:
    rts
.endproc

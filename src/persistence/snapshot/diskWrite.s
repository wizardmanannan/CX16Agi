.segment "BANKRAM0C"

MCIOUT = $feb1

; The header was written on this unbuffered cc65 stream. Keep its
; output channel selected across all snapshot spans.
.proc _b6WriteSavePayload
    remaining = 0
    count = 2
    file = 4

    ; Reject before selecting a channel or emitting a partial snapshot.
    cpx #>SNAPSHOT_CAPACITY
    bcc valid
    bne oversized
    cmp #<(SNAPSHOT_CAPACITY+1)
    bcc valid
oversized:
    lda #0
    tax
    jmp incsp2
valid:
    pha
    jsr decsp2
    pla
    jsr pushax
    lda (c_sp)
    ldy #1
    ora (c_sp),y
    beq done
    ldx #0
    lda MCIOUT
    cmp #$4c
    bne stdio
    ldy #file+1
    jsr ldaxysp
    sta ptr4
    stx ptr4+1
    lda (ptr4)
    clc
    adc #3                      ; filedes.inc LFN_OFFS
    tax
    jsr CHKOUT
    bcs error
    ldx #0
native:
    jsr prepare
    phx
    jsr writeSnapshotBytes
    bcs unsupported
    plx
    cmp #0
    bne error
    inx
    lda (c_sp)
    ldy #1
    ora (c_sp),y
    beq close
    bra native
close:
    jsr CLRCHN
done:
    ldy #file+1
    jsr ldaxysp
    jsr _ferror
    cmp #0
    bne failed
    ina
    jmp incsp6

unsupported:
    ; Never retry a partially written span.
    jsr READST
    cmp #0
    bne dropIndex
    lda ptr1
    ldy #count
    cmp (c_sp),y
    bne dropIndex
    iny
    lda ptr1+1
    cmp (c_sp),y
    bne dropIndex
    jsr CLRCHN
    plx
    bra buffered
dropIndex:
    plx
error:
    jsr CLRCHN
    ldy #_FILE::f_flags
    lda (ptr4),y
    ora #_FERROR
    sta (ptr4),y
failed:
    ldx #0
    txa
    jmp incsp6

stdio:
    jsr prepare
buffered:
    phx
    txa
    tay
    lda banks,y
    pha
    lda address_low,y
    ldx address_high,y
    jsr pushax
    lda #1
    jsr pusha0
    ldy #count+7
    jsr pushwysp
    ldy #file+7
    jsr ldaxysp
    ply
    jsr fwriteSnapshotSpan
    ldy #count
    cmp (c_sp),y
    bne shortWrite
    iny
    txa
    cmp (c_sp),y
    bne shortWrite
    plx
    inx
    lda (c_sp)
    ldy #1
    ora (c_sp),y
    bne :+
    jmp done
:
    bra stdio
shortWrite:
    plx
    bra failed

; Subtract a complete span or take the remaining prefix. Keep the
; original count for short-write detection and unsupported devices.
prepare:
    sec
    lda (c_sp)
    sbc size_low,x
    sta ptr1
    ldy #1
    lda (c_sp),y
    sbc size_high,x
    bcc last
    sta (c_sp),y
    lda ptr1
    sta (c_sp)
    lda size_low,x
    ldy size_high,x
    bra store
last:
    lda (c_sp),y
    pha
    lda (c_sp)
    pha
    lda #0
    sta (c_sp),y
    sta (c_sp)
    pla
    ply
store:
    sta ptr1
    sty ptr1+1
    ldy #count
    sta (c_sp),y
    iny
    lda ptr1+1
    sta (c_sp),y
    rts
.endproc

.segment "CODE"
.proc fwriteSnapshotSpan
    sty RAM_BANK
    jsr _fwrite
    ldy #$0c
    sty RAM_BANK
    rts
.endproc

; Carry set for unsupported, A nonzero for error, zero on success.
.proc writeSnapshotBytes
    lda banks,x
    sta RAM_BANK
    lda address_low,x
    sta ptr2
    lda address_high,x
    sta ptr2+1
next:
    lda ptr1
    ldx ptr1+1
    beq :+
    lda #255                    ; A=0 permits a device-defined block size.
:
    ldx ptr2
    ldy ptr2+1
    clc
    jsr MCIOUT
    bcs restore
    tya
    bne error
    txa
    beq error
    adc ptr2                    ; carry clear on supported writes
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
    bcc error
    sta ptr1+1
    jsr READST                  ; A failed last byte can still count.
    bne error
    lda ptr1
    ora ptr1+1
    bne next
    clc
restore:
    ldy #$0c
    sty RAM_BANK
    rts
error:
    lda #1
    clc
    bra restore
.endproc

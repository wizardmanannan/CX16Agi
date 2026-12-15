.setcpu "65C02"
.include "goldenRamWorkArea.s"

.import popax, _fileno
.import _cbm_k_chkin, _cbm_k_clrch, fdtab
.import readBankSpan
.importzp ptr1, ptr2, tmp2
.export _b6ReadDirectoryChunk, _b6PublishDirectoryChunk, _b6ParseDirectoryHeader

.segment "CODE"

RAM_BANK = $00
DIRECTORY_BANK = $10
CC65_LFN_OFFSET = 3             ; CBM runtime's filedes.inc
CC65_LFN_EOF = $80
READ_ERROR_HI = $20
READ_END_HI = $40

.assert LOCAL_WORK_AREA_SIZE < 512, error, "directory chunk length needs nine bits"

; A/X = nonzero byte request, stack = input FILE*. Keep the byte count on I/O error
; because AGIv2 distinguishes a failed entry start from a failed continuation.
.proc _b6ReadDirectoryChunk
    php
    pha
    phx
    jsr popax
    jsr _fileno
    cpx #0
    bne openError
    tax
    stx tmp2
    lda fdtab,x
    bmi alreadyEnded
    txa
    clc
    adc #CC65_LFN_OFFSET
    jsr _cbm_k_chkin
    cmp #0
    bne openError
    plx
    pla
    sta ptr1
    stx ptr1+1
    lda #<GOLDEN_RAM_WORK_AREA
    sta ptr2
    lda #>GOLDEN_RAM_WORK_AREA
    sta ptr2+1
    ldx RAM_BANK
    ldy #0
    jsr readBankSpan
    cmp #0
    beq close
    cmp #READ_END_HI
    bne readError
    ; Like cc65 read(), remember EOI until fclose releases the descriptor.
    ldy tmp2
    lda fdtab,y
    ora #CC65_LFN_EOF
    sta fdtab,y
    lda #READ_END_HI
    bra close
readError:
    lda #READ_ERROR_HI
close:
    sta tmp2
    jsr _cbm_k_clrch
    sec
    lda ptr2
    sbc #<GOLDEN_RAM_WORK_AREA
    tay
    lda ptr2+1
    sbc #>GOLDEN_RAM_WORK_AREA
    ora tmp2
    tax
    plp
    tya
    rts
openError:
    lda #READ_ERROR_HI
    bra noInput
alreadyEnded:
    lda #READ_END_HI
noInput:
    plx
    tax
    pla
    plp
    lda #0
    rts
.endproc

.export _b6ClearDirectories
.import _logdir, _picdir, _viewdir, _snddir
.assert _picdir = _logdir + 1280, lderror, "directory layout"
.assert _viewdir = _picdir + 1280, lderror, "directory layout"
.assert _snddir = _viewdir + 1280, lderror, "directory layout"
.proc _b6ClearDirectories
    lda RAM_BANK
    pha
    lda #DIRECTORY_BANK
    sta RAM_BANK
    lda #<_logdir
    sta ptr1
    lda #>_logdir
    sta ptr1+1
    ldx #20
    lda #0
    tay
loop:
    sta (ptr1),y
    iny
    bne loop
    inc ptr1+1
    dex
    bne loop
    pla
    sta RAM_BANK
    rts
.endproc

; A = nonzero record count, stack = destination. Both code and scratch are
; below the bank window. Restore the caller's bank before restoring interrupts.
.proc _b6PublishDirectoryChunk
    php
    sei
    pha
    jsr popax
    sta ptr2
    stx ptr2+1
    plx
    lda #<GOLDEN_RAM_WORK_AREA
    sta ptr1
    lda #>GOLDEN_RAM_WORK_AREA
    sta ptr1+1
    lda RAM_BANK
    pha
    lda #DIRECTORY_BANK
    sta RAM_BANK
next:
    lda (ptr1)
    pha
    lsr
    lsr
    lsr
    lsr
    sta (ptr2)
    ldy #2
    lda (ptr1),y
    dey
    sta (ptr2),y
    lda (ptr1),y
    iny
    sta (ptr2),y
    pla
    and #$0F
    iny
    sta (ptr2),y
    iny
    lda #0
    sta (ptr2),y
    clc
    lda ptr1
    adc #3
    sta ptr1
    bcc :+
    inc ptr1+1
:
    clc
    lda ptr2
    adc #5
    sta ptr2
    bcc :+
    inc ptr2+1
:
    dex
    bne next
    pla
    sta RAM_BANK
    plp
    rts
.endproc

; A/X = counts[3]. The caller has already read eight bytes into Golden RAM.
.proc _b6ParseDirectoryHeader
    sta ptr1
    stx ptr1+1
    lda GOLDEN_RAM_WORK_AREA
    cmp #8
    bne invalid
    lda GOLDEN_RAM_WORK_AREA+1
    bne invalid
    ldy #0
next:
    sec
    lda GOLDEN_RAM_WORK_AREA+2,y
    sbc GOLDEN_RAM_WORK_AREA,y
    sta tmp2
    lda GOLDEN_RAM_WORK_AREA+3,y
    sbc GOLDEN_RAM_WORK_AREA+1,y
    bcc invalid
    cmp #3
    bcc divide
    bne invalid
    lda tmp2
    bne invalid
    ldx #1                      ; $0300 bytes are 256 entries.
    bra store
divide:
    ldx #8
divideBit:
    asl tmp2
    rol a
    cmp #3
    bcc :+
    sbc #3
    inc tmp2
:
    dex
    bne divideBit
    cmp #0
    bne invalid
    lda tmp2
store:
    sta (ptr1),y
    iny
    txa
    sta (ptr1),y
    iny
    cpy #6
    bne next
    lsr a                       ; The final count's high byte is 0 or 1.
    tax
    ina
    rts
invalid:
    lda #0
    tax
    rts
.endproc

.include "load/directory/names.s"

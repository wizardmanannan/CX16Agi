.setcpu "65C02"
.include "load/codec/lzw/Frame.s"

.import pushax, _trampoline, _b10TryBankedAlloc, _b10BankedDealloc
.importzp c_sp, ptr1, ptr2, ptr3, ptr4, tmp1, tmp2, tmp4
.export lzwAllocate, lzwFree, lzwBuildString, lzwAddEntry, lzwPopSuffix

RAM_BANK = $00
MEMORY_MANAGER_BANK = $10

.segment "BANKRAM06"

.proc lzwAllocate
    lda #0
    tax
    storeWord LZW_PREFIX
    storeWord LZW_SCRATCH
    lda #< (2 * LZW_ENTRIES)
    ldx #> (2 * LZW_ENTRIES)
    jsr pushax
    frameAddress LZW_PREFIX_BANK+2
    jsr allocate
    storeWord LZW_PREFIX
    dey
    ora (c_sp),y
    beq failed
    lda #< (LZW_ENTRIES + LZW_LIMIT)
    ldx #> (LZW_ENTRIES + LZW_LIMIT)
    jsr pushax
    frameAddress LZW_SCRATCH_BANK+2
    jsr allocate
    storeWord LZW_SCRATCH
    dey
    ora (c_sp),y
    beq failed
    sec
    rts
failed:
    clc
    rts

allocate:
    ldy #<_b10TryBankedAlloc
    sty ptr4
    ldy #>_b10TryBankedAlloc
    sty ptr4+1
    bra callAllocator
.endproc

.proc lzwFree
    ldy #LZW_SCRATCH
    jsr freeBank
    ldy #LZW_PREFIX
freeBank:
    lda (c_sp),y
    pha
    iny
    lda (c_sp),y
    tax
    pla
    bne allocated
    cpx #0
    beq done
allocated:
    iny
    phy
    jsr pushax
    ply
    iny
    iny
    lda (c_sp),y
    ldy #<_b10BankedDealloc
    sty ptr4
    ldy #>_b10BankedDealloc
    sty ptr4+1
    bra callAllocator
done:
    rts
.endproc

callAllocator:
    ldy #MEMORY_MANAGER_BANK
    sty tmp4
    jmp _trampoline

.segment "CODE"

; A/X contains a live dictionary code. Calculate both entry addresses.
.proc entryPointers
    sec
    sbc #<LZW_FIRST_ENTRY
    tay
    txa
    sbc #>LZW_FIRST_ENTRY
    tax
    tya
    pha
    ldy #LZW_SCRATCH
    clc
    adc (c_sp),y
    sta ptr2
    txa
    iny
    adc (c_sp),y
    sta ptr2+1

    ; Prefix entries are two bytes wide.
    pla
    asl a
    tay
    txa
    rol a
    tax
    tya
    ldy #LZW_PREFIX
    clc
    adc (c_sp),y
    sta ptr1
    txa
    iny
    adc (c_sp),y
    sta ptr1+1
    rts
.endproc

; Resolve a previously validated code. Each prefix precedes its entry, so the
; chain ends at a literal and uses at most LZW_ENTRIES suffix bytes.
.proc lzwBuildString
    ldy RAM_BANK
    phy
    pha
    jsr stackBase
    lda ptr3
    sta tmp1
    lda ptr3+1
    sta tmp2
    pla
next:
    jsr entryPointers
    ldy #LZW_SCRATCH_BANK
    lda (c_sp),y
    sta RAM_BANK
    lda (ptr2)
    sta (ptr3)
    inc ptr3
    bne :+
    inc ptr3+1
:
    ldy #LZW_PREFIX_BANK
    lda (c_sp),y
    sta RAM_BANK
    ldy #1
    lda (ptr1),y
    tax
    lda (ptr1)
    cpx #0
    bne next
    ldy #LZW_FIRST
    sta (c_sp),y
    pla
    sta RAM_BANK

    lda ptr3
    sec
    sbc tmp1
    ldy #LZW_LENGTH
    sta (c_sp),y
    lda ptr3+1
    sbc tmp2
    iny
    sta (c_sp),y
    rts
.endproc

.proc lzwAddEntry
    lda RAM_BANK
    pha
    loadWord LZW_NEXT
    jsr entryPointers
    ldy #LZW_PREFIX_BANK
    lda (c_sp),y
    sta RAM_BANK
    loadWord LZW_OLD
    sta (ptr1)
    ldy #1
    txa
    sta (ptr1),y
    ldy #LZW_SCRATCH_BANK
    lda (c_sp),y
    sta RAM_BANK
    ldy #LZW_FIRST
    lda (c_sp),y
    sta (ptr2)
    pla
    sta RAM_BANK
    rts
.endproc

.proc lzwPopSuffix
    jsr stackBase
    ldy #LZW_LENGTH
    lda (c_sp),y
    bne :+
    iny
    lda (c_sp),y
    dec a
    sta (c_sp),y
    dey
    lda #0
:
    dec a
    sta (c_sp),y
    clc
    adc ptr3
    sta ptr3
    iny
    lda (c_sp),y
    adc ptr3+1
    sta ptr3+1
    ldx RAM_BANK
    ldy #LZW_SCRATCH_BANK
    lda (c_sp),y
    sta RAM_BANK
    lda (ptr3)
    stx RAM_BANK
    rts
.endproc

stackBase:
    ldy #LZW_SCRATCH
    lda (c_sp),y
    clc
    adc #<LZW_ENTRIES
    sta ptr3
    iny
    lda (c_sp),y
    adc #>LZW_ENTRIES
    sta ptr3+1
    rts

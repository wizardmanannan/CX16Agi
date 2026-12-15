; Included by init.s. The bank initialization loops run from the .INIT overlay.
.import _get_numbanks, _puts, _exit
.import _b10InitDynamicMemory, _b10InitZeroPage
.import __RAMINIT_LOAD__, __RAMINIT_SIZE__
.importzp ptr1, ptr2

MACPTR = $FF44                  ; A bytes or up to 512 when A is zero.
IMAGE_FILE = 2                  ; Logical file and secondary address.
IMAGE_DEVICE = 8
STATUS_END = $40
R49_CBDOS_FLAGS = $0268
CBDOS_ERROR = $20
CBDOS_TALK_ERROR = $40 | CBDOS_ERROR
NUMBERED_BANKS = $12

.import __BANKRAM01_SIZE__, __BANKRAM02_SIZE__, __BANKRAM03_SIZE__, __BANKRAM04_SIZE__
.import __BANKRAM05_SIZE__, __BANKRAM06_SIZE__, __BANKRAM07_SIZE__, __BANKRAM08_SIZE__
.import __BANKRAM09_SIZE__, __BANKRAM0A_SIZE__, __BANKRAM0B_SIZE__, __BANKRAM0C_SIZE__
.import __BANKRAM0D_SIZE__, __BANKRAM0E_SIZE__, __BANKRAM0F_SIZE__, __BANKRAM10_SIZE__
.import __BANKRAM11_SIZE__, __BANKRAM12_SIZE__

.assert .bank(_b10InitDynamicMemory) = .bank(_b10InitZeroPage), lderror, "Allocator initializers must share a bank"
.assert __RAMINIT_SIZE__ > 0 .and __RAMINIT_LOAD__ + __RAMINIT_SIZE__ <= $0800, lderror, "Startup overlay must fit in user RAM"

.segment "BSS"
startupImageName: .res 2
imageRemaining: .res 2
imageChunk: .res 1

.segment "CODE"
.proc _loadInitBankAndInitMemory
    php
    lda RAM_BANK
    pha
    lda #<initName
    sta startupImageName
    lda #>initName
    sta startupImageName+1
    lda #<__RAMINIT_SIZE__
    sta imageRemaining
    lda #>__RAMINIT_SIZE__
    sta imageRemaining+1
    lda #<__RAMINIT_LOAD__
    sta ptr2
    lda #>__RAMINIT_LOAD__
    sta ptr2+1
    jsr readStartupImage
    beq @failed

    jsr _get_numbanks
    cpx #0                       ; get_numbanks returns 256 as X=1, A=0.
    bne @usable
    cmp #$40                     ; Allocator uses banks $13 through $3F.
    bcc @failed
@usable:
    jsr loadNumberedBanks
    beq @failed

    lda #<.bank(_b10InitDynamicMemory)
    sta RAM_BANK
    jsr _b10InitDynamicMemory
    jsr _b10InitZeroPage
    pla
    sta RAM_BANK
    plp
    rts
@failed:
    pla
    sta RAM_BANK
    plp
    lda #<failureText
    ldx #>failureText
    jsr _puts
    lda startupImageName
    ldx startupImageName+1
    jsr _puts
    lda #1
    ldx #0
    jmp _exit
.endproc

; Optional renderer and scene assets use a borrowed heap bank (no PRG header).
; The caller owns that mapping and no startup request can be active here.
.export _readOverlayImage
.proc _readOverlayImage
    sta imageRemaining
    stx imageRemaining+1
    jsr popax
    sta ptr2
    stx ptr2+1
    jsr popax
    sta startupImageName
    stx startupImageName+1
    jsr readStartupImage
    ldx #0
    rts
.endproc

; The resident reader also loads .INIT. It may write only the linked overlay
; range and its code stays resident until the overlay has been validated.
readBankImage:
    sta RAM_BANK
    stz ptr2
    lda #$A0
    sta ptr2+1

; Read the named image to ptr2, consuming exactly imageRemaining bytes.
; Banks 1–9 have a PRG header. KERNAL I/O preserves cc65's pointers.
.proc readStartupImage
    lda startupImageName
    sta ptr1
    lda startupImageName+1
    sta ptr1+1
    ldy #$FF
@length:
    iny
    lda (ptr1),y
    bne @length
    tya
    ldx ptr1
    ldy ptr1+1
    jsr SETNAM
    lda #IMAGE_FILE
    ldx #IMAGE_DEVICE
    tay
    jsr SETLFS
    jsr OPEN
    bcc :+
    lda #0
    rts
:
    ldx #IMAGE_FILE
    jsr CHKIN
    bcs @failed
    lda ptr2+1
    cmp #$A0
    bne @startBody
    lda RAM_BANK
    cmp #10
    bcs @startBody
    jsr CHRIN
    tax
    bne @failed
    jsr CHRIN
    cmp #$A0
    bne @failed
@startBody:
    jmp @body
@probe:
    ; HostFS and byte reads signal EOI on the last byte. R49 FAT32 can
    ; signal it on the next block read, which must return no extra data.
    lda #1
    ldx #<imageChunk             ; The image destination may be past its bank.
    ldy #>imageChunk
    clc
    jsr MACPTR
    bcs @failed                 ; CHRIN could signal EOI on an unwanted byte.
    txa
    bne @failed
    tya
    bne @failed
    jsr READST
@ended:
    cmp #STATUS_END
    bne @failed
    lda imageRemaining
    ora imageRemaining+1
    bne @failed
    ; R49 can report EOI alone on a read error. The native DOS error flag
    ; is cleared by a successful OPEN and remains set while it is talking.
    lda R49_CBDOS_FLAGS
    and #CBDOS_TALK_ERROR
    cmp #CBDOS_TALK_ERROR
    beq @failed
    lda #1
    bra @close
@failed:
    lda #0
@close:
    pha
    jsr CLRCHN
    lda #IMAGE_FILE
    clc
    jsr CLOSE
    bcs @closeFailed
    jsr READST
    and #$FF ^ STATUS_END
    bne @closeFailed
    lda R49_CBDOS_FLAGS
    and #CBDOS_ERROR
    bne @closeFailed
    pla
    rts
@closeFailed:
    pla
    lda #0
    rts

@body:
    jsr READST
    bne @ended
    ; READST left A zero, the 512-byte request.
    ldx imageRemaining+1
    beq @short
    dex
    bne @read
    lda #255
    bra @read
@short:
    lda imageRemaining
    beq @probe
@read:
    ldx ptr2
    ldy ptr2+1
    clc
    jsr MACPTR
    bcc @count
    ; This device has no block reads: take one byte.
    jsr CHRIN
    pha
    jsr READST
    and #$FF ^ STATUS_END
    bne @discardByte
    pla
    sta (ptr2)
    ldx #1
    ldy #0
@count:
    txa
    bne :+
    cpy #0
    beq @failed                 ; A zero-length read cannot advance the image.
:
    clc
    adc ptr2
    sta ptr2
    tya
    adc ptr2+1
    sta ptr2+1
    sec                         ; Add the complemented count with carry to subtract it.
    txa
    eor #$FF
    adc imageRemaining
    sta imageRemaining
    tya
    eor #$FF
    adc imageRemaining+1
    sta imageRemaining+1
    bra @body
@discardByte:
    pla
    jmp @failed

.endproc

.segment "RAMINIT"
.proc loadNumberedBanks
    ; Heap slots have the same contract on first use and reuse. The allocator
    ; resets ownership, and each resource initializes its own payload.
    lda #<codeName
    sta startupImageName
    lda #>codeName
    sta startupImageName+1
    ldx #0
@load:
    lda codeBankSizeLow,x
    sta imageRemaining
    lda codeBankSizeHigh,x
    sta imageRemaining+1
    phx
    inx
    txa
    and #15
    ora #'0'
    cmp #'9' + 1
    bcc :+
    adc #6                       ; With carry, ':' through '?' become 'A' through 'F'.
:
    sta codeName+10
    lda #('0' >> 1)
    cpx #16
    rol a
    sta codeName+9
    txa
    jsr readBankImage
    plx
    cmp #0
    beq @done
    inx
    cpx #NUMBERED_BANKS
    bne @load
    lda #1
@done:
    rts
.endproc

codeName: .asciiz "agi.cx16.00"

.segment "RODATA"
failureText: .asciiz "Cannot load required startup image:"
initName: .asciiz "agi.cx16.init"
.macro emitCodeBankSizes emit
    emit __BANKRAM01_SIZE__, __BANKRAM02_SIZE__, __BANKRAM03_SIZE__, __BANKRAM04_SIZE__
    emit __BANKRAM05_SIZE__, __BANKRAM06_SIZE__, __BANKRAM07_SIZE__, __BANKRAM08_SIZE__
    emit __BANKRAM09_SIZE__, __BANKRAM0A_SIZE__, __BANKRAM0B_SIZE__, __BANKRAM0C_SIZE__
    emit __BANKRAM0D_SIZE__, __BANKRAM0E_SIZE__, __BANKRAM0F_SIZE__, __BANKRAM10_SIZE__
    emit __BANKRAM11_SIZE__, __BANKRAM12_SIZE__
.endmacro
codeBankSizeLow:  emitCodeBankSizes .lobytes
codeBankSizeHigh: emitCodeBankSizes .hibytes
.delmacro emitCodeBankSizes

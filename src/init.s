.ifndef INIT_INC
INIT_INC =1
.include "global.s"
.include "codeWindow.s"
.include "debug.s"
.include "irqAsm.s"
.include "graphicsAsm.s"
.include "x16.s"

; Import required C variables
.import _logicEntryAddressesLow
.import _logicEntryAddressesHigh
.import _bInitMemoryMangerInit

.segment "BANKRAM06"
_b6InitInterpreter:
    stz ZP_TMP
    stz ZP_TMP + 1
    stz ZP_PTR_LF 
    stz ZP_PTR_LF + 1
    stz ZP_PTR_LE  
    stz ZP_PTR_LE + 1
    stz ZP_PTR_B1
    stz ZP_PTR_B1 + 1
    stz ZP_PTR_B2 
    stz ZP_PTR_B2 + 1
    stz ZP_PTR_DISP
    stz ZP_PTR_DISP + 1
rts

.segment "CODE"

initFile: .byte "agi.cx16.init"
_loadInitBankAndInitMemory:
lda #$1
ldx #$8
ldy #$2

jsr SETLFS

lda #(_loadInitBankAndInitMemory - initFile)
ldx #<initFile
ldy #>initFile
jsr SETNAM

lda #$0
ldx #<USER_SPACE
ldy #>USER_SPACE
jsr LOAD

jsr _bInitMemoryMangerInit

rts
.segment "CODE"
.export _initLogicTable, _bAInitViews
.pushseg
.segment "BANKRAM05"
.export _b5ResetAllScanStarts
.proc _b5ResetAllScanStarts
    ; 256 nine-byte entries. The caller has mapped LOGIC_BANK.
    lda #<(_logics+1)
    sta ptr1
    lda #>(_logics+1)
    sta ptr1+1
    ldx #0
    ldy #1
@row:
    lda #0
    sta (ptr1)
    sta (ptr1),y
    clc
    lda ptr1
    adc #9
    sta ptr1
    bcc :+
    inc ptr1+1
:
    inx
    bne @row
    rts
.endproc
.popseg
.import _logicFiles

; Enter each bank once. Neither loop calls out while borrowing ptr1.
.proc _initLogicTable
    lda RAM_BANK
    pha
    lda #LOGIC_BANK
    sta RAM_BANK
    ldx #0
@clear:
    .repeat 9, page
        stz _logics + 256 * page,x
        stz _logicFiles + 256 * page,x
    .endrepeat
    inx
    bne @clear

    ; The paired arrays have the same stride and are exactly nine pages apart.
    .assert _logicFiles - _logics = 9 * 256, lderror, "LOGIC table layout"
    lda #<_logics
    sta ptr1
    lda #>_logics
    sta ptr1+1
    ldy #5
@bind:
    lda ptr1
    sta (ptr1),y
    iny
    lda ptr1+1
    clc
    adc #9
    sta (ptr1),y
    dey
    lda ptr1
    adc #9                      ; Bank high byte + 9 always clears carry.
    sta ptr1
    bcc :+
    inc ptr1+1
:
    inx
    bne @bind
    pla
    sta RAM_BANK
    rts
.endproc

.proc _bAInitViews
    ldy RAM_BANK
    lda #LOADED_VIEW_BANK
    sta RAM_BANK
    ldx #0
@clear:
    .repeat 12, page
        stz _loadedViews + 256 * page,x
    .endrepeat
    inx
    bne @clear
    sty RAM_BANK
    rts
.endproc
.endif

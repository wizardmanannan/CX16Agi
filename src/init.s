.ifndef INIT_INC
INIT_INC =1
.include "global.s"
.include "codeWindow.s"
.include "debug.s"
.include "irqAsm.s"
.include "graphicsAsm.s"
.include "x16.inc"

; Import required C variables
.import _logicEntryAddressesLow
.import _logicEntryAddressesHigh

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

.include "load/startup/images.s"
.endif

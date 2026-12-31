; Check if global definitions are included, if not, include them
.ifndef  IRQ_INC
IRQ_INC = 1

.include "global.s"
.include "globalGraphics.s"
.include "spriteIrqHandler.s"
.include "inputIrqHandler.s"

.import _mainLoopCounter
.import _menuDirty

.macro SEND_IRQ_COMMAND command, vSyncToCheck
sei
lda command
sta sendIrqCommand
lda _vSyncCounter
ldx _vSyncCounter + 1
sta vSyncToCheck
REENABLE_INTERRUPTS 
.endmacro

.macro WAIT_FOR_NEXT_IRQ vSyncToCheck
.local @waitForIrq
.local @end

sei
lda vSyncToCheck
ldx vSyncToCheck + 1

@waitForIrq:
REENABLE_INTERRUPTS
wai

sei
cmp _vSyncCounter
bne @end
cpx _vSyncCounter + 1
beq @waitForIrq

@end:
REENABLE_INTERRUPTS
.endmacro

;Handlers
.segment "BANKRAM03"
_b3PaletteAddress: .res 4 ;Should be three bytes, but there is no data type in C for handling 3 byte values
_b3PaletteNumber: .byte $0
_b3TextModeTileByte: .byte TILE_BYTE_2
_b3TextBackground: .byte $0

; X is the number of tile rows visited by handleDisplayText. Count rows
; directly so an exact multiple of 256 tiles never adds an extra page.
b3SetPalette:
SET_VERA_ADDRESS_ABSOLUTE _b3PaletteAddress, #$0, #$2
lda _b3PaletteNumber
asl
asl
asl
asl
@row:
ldy #TILE_LAYER_WIDTH
@loop:
sta VERA_data0
dey
bne @loop
dex
bne @row

rts

;void b3InitLayer1MapBase(byte tileByte)
_b3InitLayer1Mapbase:
tay
SET_VERA_ADDRESS_IMMEDIATE (MAP_BASE + MENU_BAR_WIDTH * 2), #$0, #$1

ldx #< (TILE_LAYER_NO_TILES_EX_MENU - 1)

lda #> (TILE_LAYER_NO_TILES_EX_MENU - 1)
sta ZP_TILE_LAYER_NO_TILES_HIGH

lda #TRANSPARENT_CHAR
@loop:
sta VERA_data0
sty VERA_data0

@loopCheck:
dex ;Low Byte
cpx #$FF
bne @loop

dec ZP_TILE_LAYER_NO_TILES_HIGH
bpl @loop
rts

handleDisplayText:
; display/display.v can contain explicit newlines with word wrap off.
; Count the rows in the final text as we draw it, including any borders.
ldx #1
SET_VERA_ADDRESS_ABSOLUTE _displayTextAddressToCopyTo, #$0, #$2

lda _currentTextBuffer
sta ZP_TMP
lda _currentTextBuffer + 1
sta ZP_TMP + 1

@outerLoop:
ldy #$0
@innerLoop:
lda (ZP_TMP), y
beq @end ; If we get a zero that means a terminator stop

cmp #NEW_LINE
bne @storeToVera
jsr b3DisplayTextNewLine
lda _displayTextAddressToCopyTo + 1
cmp #> (MAP_BASE + TILE_LAYER_HEIGHT * TILE_LAYER_BYTES_PER_ROW)
bcs @end ; The next row would be in sprite VRAM.
inx
bra @incrementInnerLoop ; If it is a new line we shouldn't store it to the VERA

@storeToVera:
sta VERA_data0

@incrementInnerLoop:
iny

@innerLoopCondition:
bne @innerLoop

@incrementOuterLoop:
clc ;Adding 256
lda ZP_TMP + 1; Ignore the lower bit always static. 
adc #$1
sta ZP_TMP + 1
bra @innerLoop
@end:
stz ZP_TMP
stz ZP_TMP + 1

jsr b3SetPalette
rts

b3DisplayTextNewLine: ;Goes to the start of the next line of the VERA but maintains the column number of the first character of the first line
@newLine:
clc
lda #TILE_LAYER_WIDTH * 2
adc _displayTextAddressToCopyTo
sta _displayTextAddressToCopyTo
lda #$0
adc _displayTextAddressToCopyTo + 1
sta _displayTextAddressToCopyTo + 1

SET_VERA_ADDRESS_ABSOLUTE _displayTextAddressToCopyTo, #$0, #$2
rts

_displayTextAddressToCopyTo: .word $0
_displayTextAddressToCopyToHigh: .word $0
_currentTextBuffer: .word $0
.segment "BANKRAM06"
_b6InitIrq:
 ; backup default RAM IRQ vector
   lda IRQVec
   sta default_irq_vector
   lda IRQVec+1
   sta default_irq_vector+1

   ; overwrite RAM IRQ vector with custom handler address
   sei ; disable IRQ while vector is changing
   lda #<custom_irq_handler
   sta IRQVec
   lda #>custom_irq_handler
   sta IRQVec+1
   lda #VSYNC_BIT ; make VERA only generate VSYNC IRQs
   sta VERA_ien
   REENABLE_INTERRUPTS ; enable IRQ now that vector is properly set
rts


ZP_TILE_LAYER_NO_TILES_HIGH = ZP_TMP_2

_b6SetAndWaitForIrqStateAsm:
sta @state
SEND_IRQ_COMMAND @state, @vSyncToCheck
WAIT_FOR_NEXT_IRQ @vSyncToCheck
rts
@state: .byte $0
@vSyncToCheck: .word $0

.segment "CODE"

; A picture update allows the caller's normal IRQ state to remain enabled,
; but restricts those IRQs to sound and timekeeping. The returned token keeps
; nested callers (including a caller already inside an IRQ) from enabling
; interrupts that were disabled on entry.
.export _beginPictureUpdate, _endPictureUpdate, _pictureIrqDepth
_pictureIrqDepth: .word 0

_beginPictureUpdate:
    php
    sei
    pla
    and #$04
    tay
    inc _pictureIrqDepth
    bne @restore
    inc _pictureIrqDepth + 1
@restore:
    tya
    bne @done
    cli
@done:
    rts

; A = the I-bit token returned by beginPictureUpdate (cc65 byte fastcall).
_endPictureUpdate:
    tax
    sei
    lda _pictureIrqDepth
    ora _pictureIrqDepth + 1
    beq @restore
    lda _pictureIrqDepth
    bne @decrementLow
    dec _pictureIrqDepth + 1
@decrementLow:
    dec _pictureIrqDepth
@restore:
    txa
    and #$04
    bne @done
    cli
@done:
    rts


.macro CALL_CLEAR
lda #GRAPHICS_BANK
sta RAM_BANK
jsr _b6Clear
.endmacro

IRQ_CMD_DONTCHANGE = 0
IRQ_CMD_BLACKSCREEN = 1
IRQ_CMD_TEXT_ONLY = 2
IRQ_CMD_NORMAL = 3
IRQ_CMD_DISPLAY_TEXT = 4
IRQ_CMD_L0_L1_ONLY = 5
IRQ_CMD_CLEAR = 6
IRQ_CMD_GRAPHICS = 7
SHOW_OBJ = 8
CLEAR_OBJ = 9
SET_BACKGROUND = 10
HIGHLIGHT_INVENTORY_ROW = 11


LAYER_0_1_SPRITES_ENABLE = $71
LAYER_0_1_SPRITES_DISABLE = $1
LAYER_0_1_ENABLE_SPRITES_SPRITES_DISABLE = $19
LAYER_0_SPRITES_DISABLE_1_ENABLE = $21

;0 Don't Change
;1 Blank Screen
;2 Text Only
;3 Return To Normal Display (Both layers enabled)
;4 Display Text (A command to display text, the text to display is stored in the buffer pointed to by _currentTextBuffer)

sendIrqCommand: .byte $0

;As above except it will never change to 0
currentIrqState: .byte $0
.export _lastMainLoopCounter
_lastMainLoopCounter:
lastMainLoopCounter: .byte $FF
_vSyncCounter: .word $0
debugVSyncCounter: .word $0

custom_irq_handler: ;For some reason the jmpTableBank seems disused and we are trampoling: TODO FIX as this wastes cycles 
lda RAM_BANK
sta @previousRamBank 

lda _pictureIrqDepth
ora _pictureIrqDepth + 1
beq @normalIrq
lda VERA_isr
and #VSYNC_BIT
bne @hasPictureVsync
jmp @pictureReturn
@hasPictureVsync:
jmp @pictureVsync

@normalIrq:
; continue to default IRQ handler
lda VERA_isr
and #VSYNC_BIT
bne @callSoundHandler
jmp @defaultIqr

@callSoundHandler:
; Apply display movement before the expensive handlers, during blanking.
; Self-modifying count in writable resident RAM (cacheless W65C02).
; Foreground STA and IRQ DEC publish one byte atomically; skip idle calls.
@shakeCountLoad:
lda #0
beq @handleSound
jsr handleScreenShake
@handleSound:
lda #SOUND_BANK
sta RAM_BANK
jsr bBSoundHandler

@handleDisplayInputLine:
lda #PARSER_BANK
sta RAM_BANK
jsr b7HandleInputLine

@handleMenuBar:
lda _menuDirty
beq @handleStatusBar

lda #MENU_BANK
sta RAM_BANK 

jsr bADisplayMenu

@handleStatusBar:
lda #STATUSBAR_BANK
sta RAM_BANK
jsr b10DisplayStatusBar

@checkMainLoopCounter:
lda _mainLoopCounter
cmp lastMainLoopCounter
beq @sendIrqCommand
sta lastMainLoopCounter

@handleSpriteUpdates:
lda #SPRITE_UPDATES_BANK
sta RAM_BANK
jsr bEHandleSpriteUpdates

@sendIrqCommand:
lda sendIrqCommand
tax

lda @jmpTableBank, x
sta RAM_BANK
txa
clc
asl
tax
jmp (@jmpTableIrq,x)


@displayText:
jsr handleDisplayText
jmp @resetSetIrqState

@blankScreen:
lda #LAYER_0_1_SPRITES_DISABLE
sta VERA_dc_video
lda #IRQ_CMD_BLACKSCREEN
sta currentIrqState
jmp @resetSetIrqState

@normal:
lda #LAYER_0_1_SPRITES_ENABLE
sta VERA_dc_video
lda #IRQ_CMD_NORMAL
sta currentIrqState

lda #DISPLAY_SCALE_GRAPHICS
sta VERA_dc_hscale
sta VERA_dc_vscale

lda sendIrqCommand
cmp #IRQ_CMD_NORMAL
bne @normalLdaTileByte
jmp @resetSetIrqState

@normalLdaTileByte:
lda #TILE_BYTE_2
TRAMPOLINE #TEXT_BANK, _b3InitLayer1Mapbase
TRAMPOLINE #GRAPHICS_BANK, _b6InitInput

bra @resetSetIrqState

@textOnly:
lda #LAYER_0_SPRITES_DISABLE_1_ENABLE
sta VERA_dc_video

; lda #$FF
; sta VERA_L1_vscroll_h

lda #DISPLAY_SCALE_TEXT_H
sta VERA_dc_hscale
lda #DISPLAY_SCALE_TEXT_V
sta VERA_dc_vscale


lda _b3TextModeTileByte
jsr _b3InitLayer1Mapbase
lda #TILE_BYTE_2
sta _b3TextModeTileByte
bra @resetSetIrqState

@l12Only:
lda #LAYER_0_1_ENABLE_SPRITES_SPRITES_DISABLE
sta VERA_dc_video
lda #IRQ_CMD_L0_L1_ONLY
sta currentIrqState
bra @resetSetIrqState

@clear:
CALL_CLEAR
bra @resetSetIrqState

@showObj:
TRAMPOLINE #SHOW_OBJ_BANK, b11ShowObjIrqHandler
bra @resetSetIrqState

@clearObj:
TRAMPOLINE #SHOW_OBJ_BANK, b11ClearObjIrqHandler
bra @resetSetIrqState

@setBackground:
jsr _b6SetBackgroundColor
bra @resetSetIrqState

@highlightInventoryRow:
jsr bDHighlightInventoryRow

@resetSetIrqState:
lda #IRQ_CMD_DONTCHANGE
sta sendIrqCommand

@vSyncCounter:
inc _vSyncCounter
bne @handleTimer
inc _vSyncCounter + 1

@handleTimer:
lda #TIMER_BANK
sta RAM_BANK
jsr b6TimerTick

@resetLatches:
lda #(VSYNC_BIT)
sta VERA_isr ; reset latches

@defaultIqr:
lda @previousRamBank
sta RAM_BANK
jmp (default_irq_vector)
; RTI will happen after jump

@pictureVsync:
; FX cache reads can have accumulator side effects. Leave all cache bytes,
; cache indices and multiplier state untouched: turn FX off around PSG I/O.
lda VERA_ctrl
sta @pictureControl
lda #4
sta VERA_ctrl
lda VERA_fx_ctrl
sta @pictureFx
stz VERA_fx_ctrl

stz VERA_ctrl
lda VERA_addr_low
sta @pictureAddress0
lda VERA_addr_high
sta @pictureAddress0 + 1
lda VERA_addr_bank
sta @pictureAddress0 + 2
lda #1
sta VERA_ctrl
lda VERA_addr_low
sta @pictureAddress1
lda VERA_addr_high
sta @pictureAddress1 + 1
lda VERA_addr_bank
sta @pictureAddress1 + 2

lda #SOUND_BANK
sta RAM_BANK
jsr bBSoundHandler
inc _vSyncCounter
bne @pictureTimer
inc _vSyncCounter + 1
@pictureTimer:
lda #TIMER_BANK
sta RAM_BANK
jsr b6TimerTick

stz VERA_ctrl
lda @pictureAddress0
sta VERA_addr_low
lda @pictureAddress0 + 1
sta VERA_addr_high
lda @pictureAddress0 + 2
sta VERA_addr_bank
lda #1
sta VERA_ctrl
lda @pictureAddress1
sta VERA_addr_low
lda @pictureAddress1 + 1
sta VERA_addr_high
lda @pictureAddress1 + 2
sta VERA_addr_bank
lda #4
sta VERA_ctrl
lda @pictureFx
sta VERA_fx_ctrl
lda @pictureControl
sta VERA_ctrl

lda #VSYNC_BIT
sta VERA_isr

@pictureReturn:
; The r49 ROM dispatcher already built the CBM A/X/Y IRQ frame. Its normal
; handler also scans the mouse/cursor and uses shared graphics temporaries,
; so defer that handler together with our graphics work until the guard ends.
; The engine enables only VERA VSYNC; a non-VSYNC entry does no picture I/O.
lda @previousRamBank
sta RAM_BANK
ply
plx
pla
rti

@jmpTableIrq: ;In order of IRQ_CMDS
.addr @vSyncCounter
.addr @blankScreen
.addr @textOnly
.addr @normal
.addr @displayText
.addr @l12Only
.addr @clear
.addr @normal ;Graphics command goes to the same place as normal, it just clears while normal does not
.addr @showObj
.addr @clearObj
.addr @setBackground
.addr @highlightInventoryRow


@jmpTableBank: .byte $0, $0, TEXT_BANK, $0, TEXT_BANK, $0,$0,$0,$0,$0,GRAPHICS_BANK,OBJECT_BANK ;In order of IRQ_CMDS
@previousRamBank: .byte $0
@pictureControl: .byte 0
@pictureFx: .byte 0
@pictureAddress0: .res 3
@pictureAddress1: .res 3

; Global aliases end ca65's cheap-local scope, so define this after the handler.
shakeCount = @shakeCountLoad + 1
.assert shakeCount < $9F00, lderror, "Shake operand must stay in resident RAM"

.endif ; IRQ_INC

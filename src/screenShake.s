.ifndef SHAKE_SCREEN_INC
SHAKE_SCREEN_INC = 1
; L0 is a bitmap and sprites have no layer scroll. Move the composed display
; instead: +8/+4 AGI pixels at DISPLAY_SCALE_GRAPHICS=64, without copying VRAM.
; Eight alternating phases per repeat, four VSYNCs per phase (AGI timing).
.assert DISPLAY_SCALE_GRAPHICS = 64, error, "Shake displacement requires 2x display scaling"
.segment "BANKRAM04"
shakeFrames: .res 1 ; written before first read; linker-owned, not IRQ scratch

b4ShakePhases: .byte 0
b4ShakeWindow: .res 4
b4ShakeShiftedWindow: .res 4
b4ShakeBorder: .byte 0

; Called only by the VSYNC count gate, with a nonzero shakeCount.
b4HandleScreenShake:
lda b4ShakePhases
beq @prepare
dec shakeFrames
beq @prepare
rts ; held frames do not touch VERA
@prepare:
lda VERA_ctrl
pha
and #1
sta VERA_ctrl ; DCSEL=0, retain ADDRSEL
lda b4ShakePhases
bne @tick

lda VERA_dc_border
sta b4ShakeBorder
stz VERA_dc_border ; exposed edges must be black
lda VERA_ctrl
ora #2
sta VERA_ctrl ; DCSEL=1
; Fixed four-byte transfers: ca65 unrolls these, avoiding indexed/loop costs.
.repeat 4, offset
lda VERA_dc_hstart+3-offset
sta b4ShakeWindow+3-offset
sta b4ShakeShiftedWindow+3-offset
.endrepeat

; Keep each axis unchanged if shifting its stop would wrap a byte.
.repeat 2, axis
lda b4ShakeWindow+3-axis*2
clc
adc #4
bcs :+
sta b4ShakeShiftedWindow+3-axis*2
lda b4ShakeWindow+2-axis*2
; Successful stop addition cleared C; STA/LDA preserve it.
adc #4
sta b4ShakeShiftedWindow+2-axis*2
:
.endrepeat
lda #8
sta b4ShakePhases
bra @shifted

@tick:
dec b4ShakePhases
bne @phase
dec b4ShakeCount
beq @finish
lda #8
sta b4ShakePhases
@phase:
lda VERA_ctrl
ora #2
sta VERA_ctrl
lda b4ShakePhases
lsr ; phase parity in carry, no mask byte needed
bcs @original
@shifted:
.repeat 4, offset
lda b4ShakeShiftedWindow+3-offset
sta VERA_dc_hstart+3-offset
.endrepeat
bra @hold
@original:
.repeat 4, offset
lda b4ShakeWindow+3-offset
sta VERA_dc_hstart+3-offset
.endrepeat
@hold:
lda #4
sta shakeFrames
@end:
pla
sta VERA_ctrl
rts
@finish:
; The last phase already restored the window. Restore the border too.
lda b4ShakeBorder
sta VERA_dc_border
bra @end

b4ShakeCount: .byte $0

b4ShakeScreen:
jsr _loadAndIncWinCode
sta b4ShakeCount
tax ; set operand flags; dispatch overwrites X before using it
beq @return

; Logic can draw an overlay (e.g. ZAP) and erase it again after the shake,
; all before the normal end-of-cycle sprite update. Render it once now.
JSRFAR b9RedrawObjects, VIEW_TAB_BANK
lda b4ShakeCount
; Publish the completed sprite batch and start the shake on the same VSYNC.
sei
inc _mainLoopCounter
sta b4ShakeCount
bra @sleep

; Interpreter stays blocked, but sound, input and VSYNC IRQs keep running.
@wait:
sei
lda b4ShakeCount
beq @done
@sleep:
; WAI wakes even with IRQ masked; CLI then services the pending IRQ.
; This avoids missing completion between checking the count and sleeping.
wai
cli
bra @wait
@done:
cli
@return:
jmp mainLoop
.endif
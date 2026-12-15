.setcpu "65C02"
.include "x16.s"

.export _b6VeraShowResourceFailure, _b6VeraPollResourceFailureQuit
.import _b6LoadingScreenFail
.import _b6VeraPrepareTextLayer, _b6VeraResetTextMap
.import _b6VeraWriteFailureLine, _b6VeraRevealResourceFailure
.import _charSetInited, _b3InitCharset, _trampoline
.importzp ptr4, tmp4

.segment "CODE"

; The public entry receives the status in A and can be called from any bank.
.proc _b6VeraShowResourceFailure
    ldx RAM_BANK
    phx
    ldx #$01
    stx RAM_BANK
    jsr buildResourceFailure
    plx
    stx RAM_BANK
    rts
.endproc

.segment "BANKRAM01"

; A = resource load status. The caller maps bank 1.
.proc buildResourceFailure
    pha
    jsr _b6LoadingScreenFail
    php
    sei
    stz VERA_ctrl
    lda #$01
    sta VERA_dc_video
    plp
    ; Fail has stopped frame dispatch. Only text will be enabled, so
    ; neither the released effect nor its sprite needs a final update.
    lda _charSetInited
    bne palette
    lda #$03
    sta tmp4
    lda #<_b3InitCharset
    sta ptr4
    lda #>_b3InitCharset
    sta ptr4+1
    jsr _trampoline
palette:
    php
    sei
    stz VERA_ctrl
    lda #$02                    ; Palette entry 129, white, followed by black.
    sta VERA_addr_low
    lda #$fb
    sta VERA_addr_high
    lda #$11
    sta VERA_addr_bank
    lda #$ff
    sta VERA_data0
    lda #$0f
    sta VERA_data0
    stz VERA_data0
    stz VERA_data0
    plp
    jsr _b6VeraPrepareTextLayer
    jsr _b6VeraResetTextMap

    lda #<heading
    ldx #>heading
    ldy #12
    jsr _b6VeraWriteFailureLine

    plx
    cpx #reasonOffsetsEnd-reasonOffsets
    bcc knownStatus
    ldx #0
knownStatus:
    lda reasonOffsets,x
    clc
    adc #<reasons
    ldx #>reasons
    bcc reasonReady
    inx
reasonReady:
    ldy #14
    jsr _b6VeraWriteFailureLine

    lda #<prompt
    ldx #>prompt
    ldy #17
    jsr _b6VeraWriteFailureLine
    jmp _b6VeraRevealResourceFailure
.endproc

; B6ResourceLoadStatus in load/resources.h, including OK's fallback.
reasonOffsets:
    .byte unknown-reasons, missingDirectory-reasons, invalidDirectory-reasons
    .byte unsupportedFormat-reasons, missingResource-reasons, missingVolume-reasons
    .byte invalidResource-reasons, readError-reasons, memory-reasons, memory-reasons
reasonOffsetsEnd:

reasons:
unknown:           .asciiz "UNKNOWN GAME DATA ERROR"
missingDirectory:  .asciiz "GAME DIRECTORY MISSING"
invalidDirectory:  .asciiz "GAME DIRECTORY INVALID"
unsupportedFormat: .asciiz "GAME FORMAT NOT SUPPORTED"
missingResource:   .asciiz "GAME RESOURCE MISSING"
missingVolume:     .asciiz "GAME VOLUME MISSING"
invalidResource:   .asciiz "GAME RESOURCE INVALID"
readError:         .asciiz "GAME DATA READ ERROR"
memory:            .asciiz "NOT ENOUGH MEMORY"
.assert * - reasons <= 256, error, "Failure reasons exceed byte offsets"
heading:           .asciiz "FATAL GAME DATA ERROR"
prompt:            .asciiz "PRESS ESC TO QUIT"

.segment "CODE"

.proc _b6VeraPollResourceFailureQuit
nextKey:
    jsr GETIN
    cmp #0
    beq done
    cmp #$1b
    bne nextKey
drain:
    jsr GETIN
    cmp #0
    bne drain
    inc a
done:
    ldx #0
    rts
.endproc

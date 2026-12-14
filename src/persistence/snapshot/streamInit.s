.segment "CODE"

; Fastcall A/X points to a resident SaveStream. The buffer size is stacked.
; Initialize every field, including file, position and flags on stack reuse.
.macro storeStreamBytes count
    .repeat count
        sta (ptr1),y
        dey
    .endrepeat
.endmacro

.macro storeStreamWord value
    lda #>(value)
    storeStreamBytes 1
    lda #<(value)
    storeStreamBytes 1
.endmacro

_b6InitSnapshotWriter:
    sta ptr1
    stx ptr1+1
    ldx _b6Hund
    ldy #30
    lda #0
    storeStreamBytes 1
    lda timerPhaseToHundredths,x
    storeStreamBytes 1
    ldx #1                      ; Writing.
    bra initSnapshotFields

_b6InitSnapshotReader:
    sta ptr1
    stx ptr1+1
    ldy #30
    lda #0
    storeStreamBytes 2          ; Readers start with a zero timer.
    tax                         ; Reading.
initSnapshotFields:
    lda #0
    storeStreamBytes 5          ; Room, operation count, and playback flags.
    txa
    storeStreamBytes 1          ; Writing.
    lsr a                       ; Writing is 0 or 1.
    storeStreamBytes 2          ; Picture.
    dec a
    storeStreamBytes 2          ; Checksum seed.
    inc a
    storeStreamBytes 2          ; Position.
    ldy #1
    lda (c_sp),y
    ldy #16
    storeStreamBytes 1
    lda (c_sp)
    storeStreamBytes 1          ; Buffer size.
    storeStreamWord FIRST_SIZE + SECOND_SIZE
    storeStreamWord FIRST_SIZE
    lda #THIRD_BANK
    storeStreamBytes 1
    storeStreamWord _saveSnapshot3
    lda #SECOND_BANK
    storeStreamBytes 1
    storeStreamWord _saveSnapshot2
    lda #FIRST_BANK
    storeStreamBytes 1
    storeStreamWord _saveSnapshot
    lda #0
    sta (ptr1),y                ; Null FILE pointer.
    sta (ptr1)
    jmp incsp2

snapshotLayout:
    .word 0                     ; FILE pointer.
    .addr _saveSnapshot
    .byte FIRST_BANK
    .addr _saveSnapshot2
    .byte SECOND_BANK
    .addr _saveSnapshot3
    .byte THIRD_BANK
    .word FIRST_SIZE, FIRST_SIZE + SECOND_SIZE

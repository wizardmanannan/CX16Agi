; RGB444 interpolation. The first eight steps reach 8/15 brightness,
; then four brighter steps complete the reveal. Row zero is black.
rampLevels:
.repeat 12, frame
    .repeat 16, level
        .if frame <= 8
            .byte (level * frame + 7) / 15
        .else
            .byte (level * (2*frame-8) + 7) / 15
        .endif
    .endrepeat
.endrepeat
priorGrade: .res 32
blend: .byte 0
source: .byte 0
; Four equal intervals. Average red, green and blue independently by
; dropping the low bit of each XOR nibble before shifting. No carry leaks.
crossfade:
    ldx fade
@color:
    lda priorGrade,y
    cmp targetGrade,y
    beq @write             ; both endpoints already agree
    cpx #10
    bcs @write
    sta source
    lda targetGrade,y
    jsr midpointColor
    cpx #7
    bcs @quarter
    cpx #4
    bcs @write
    sta source
    lda targetGrade,y
@quarter:
    jsr midpointColor
@write:
    emit
    iny
    cpy #32
    bne @color
    rts
midpointColor:
    pha
    eor source
    and #$EE
    lsr
    sta halfDifference
    pla
    and source
    clc
    adc halfDifference
    rts
halfDifference: .byte 0
rampRow: .byte 0
lead: .byte 0
scale:
    ora rampRow
    tax
    lda rampLevels,x
    rts

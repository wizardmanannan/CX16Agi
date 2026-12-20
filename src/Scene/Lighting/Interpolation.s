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
; Mutually exclusive with ramp scaling and the subsequent actor pass.
source = ptr1
halfDifference = ptr1+1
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
rampRow = ptr1
lead: .byte 0
.macro scale
    ora rampRow
    tax
    lda rampLevels,x
.endmacro

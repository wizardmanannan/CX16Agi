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
rampRow: .byte 0
lead: .byte 0
scale:
    ora rampRow
    tax
    lda rampLevels,x
    rts

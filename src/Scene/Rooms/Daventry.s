; KQ1 scripts draw the corresponding picture on room entry. The top
; three bits are a 32-byte palette offset, the bottom five the effect.
; Zero leaves an unrecognized picture on the adaptive path.
daventry:
.repeat 81, pic
    .if (pic = 1) || (pic = 2)
        .byte 1*32 + 4 ; moat
    .elseif (pic = 3) || (pic = 14) || (pic = 24) || (pic = 30) || (pic = 34) || (pic = 38)
        .byte 2*32 + 3 ; woodland
    .elseif (pic = 4) || (pic = 5) || (pic = 7) || (pic = 8) || (pic = 17) || (pic = 18) || (pic = 20) || (pic = 23) || (pic = 26) || (pic = 32) || (pic = 33) || (pic = 42) || (pic = 43)
        .byte 3*32 + 4 ; water
    .elseif (pic = 50) || (pic = 66) || (pic = 67) || (pic = 68) || (pic = 69) || (pic = 74)
        .byte 4*32 + 1 ; caverns
    .elseif (pic = 54) || (pic = 55)
        .byte 5*32 + 1 ; lamplit halls
    .elseif (pic = 56) || (pic = 57) || (pic = 60) || (pic = 61) || (pic = 64) || (pic = 80)
        .byte 6*32 + 9 ; clouds
    .elseif pic = 12
        .byte 7*32 + 9 ; well
    .elseif pic = 51
        .byte 4*32 + 2 ; dragon cave
    .else
        .byte 0
    .endif
.endrepeat
daventryCount = * - daventry

; Preserve the warm meadow accents of the KQ1 game palette.
daventryGrades:
    .word $000,$137,$193,$09A,$C12,$919,$A62,$CCB,$655,$5AF,$9E4,$6FF,$F76,$F7D,$FE5,$FFF
    .word $000,$126,$183,$098,$B12,$919,$962,$BCA,$555,$69F,$AE4,$7FF,$F76,$F7D,$FE5,$FFF
    .word $000,$138,$194,$0AB,$C12,$919,$A62,$BCD,$555,$49F,$8E5,$7FF,$F76,$E7D,$FE5,$FFF
    .word $000,$116,$074,$079,$B11,$819,$A61,$99B,$545,$46D,$7C5,$6DE,$F75,$E7D,$FD5,$FFF
    .word $000,$227,$183,$189,$B12,$918,$B72,$DCB,$655,$78E,$AD4,$8EF,$F86,$F7D,$FE5,$FFF
    .word $000,$249,$195,$1AB,$C12,$929,$A63,$BBC,$666,$7AF,$AE6,$8FF,$F87,$F8E,$FE6,$FFF
    .word $000,$137,$184,$09A,$C12,$919,$A62,$CCB,$655,$6AF,$8D5,$6FF,$F76,$F7D,$FE5,$FFF
.assert * - daventryGrades = 7*32, error, "KQ1 palette stride"

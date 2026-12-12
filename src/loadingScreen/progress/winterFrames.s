; VERA 4bpp. One hex digit per pixel, left to right. Zero is transparent.
.export winterFrames
winterFrames:
    ; Snowball, small
    .dbyt $0000, $0000, $0000, $0000
    .dbyt $0000, $0000, $0000, $0000
    .dbyt $0000, $0000, $0000, $0000
    .dbyt $0000, $0000, $0000, $0000
    .dbyt $0000, $0000, $0000, $0000
    .dbyt $0000, $0088, $8800, $0000
    .dbyt $0000, $088B, $B880, $0000
    .dbyt $0000, $08BF, $FB80, $0000
    .dbyt $0000, $08BF, $F980, $0000
    .dbyt $0000, $088B, $9880, $0000
    .dbyt $0000, $0088, $8800, $0000
    .dbyt $0000, $0000, $0000, $0000
    .dbyt $0000, $0000, $0000, $0000
    .dbyt $0000, $0000, $0000, $0000
    .dbyt $0000, $0000, $0000, $0000
    .dbyt $0000, $0000, $0000, $0000
    ; Snowball, medium
    .dbyt $0000, $0000, $0000, $0000
    .dbyt $0000, $0000, $0000, $0000
    .dbyt $0000, $0000, $0000, $0000
    .dbyt $0000, $0888, $8880, $0000
    .dbyt $0000, $8BBB, $BBB8, $0000
    .dbyt $0008, $BBFF, $FFBB, $8000
    .dbyt $0008, $BFFF, $FFFB, $8000
    .dbyt $0008, $BFFF, $FFFB, $8000
    .dbyt $0008, $BFFF, $FFBB, $8000
    .dbyt $0008, $BFFF, $F99B, $8000
    .dbyt $0008, $BBFF, $B99B, $8000
    .dbyt $0000, $8BBB, $BBB8, $0000
    .dbyt $0000, $0888, $8880, $0000
    .dbyt $0000, $0000, $0000, $0000
    .dbyt $0000, $0000, $0000, $0000
    .dbyt $0000, $0000, $0000, $0000
    ; Snowball, large
    .dbyt $0000, $0888, $8880, $0000
    .dbyt $0008, $8BBB, $BBB8, $8000
    .dbyt $0088, $BBFF, $FFBB, $8800
    .dbyt $088B, $FFFF, $FFFF, $B880
    .dbyt $08BF, $FFFF, $FFFF, $FB80
    .dbyt $8BBF, $FFFF, $FFFF, $FBB8
    .dbyt $8BFF, $FFFF, $FFFF, $FBB8
    .dbyt $8BFF, $FFFF, $FFFF, $BBB8
    .dbyt $8BFF, $FFFF, $FFFB, $BBB8
    .dbyt $8BFF, $FFFF, $FF99, $BBB8
    .dbyt $8BBF, $FFFF, $F999, $9BB8
    .dbyt $08BF, $FFFF, $B999, $9B80
    .dbyt $088B, $FFFB, $BB99, $B880
    .dbyt $0088, $BBBB, $BBBB, $8800
    .dbyt $0008, $8BBB, $BBB8, $8000
    .dbyt $0000, $0888, $8880, $0000
    ; Bell at rest
    .dbyt $0000, $0006, $6000, $0000
    .dbyt $0000, $444E, $E444, $0000
    .dbyt $0000, $4C44, $44C4, $0000
    .dbyt $0000, $444E, $E444, $0000
    .dbyt $0000, $006E, $E600, $0000
    .dbyt $0000, $06EF, $FE60, $0000
    .dbyt $0000, $6EFE, $EE66, $0000
    .dbyt $0000, $6EFE, $EE66, $0000
    .dbyt $0000, $6EFE, $EE66, $0000
    .dbyt $0006, $EFEE, $EEE6, $6000
    .dbyt $006E, $FEEE, $EEEE, $6600
    .dbyt $0066, $6666, $6666, $6600
    .dbyt $06EF, $FEEE, $EEEE, $E660
    .dbyt $0666, $6666, $6666, $6660
    .dbyt $0000, $000E, $E000, $0000
    .dbyt $0000, $0006, $6000, $0000
    ; Bell at the end of its swing
    .dbyt $0000, $0066, $0000, $0000
    .dbyt $0000, $44EE, $0044, $0000
    .dbyt $0000, $4C44, $444C, $0000
    .dbyt $0000, $4446, $6440, $0000
    .dbyt $0000, $006E, $EE60, $0000
    .dbyt $0000, $06EF, $EEE6, $0000
    .dbyt $0000, $06EF, $EEEE, $6660
    .dbyt $0000, $06EF, $EE66, $6E60
    .dbyt $0000, $006E, $666E, $E660
    .dbyt $0000, $0066, $6EE6, $6000
    .dbyt $0000, $0666, $EE66, $0000
    .dbyt $0000, $66EF, $E660, $E600
    .dbyt $0000, $6EF6, $6000, $6600
    .dbyt $0000, $0666, $0000, $0000
    .dbyt $0000, $0000, $0000, $0000
    .dbyt $0000, $0000, $0000, $0000
.assert * - winterFrames = 5 * 128, error, "Winter marker frame size"

; cc65 stack frame at each LZW helper entry. The reader occupies its first eight bytes.
LZW_READER = 0
LZW_READ_FN = LZW_READER
LZW_READ_CONTEXT = 2
LZW_INPUT_LEFT = 4
LZW_REMAINING_BITS = 6
LZW_BIT_COUNT = 7
LZW_CODE = 8
LZW_WIDTH = 10
LZW_OLD = 11
LZW_NEXT = 13
LZW_FIRST = 15
LZW_EXTRA = 16
LZW_LENGTH = 17
LZW_PREFIX = 19
LZW_PREFIX_BANK = 21
LZW_SCRATCH = 22
LZW_SCRATCH_BANK = 24
LZW_NO_MEMORY = 25
LZW_OUTPUT_LEFT = 27
LZW_WRITE_CONTEXT = 29
LZW_WRITE_FN = 31
LZW_INPUT_ARGS = 33               ; input size, read context, read function
LZW_VALUE = LZW_INPUT_ARGS        ; reuse the original input size for the callback byte
LZW_FRAME_SIZE = 39

LZW_FIRST_ENTRY = 258
LZW_LIMIT = 4096
LZW_ENTRIES = LZW_LIMIT - LZW_FIRST_ENTRY

.macro loadWord offset
    ldy #offset+1
    lda (c_sp),y
    tax
    dey
    lda (c_sp),y
.endmacro

.macro storeWord offset
    ldy #offset
    sta (c_sp),y
    iny
    txa
    sta (c_sp),y
.endmacro

.macro frameAddress offset
    lda c_sp
    clc
    adc #offset
    ldx c_sp+1
    bcc :+
    inx
:
.endmacro

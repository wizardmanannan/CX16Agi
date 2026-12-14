.segment "CODE"
.export _b6ReadSaveObjectRooms

; A = count, C stack = stream. The packed rooms live on the C stack
; until the bulk transfer returns.
.proc _b6WriteSaveObjectRooms
    tax
    bne writeRooms
empty:
    lda #1
    ldx #0
    jmp incsp2
writeRooms:
    phx
    tay
    jsr subysp
    jsr firstRoom
room:
    lda (ptr2)
    sta (c_sp),y
    iny
    clc
    lda ptr2
    adc #5
    sta ptr2
    bcc next
    inc ptr2+1
next:
    dex
    bne room
    lda #0                      ; copyRead
    jsr transferRooms
    bra releaseRooms
.endproc

.proc _b6ReadSaveObjectRooms
    tay
    beq _b6WriteSaveObjectRooms::empty
    phy
    jsr ldax0sp
    sta ptr1
    stx ptr1+1
    ldy #24                     ; SaveStream.apply (layout checked in C).
    lda (ptr1),y
    tax
    ply
    phy
    jsr subysp
    txa
    pha
    jsr transferRooms
    cmp #0
    beq failed
    pla
    beq done
    ; Only apply scatters the complete packed run into the room fields.
    ply
    phy
    tya
    tax
    jsr firstRoom
room:
    lda (c_sp),y
    sta (ptr2)
    iny
    clc
    lda ptr2
    adc #5
    sta ptr2
    bcc next
    inc ptr2+1
next:
    dex
    bne room
done:
    lda #1
    bra releaseRooms
failed:
    plx                         ; Discard SaveStream.apply while retaining A.
.endproc

releaseRooms:
    ply
    jsr addysp
    ldx #0
    jmp incsp2

firstRoom:
    lda #<_bDObjects
    sta ptr2
    lda #>_bDObjects
    sta ptr2+1
    ldy #0
    rts

; Y = packed length, A = copyRead. The caller owns the packed buffer.
.proc transferRooms
    pha
    phy
    tya                         ; Packed length is also the stream argument offset.
    jsr leaa0sp
    jsr pushw                   ; stream
    lda #2
    jsr leaa0sp
    jsr pushax                  ; rooms
    ply
    tya
    jsr pusha0                  ; length
    jsr pushc0                  ; bank
    jsr pushc0                  ; banked
    lda #<_b6TransferSaveData
    sta ptr4
    lda #>_b6TransferSaveData
    sta ptr4+1
    lda #$0c
    sta tmp4
    pla
    jmp _trampoline
.endproc

; The loading pictures: the text map, the block tiles and the picture decoder.

.segment "DATA"
WINTER = 3
.import winterFrames
; For a seasonal build use make -B ASFLAGS="--asm-define WINTER_LOADING".
.ifdef WINTER_LOADING
loadingPicture: .byte WINTER
.else
loadingPicture: .byte $FF    ; Negative until the first draw picks one.
.endif

.segment "CODE"
.proc _b6VeraResetTextMap
    ldx #$DA
@page:
    ; Reacquire the FX cache and port after each IRQ window.
    php
    sei
    lda #12                  ; DCSEL 6: two identical tile/attribute pairs.
    sta VERA_ctrl
    lda #$80
    ldy #$10
    sta VERA_fx_cache_l
    sty VERA_fx_cache_m
    sta VERA_fx_cache_h
    sty VERA_fx_cache_u
    lda #4                   ; DCSEL 2: enable four-byte cache writes.
    sta VERA_ctrl
    stz VERA_fx_mult
    lda #$40
    sta VERA_fx_ctrl
    stz VERA_addr_low
    stx VERA_addr_high
    lda #$30                 ; Port 0 advances four bytes per write.
    sta VERA_addr_bank
@burst:
    .repeat 4                ; Y holds 16: 16 * 4 writes fill one page.
    stz VERA_data0
    .endrepeat
    dey
    bne @burst
    stz VERA_fx_ctrl
    stz VERA_ctrl
    lda #$10
    sta VERA_addr_bank       ; Return the port to ordinary byte writes before IRQs.
    plp
    inx
    cpx #$EA
    bne @page
    rts
.endproc

; A = the session's picture: picked at random on first use, then kept.
chooseLoadingPicture:
    lda loadingPicture
    bpl loadingPictureChosen
    jsr ENTROPY_GET
.export chooseLoadingPictureForByte
chooseLoadingPictureForByte:
    ldx _b6LoadingScreenPictureCount
@pick:
    dex                      ; Picture zero's range starts at zero.
    cmp _b6LoadingPictureFirst,x
    bcc @pick
    stx loadingPicture
    txa
loadingPictureChosen:
    rts

; One draw uploads the tiles with the marker sprite, picks the session's
; picture on first use, then decodes it. A row is tokens for 40 cells; a token
; is n * 4 + kind:
;   0 literal: n cells follow
;   1 run:     one cell follows, painted n times
;   2 above:   n cells repeat the row above, read back through VERA port 1
; tools/LoadingScreen/scenes.c writes the streams and proves them decodable.
; The decoder lives beside the pictures it reads, in bank 3F.
_b6VeraUploadLoadingArtwork:
    lda RAM_BANK
    pha
    lda #$3F
    sta RAM_BANK
    jsr uploadLoadingArtwork
    pla
    sta RAM_BANK
    rts

.segment "BANKRAM3F"
.proc uploadLoadingArtwork

    php
    sei
    jsr generateLoadingTiles
@marker:                     ; The marker sprite follows at $CC80.
    lda _b6LoadingScreenMarker-16,x
    sta $9F23
    inx
    cpx #16+64
    bne @marker
    jsr generateBarEdges
    ; The four hint tiles follow the seven partial bar tiles at $CCF8.
    ldx #0
@hint:
    lda _b6LoadingQuitTiles,x
    sta $9F23
    inx
    cpx #32
    bne @hint
    jsr chooseLoadingPicture
    cmp #WINTER
    bne @selected
    ; Port 0 is at $CD18. Align to the next 32-byte sprite boundary.
    ldx #$20
    stx $9F20
    ldx #0
    .repeat 2, page
:
    lda winterFrames + page * 256,x
    sta $9F23
    inx
    bne :-
    .endrepeat
:
    lda winterFrames + 512,x
    sta $9F23
    inx
    bpl :-
    ; Tiles 244..247 immediately follow the five winter frames at $CFA0.
    ldx #0
:
    lda shootingStarTiles,x
    sta $9F23
    inx
    cpx #32
    bne :-
    lda #WINTER
@selected:
    plp
    asl
    tax
    lda _b6LoadingScreenPictures,x
    sta @sourceLo+1
    lda _b6LoadingScreenPictures+1,x
    sta @sourceHi+1
    lda #0
    ldx #$DA
@row:
    php
    sei
    stz $9F25
    sta $9F20
    stx $9F21
    eor #80                  ; Both half-page rows start on a 128-byte boundary.
    sta @rowEnd+1            ; This row ends at $50 or $D0 on port 0.
    ldy #$10
    sty $9F22
    ; Port 1 reads the row above, 128 bytes back: the same page for a row
    ; that starts at $80, the page before for one that starts at $00.
    asl                      ; Carry set for the second half of the page.
    txa
    sbc #0
    inc $9F25
    sta $9F21
    sty $9F22
    stz $9F25
    ; IRQ code may use the zero page between rows: reload it under the mask.
@sourceLo:
    lda #0
    sta ptr1
@sourceHi:
    lda #0
    sta ptr1+1
    ldy #0
@token:
    lda (ptr1),y
    iny
    lsr
    bcs @run
    lsr
    tax                      ; Cells in this token.
    bcs @above
@literal:
    lda (ptr1),y
    sta $9F23
    iny
    lda (ptr1),y
    sta $9F23
    iny
    dex
    bne @literal
    beq @more
@above:
    ; Port 0's address reads back: flipping bit 7 of its low byte is one map
    ; row away. A row never crosses a page, so port 1's page set above holds.
    lda $9F20
    eor #$80
    inc $9F25
    sta $9F20
    stz $9F25
@copy:
    lda $9F24
    sta $9F23
    lda $9F24
    sta $9F23
    dex
    bne @copy
    beq @more
@run:
    lsr
    tax
    lda (ptr1),y
    sta tmp1
    iny
    lda (ptr1),y
    iny
    phy
    ldy tmp1
@fill:
    sty $9F23
    sta $9F23
    dex
    bne @fill
    ply
@more:
    lda $9F20
@rowEnd:
    cmp #0
    bne @token
    tya
    clc
    adc @sourceLo+1
    sta @sourceLo+1
    bcc @map
    inc @sourceHi+1
@map:
    ldx $9F21                ; Snapshot port 0 before IRQs can borrow it.
    lda $9F20
    clc
    adc #48                  ; Skip the 24 off-screen cells.
    bcc @next
    inx
    cpx #$E9                 ; 30 map rows, starting at $DA00.
    beq @finished
@next:
    plp
    jmp @row
@finished:
    plp
    rts

.endproc

; Head and trail, each at the upper and lower half of a tile.
shootingStarTiles:
    .byte $08,$88,$7F,$1C,$2A,$08,$00,$00
    .byte $00,$00,$00,$08,$88,$7F,$1C,$2A
    .byte $C0,$30,$0C,$03,$00,$00,$00,$00
    .byte $00,$00,$00,$00,$C0,$30,$0C,$03

; The 16 block tiles at $CC00: tile n lights the 4x4 quadrants named by its
; four bits. Leaves X at 16 and port 0 at $CC80. Call with interrupts masked
; and bank 3F mapped.
generateLoadingTiles:
    stz $9F25
    stz $9F20
    lda #$CC
    sta $9F21
    lda #$10
    sta $9F22
    ldx #0
@tile:
    txa
    lsr
    lsr
    tay                      ; Rows 0-3: bits 3 and 2.
    lda @halves,y
    sta $9F23
    sta $9F23
    sta $9F23
    sta $9F23
    txa
    and #3                   ; Rows 4-7: bits 1 and 0.
    tay
    lda @halves,y
    sta $9F23
    sta $9F23
    sta $9F23
    sta $9F23
    inx
    cpx #16
    bne @tile
    rts
@halves: .byte $00, $0F, $F0, $FF

.segment "CODE"

; void b6LoadingFrame(void)

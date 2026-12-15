.segment "BANKRAM0E"

.import _b11PictureLength
.import _b11RefillPictureBufferAsm

.export _b11AsmValidatePictureStream

PICTURE_DATA = ZP_TMP_23

; The C producer clears failure and pre-fills the bounded read context.
; Reads occur directly in the validator, with no packed step left on the stack.
; A failed refill exits the validator instead of returning an operand here.
.macro READ_VALUE
	jsr @readByte
	; A holds the byte; Y is preserved, while X and NZ are scratch.
.endmacro

; Relative lines retain X; Y holds the line opcode, fill phase, or relative Y.
pictureValidateX: .res 1
pictureValidatePattern: .res 1

.proc _b11AsmValidatePictureStream
	stz pictureValidatePattern

@readAction:
	READ_VALUE
@dispatch:
	cmp #$FF
	bne :+
	jmp @end
:
	cmp #$F4
	bcs @drawing
	cmp #$F0
	bcs :+
	jmp @invalid
:
	and #1
	bne @readAction

@colour:
@priority:
	READ_VALUE
	cmp #16
	bcs @invalidEarly
	jmp @readAction

@drawing:
	; Only line/corner validation consumes the retained opcode.
	tay
	; Carry from CMP #$F4 maps $F4..$FA to the seven drawing handlers.
	sbc #$F4
	cmp #7
	bcs @invalidEarly
	asl
	tax
	jmp (@drawingHandlers,x)
@drawingHandlers:
	.word @yCorner,@xCorner,@line,@relative,@fill,@pattern,@brush

@yCorner:
	READ_VALUE
	cmp #160
	bcs @invalidEarly
	READ_VALUE
	cmp #168
	bcs @invalidEarly
@yCornerY:
	READ_VALUE
	cmp #$F0
	bcs @dispatchNear
	cmp #168
	bcs @invalidEarly
	READ_VALUE
	cmp #$F0
	bcs @dispatchNear
	cmp #160
	bcs @invalidEarly
	jmp @yCornerY

; Cold exits in relative-branch range: a terminator, or an error.
@dispatchNear:
	jmp @dispatch
@invalidEarly:
	jmp @invalid

@xCorner:
@line:
	READ_VALUE
	cmp #160
	bcs @invalidEarly
	READ_VALUE
	cmp #168
	bcs @invalidEarly
@lineX:
	READ_VALUE
	cmp #$F0
	bcs @dispatchNear
	cmp #160
	bcs @invalidEarly
	READ_VALUE
	cmp #$F0
	bcc :+
	cpy #$F5
	bne @invalidEarly
	jmp @dispatch
:
	cmp #168
	bcs @invalidEarly
	jmp @lineX

@relative:
	READ_VALUE
	cmp #160
	bcs @invalidEarly
	sta pictureValidateX
	READ_VALUE
	cmp #168
	bcs @invalidEarly
	tay
@relativeStep:
	READ_VALUE
	cmp #$F0
	bcc @relativeDisplacement
	jmp @dispatch

@relativeDisplacement:
	pha
	lsr
	lsr
	lsr
	lsr
	tax
	lda @relativeDeltas,x
	; A magnitude is at most seven: wrapped underflow is >=249, above either limit.
	clc
	adc pictureValidateX
	cmp #160
	bcc :+
	pla                         ; Drop the packed step before the error return.
	jmp @invalid
:
	sta pictureValidateX
	pla
	and #$0F
	tax
	tya
	; The successful X comparison left carry clear; these moves preserve it.
	adc @relativeDeltas,x
	cmp #168
	bcs @invalid
	tay
	jmp @relativeStep
@relativeDeltas:
	.byte 0,1,2,3,4,5,6,7,0,$FF,$FE,$FD,$FC,$FB,$FA,$F9

@fill:
	ldy #0
@fillCoordinate:
	READ_VALUE
	cmp #$F0
	bcc @fillValue
	cpy #0
	bne @invalid
	jmp @dispatch
@fillValue:
	cpy #0
	bne @fillY
	cmp #160
	bcs @invalid
	iny
	jmp @fillCoordinate
@fillY:
	cmp #168
	bcs @invalid
	dey
	jmp @fillCoordinate

@pattern:
	READ_VALUE
	cmp #$40
	bcs @invalid
	sta pictureValidatePattern
	jmp @readAction

@brush:
@brushCoordinate:
	lda pictureValidatePattern
	and #$20
	beq @brushX
	READ_VALUE
	cmp #$F0
	bcs @invalid
@brushX:
	READ_VALUE
	cmp #$F0
	bcc @brushPoint
	jmp @dispatch
@brushPoint:
	cmp #160
	bcs @invalid
	READ_VALUE
	cmp #168
	bcs @invalid
	jmp @brushCoordinate

@end:
	lda _b11PictureBytesRead + 1
	cmp _b11PictureLength + 1
	bne @invalid
	lda _b11PictureBytesRead
	cmp _b11PictureLength
	bne @invalid
	lda #1
	ldx #0
	rts

@invalid:
	lda #1
	sta _b11PictureReadFailed
@returnFalse:
	dec                       ; Both failure entries supply canonical TRUE (1).
	tax
	rts

@readByte:
	lda PICTURE_DATA + 1
	cmp _b11PictureBufferEnd + 1
	bcc @readCurrent
	bne @refill
	lda PICTURE_DATA
	cmp _b11PictureBufferEnd
	bcc @readCurrent
@refill:
	; Line opcode, relative Y, or fill phase lives in Y across the C refill call.
	phy
	jsr _b11RefillPictureBufferAsm
	ply
	lda _b11PictureReadFailed
	bne @abortRead
	lda #<GOLDEN_RAM_WORK_AREA
	sta PICTURE_DATA
	lda #>GOLDEN_RAM_WORK_AREA
	sta PICTURE_DATA + 1
@readCurrent:
	lda (PICTURE_DATA)
	inc PICTURE_DATA
	bne :+
	inc PICTURE_DATA + 1
:
	inc _b11PictureBytesRead
	bne @returnByte
	inc _b11PictureBytesRead + 1
@returnByte:
	rts
@abortRead:
	; Y was restored above; discard only this private reader's return address.
	plx
	plx
	bra @returnFalse           ; Keep the loaded failure flag (1) in A.
.endproc

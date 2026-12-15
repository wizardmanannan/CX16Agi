/***************************************************************************
** picture.h
***************************************************************************/

#ifndef _PICTURE_H_
#define _PICTURE_H_

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <ctype.h>
#include <time.h>
#include <ctype.h>

#include "stub.h"
#include "helpers.h"
#include "general.h"
#include "stub.h"
#include "agifiles.h"
#include "memoryManager.h"
#include "fixed.h"
#include "helpers.h"
#include "loadingScreen.h"
#include "graphics.h"
#define DEFAULT_COLOR 0xF

#define MULT_HALF_POINT 128

typedef struct {
	int loaded; //0
	unsigned int size; //2
	byte* data; //4
	byte bank; //6
} PictureFile;

#define B6_PICTURE_OPERATION_OVERLAY 1
#define B6_PICTURE_OPERATION_ADD_TO_PIC 2
#define B6_PICTURE_OPERATION_CAPACITY 255
#define PICTURE_HISTORY_CODE_BANK 0x01

typedef struct {
	byte type;
	byte arguments[7];
} PictureDrawOperation;

extern byte b6PictureOperationCount;
extern boolean b6PictureOperationOverflow;
extern boolean b6PictureBaseValid;
extern boolean b6PictureReplay;

extern PictureFile loadedPictures[NO_PICTURES];

extern int screenMode;
extern int min_print_line, user_input_line, status_line_num;
extern boolean inputLineDisplayed;
extern BITMAP* picture, * priority, * control, * agi_screen, * working_screen;

extern void b6DisableAndWaitForVsync();

#pragma wrapped-call (push, trampoline, PICTURE_CODE_OVERFLOW_BANK)
extern void b8ClearBackground();
extern void b8ClearPicture();
#pragma wrapped-call (pop);

#pragma wrapped-call (push, trampoline, PICTURE_CODE_BANK)
boolean b11DrawPic(byte* bankedData, int pLen, boolean okToClearScreen, byte picNum);
#pragma wrapped-call (pop)

/* The record and argument buffers must reside outside the bank window. */
boolean b6PictureHistoryIsCurrent(void);
void b6InitPictureHistory(void);
boolean b6RecordPictureOperation(byte type, const byte* arguments);
#define PICTURE_REPLAY_BATCH 8
byte b6ReadPictureBatch(byte first, PictureDrawOperation* rows);
boolean b6GetPictureOperation(unsigned int index, PictureDrawOperation* operation);
boolean b6SetPictureOperation(unsigned int index, const PictureDrawOperation* operation);
#pragma wrapped-call (push, trampoline, MEKA_BANK)
extern void b6InitPictures();
/* During restore, TRUE means the picture was already cached. Check
 * b6RestoreLoadFailed before using a newly loaded picture. */
boolean b6LoadPictureFile(int picFileNum);
void b6ShowPicture();
void b6DiscardPictureFile(int picFileNum);
void b6ShowPicture();
#pragma wrapped-call (pop)

#pragma wrapped-call (push, trampoline, PICTURE_CODE_OVERFLOW_BANK)
extern long b4GetVeraPictureAddress(int x, int y);
#pragma wrapped-call (pop)

#pragma wrapped-call(push, trampoline, LINE_DRAW_BANK)
extern long b8GetVeraPictureAddress(byte x, byte y);
#pragma wrapped-call (pop)


#pragma wrapped-call (push, trampoline, PICTURE_DATA_BANK)
extern void b0CGetLoadedPicture(PictureFile* returnedloadedPicture, byte loadedPictureNumber);
#pragma wrapped-call (pop)

#endif  /* _PICTURE_H_ */

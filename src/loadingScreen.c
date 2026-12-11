#include "loadingScreen.h"
#include "parser.h"
#define LOADING_BOX_SIZE 18

#pragma rodata-name (push, "BANKRAM06")
const char B6_LOADING_TEXT[] = "loading . . . .";
#pragma rodata-name (pop)

#pragma code-name (push, "BANKRAM06")
void b6DisplayLoadingScreen(void)
{
	if (b6LoadingScreenBegin(TRUE))
	{
		b6SetAndWaitForIrqStateAsm(BLANK_SCREEN);
		b3InitLayer1Mapbase(TILE_BYTE_2);

		b6SetAndWaitForIrqStateAsm(TEXT_ONLY);
		b3DisplayMessageBox((char*)B6_LOADING_TEXT, LOADING_SCREEN_CODE_BANK, MAX_ROWS_DOWN / 2 - FIRST_TEXT_ROW, MAX_CHAR_ACROSS / 2 - (LOADING_BOX_SIZE / 2), TEXTBOX_PALETTE_NUMBER, LOADING_BOX_SIZE, FALSE, FIRST_TEXT_ROW);
	}
}

void b6DismissLoadingScreen(void)
{
	if (loadingScreenDisplayed)
	{
		b6SetAndWaitForIrqStateAsm(BLANK_SCREEN);
		b3InitLayer1Mapbase(TILE_BYTE_2);
		b6LoadingScreenHide();
		b6LoadingScreenSurfaceReleased();
	}
}

void b6PresentLoadedFrame(IRQ_COMMAND state)
{
	if (loadingScreenInputBlocked && b6LoadingScreenCanPresentGameFrame())
	{
		b6SetAndWaitForIrqStateAsm(state);
		b7PollKeyboard();
		b6LoadingScreenFirstGameFramePresented();
	}
}
#pragma code-name (pop)

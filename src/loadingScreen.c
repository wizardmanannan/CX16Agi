#include "loadingScreen.h"
#include "parser.h"
#include "loadingScreen/render/vera.h"

extern void b6InitInput(void);
extern boolean menuDirty;

#define STATUS_BAR_CODE_BANK 0x10
#pragma wrapped-call (push, trampoline, STATUS_BAR_CODE_BANK)
extern void b10InvalidateStatusBar(void);
#pragma wrapped-call (pop)

#pragma code-name (push, "BANKRAM06")
void b6DisplayLoadingScreen(void)
{
	if (b6LoadingScreenBegin(TRUE))
	{
		b6VeraDrawLoadingScreen(TRUE);
	}
}

void b6UpdateLoadingScreenProgress(byte progress)
{
	b6VeraPollLoadingQuit();
	if (b6LoadingScreenUpdateProgress(progress))
	{
		b6VeraUpdateLoadingScreenProgress(progress);
	}
}

void b6DismissLoadingScreen(void)
{
	if (loadingScreenDisplayed)
	{
		b6VeraHideLoadingScreen();
		b6VeraPrepareTextLayer();
		b6VeraResetTextMap();
		b10InvalidateStatusBar();
		menuDirty = TRUE;
		asm("sei");
		b6InitInput();
		REENABLE_INTERRUPTS();
		b3SetTextColor(15, 0);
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

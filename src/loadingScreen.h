#ifndef _LOADINGSCREEN_H_
#define _LOADINGSCREEN_H_
#include "irq.h"
#include "textLayer.h"

#include "loadingScreen/lifecycle/state.h"

#pragma wrapped-call (push, trampoline, LOADING_SCREEN_CODE_BANK)
void b6DisplayLoadingScreen(void);
void b6DismissLoadingScreen(void);
void b6PresentLoadedFrame(IRQ_COMMAND state);
#pragma wrapped-call (pop)
void b6UpdateLoadingScreenProgress(byte progress);
#endif

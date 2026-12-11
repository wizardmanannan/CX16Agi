#ifndef _LOADINGSCREENVERA_H_
#define _LOADINGSCREENVERA_H_

#include "general.h"

void b6VeraDrawLoadingScreen(boolean preserveBackground);
void b6VeraUpdateLoadingScreenProgress(byte progress);
void b6VeraHideLoadingScreen(void);
void b6VeraHideLoadingMarker(void);
void b6VeraStopLoadingFrame(void);
void b6VeraFinishLoadingIntro(void);
void b6VeraPrepareTextLayer(void);
void b6VeraResetTextMap(void);
void b6VeraBootstrapStart(void);
void b6VeraBootstrapProgress(byte progress);
void b6VeraPollLoadingQuit(void);
void b6VeraShowResourceFailure(byte status);
boolean b6VeraPollResourceFailureQuit(void);

#endif

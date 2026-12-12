#ifndef _LOADINGSCREENLIFECYCLE_H_
#define _LOADINGSCREENLIFECYCLE_H_

#include "general.h"

typedef struct {
	boolean active;
	boolean inputBlocked;
	boolean surfaceOwned;
	boolean failed;
	byte progress;
	boolean firstGameFramePresented;
} LoadingScreenLifecycle;

extern LoadingScreenLifecycle loadingScreenLifecycle;
extern volatile boolean loadingScreenDisplayed;
extern volatile boolean loadingScreenInputBlocked;
extern volatile boolean loadingScreenSpritesNeedUpdate;

boolean b6ShouldShowLoadingScreen(boolean startup, boolean restart, boolean targetLogicCached);
boolean b6IsResourceHeavy(boolean relevantResource, unsigned int resourceSize);
boolean b6LoadingScreenAllowsPlayInput(void);
boolean b6LoadingScreenShouldShowForHeavyResource(boolean relevantResource, unsigned int resourceSize);
void b6LoadingScreenRoomTransitionStarted(void);
void b6LoadingScreenRestartStarted(boolean *hasEnteredNewRoom, boolean *exitAllLogics);
boolean b6LoadingScreenShouldShowForResource(boolean relevantResource, boolean cacheMiss);
void b6LoadingScreenRoomTransitionCompleted(void);
void b6LoadingScreenReset(void);
boolean b6LoadingScreenBegin(boolean shouldShow);
boolean b6LoadingScreenUpdateProgress(byte progress);
void b6LoadingScreenHide(void);
void b6LoadingScreenFail(void);
void b6LoadingScreenRequestSpriteUpdate(void);
void b6LoadingScreenSurfaceReleased(void);
boolean b6LoadingScreenCanPresentGameFrame(void);
void b6LoadingScreenFirstGameFramePresented(void);

#endif

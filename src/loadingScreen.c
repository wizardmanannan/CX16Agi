#include "loadingScreen.h"
#include "parser.h"
#include "loadingScreen/render/vera.h"

extern void b6InitInput(void);
extern boolean menuDirty;

#define STATUS_BAR_CODE_BANK 0x10
#pragma wrapped-call (push, trampoline, STATUS_BAR_CODE_BANK)
extern void b10InvalidateStatusBar(void);
#pragma wrapped-call (pop)

/* Only this bridge executes while the bank window is changing. The IRQ
 * may enter the overlay only between LoadingScreenBegin and Hide. */
extern void _BANKRAM3F_SIZE__[], _SCENE0_SIZE__[], _SCENE1_SIZE__[];
extern void _SCENE2_SIZE__[], _SCENE3_SIZE__[];
extern byte chooseLoadingScene(void);
extern boolean loadingRendererMatches(void);
byte loadingBank;

static boolean readImage(const char* name, byte* dest, size_t size)
{
    FILE* fp = fopen(name, "rb");
    boolean complete;
    if (!fp) return FALSE;
    complete = fread(dest, 1, size, fp) == size && fgetc(fp) == EOF && !ferror(fp);
    return fclose(fp) == 0 && complete;
}

extern boolean validLoadingRows(unsigned length);

static boolean loadOverlay(void)
{
    static const size_t lengths[] = {
        (size_t)_SCENE0_SIZE__, (size_t)_SCENE1_SIZE__,
        (size_t)_SCENE2_SIZE__, (size_t)_SCENE3_SIZE__
    };
    static char scene[] = "agi.cx16.l0";
    byte previous = RAM_BANK;
    byte id;
    boolean loaded;
    RAM_BANK = loadingBank;
    loaded = readImage("agi.cx16.3f", BANK_RAM, (size_t)_BANKRAM3F_SIZE__);
    if (loaded) loaded = loadingRendererMatches();
    if (loaded)
    {
        id = chooseLoadingScene();
        scene[sizeof(scene) - 2] = '0' + id;
        loaded = readImage(scene, BANK_RAM + 4096, lengths[id]);
        /* Winter appends five 128-byte sprite frames after the map. */
        if (loaded) loaded = validLoadingRows(lengths[id] - (id == 3 ? 640 : 0));
    }
    RAM_BANK = previous;
    return loaded;
}

static void drawOverlay(void)
{
    byte previous = RAM_BANK;
    RAM_BANK = loadingBank;
    b6VeraDrawLoadingScreen();
    RAM_BANK = previous;
}

static void advanceOverlay(byte progress)
{
    byte previous = RAM_BANK;
    RAM_BANK = loadingBank;
    b6VeraPollLoadingQuit();
    b6VeraUpdateLoadingScreenProgress(progress);
    RAM_BANK = previous;
}

static void hideOverlay(void)
{
    byte previous = RAM_BANK;
    RAM_BANK = loadingBank;
    b6VeraHideLoadingScreen();
    b6VeraPrepareTextLayer();
    b6VeraResetTextMap();
    RAM_BANK = previous;
}

#pragma code-name (push, "BANKRAM06")
static void releaseOverlay(void)
{
    b10BankedDealloc(BANK_RAM, loadingBank);
    loadingBank = 0;
}

void b6DisplayLoadingScreen(void)
{
    if (loadingScreenDisplayed) return;
    loadingBank = b10BorrowLoadingBank();
    if (loadingBank && !loadOverlay()) releaseOverlay();
    /* Even without artwork the first frame must own the input handoff. */
    if (!b6LoadingScreenBegin(TRUE))
    {
        if (loadingBank) releaseOverlay();
        return;
    }
    b6SetAndWaitForIrqStateAsm(loadingBank ? DONT_CHANGE : BLANK_SCREEN);
    if (loadingBank) drawOverlay();
}

void b6UpdateLoadingScreenProgress(byte progress)
{
	if (loadingBank && b6LoadingScreenUpdateProgress(progress))
	{
		advanceOverlay(progress);
	}
}

void b6DismissLoadingScreen(void)
{
	if (loadingScreenDisplayed)
	{
		if (loadingBank) hideOverlay();
		b10InvalidateStatusBar();
		menuDirty = TRUE;
		asm("sei");
		b6InitInput();
		REENABLE_INTERRUPTS();
		b3SetTextColor(15, 0);
		b6LoadingScreenHide();
		if (loadingBank) releaseOverlay();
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

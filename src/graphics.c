#include "graphics.h"

int screenMode;
boolean inputLineDisplayed = FALSE;

#pragma code-name (push, "BANKRAM06")
void b6InitVeraMemory()
{
	long i;
#define INITIAL_VALUE 0

    asm("sei");
	SET_VERA_ADDRESS(SPRITES_DATA_START, 0, 1);

	for (i = SPRITES_DATA_START; i <= VERA_END; i++)
	{
		WRITE_BYTE_DEF_TO_ASSM(0, VERA_data0);
	}
	 REENABLE_INTERRUPTS();
}

extern unsigned int b6BackgroundColorToSet;
void b6SetBackgroundColour(unsigned int paletteEntry)
{
	b6BackgroundColorToSet = paletteEntry;

	b6SetAndWaitForIrqStateAsm(SET_BACKGROUND);
}

void b6TextMode()
{
	screenMode = AGI_TEXT;
	/* Do something else here */
	inputLineDisplayed = FALSE;
	statusLineDisplayed = FALSE;
	b6SetAndWaitForIrqState(TEXT_ONLY);

	return;
}

void b6GraphicsMode()
{
	screenMode = AGI_GRAPHICS;
	/* Do something else here */
	inputLineDisplayed = TRUE;
	statusLineDisplayed = TRUE;
	b6SetAndWaitForIrqState(DISPLAY_GRAPHICS);
}

void b6BlankScreen()
{
	b6SetAndWaitForIrqStateAsm(BLANK_SCREEN);
}

#pragma code-name (pop);
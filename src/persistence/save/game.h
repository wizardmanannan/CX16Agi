#ifndef PERSISTENCE_SAVE_GAME_H
#define PERSISTENCE_SAVE_GAME_H

#include "../../general.h"

#define SAVE_GAME_BANK 0x0D

#pragma wrapped-call (push, trampoline, SAVE_GAME_BANK)
boolean b6SaveGame(void);
#pragma wrapped-call (pop)

#endif

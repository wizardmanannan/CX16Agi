#ifndef PERSISTENCE_RESTORE_GAME_H
#define PERSISTENCE_RESTORE_GAME_H

#include "../../general.h"

#define RESTORE_GAME_BANK 0x12

boolean b6RestoreGame(void);

extern boolean b6RestoreLoadActive;
extern boolean b6RestoreLoadFailed;
extern boolean b6GameRestored;

#endif

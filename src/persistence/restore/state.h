#pragma wrapped-call (push, trampoline, RESTORE_GAME_BANK)
boolean b6ValidateSave(void);
#pragma wrapped-call (pop)

static unsigned int saveSnapshotSize;

#pragma wrapped-call (push, trampoline, RESTORE_GAME_BANK)
boolean b6ValidateSave(void);
#pragma wrapped-call (pop)

boolean b6GameRestored;
boolean b6RestoreLoadActive, b6RestoreLoadFailed;
static unsigned int saveSnapshotSize;

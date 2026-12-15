#ifndef _TIMER_H_
#define _TIMER_H_
#include "irq.h"
#include "memoryManager.h"
extern volatile boolean timerEnabled;

#pragma wrapped-call (push, trampoline, TIMER_BANK)
extern void b6PauseTimer();
extern void b6ResumeTimer(boolean setKq3TimerFlag);
#pragma wrapped-call (pop)

#endif /* _TIMER_H_ */
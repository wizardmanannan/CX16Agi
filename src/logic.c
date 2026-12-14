/**************************************************************************
** LOGIC.C
**
** These functions are used to load LOGIC files into a structure of type
** LOGICFile. It uses the general function LoadAGIFile to load the data
** from the VOL file itself.
**
** (c) 1997 Lance Ewing - Original code (2 July 97)
**                        Changed (26 Aug 97)
**************************************************************************/
//#define VERBOSE
#include <string.h>

#include "agifiles.h"
#include "general.h"
#include "logic.h"
#include "memoryManager.h"

LOGICEntry assmLogicEntry; //Used by assm functions that need memory to hold these two entities, not permanent storage
LOGICFile assmLogicFile;

/* The logics array is the array that holds all the information about the
** logic files. A boolean flag determines whether the logic is loaded or
** not. If it isn't loaded, then the data is not in memory. */
#pragma bss-name (push, "BANKRAM05")
LOGICEntry logics[NO_DIRECTORY_ENTRYS];
LOGICFile logicFiles[NO_DIRECTORY_ENTRYS];
#pragma bss-name (pop)


#pragma wrapped-call (push, trampoline, LOGIC_BANK)
#pragma code-name (push, "BANKRAM05")

void b5GetLogicFile(LOGICFile* logicFile, byte logicFileNo)
{
	LOGICEntry logicEntry;

#ifdef VERBOSE
	printf("attempting to write to %p for logicfileno %d \n", logicFile, logicFileNo);
#endif // VERBOSE

	logicEntry = logics[logicFileNo];
	*logicFile = *logicEntry.data;

#ifdef VERBOSE
	printf("logic entry address is %p \n", logicEntry.data);
	printf("the code bank is %p\n", logicFile->codeBank);
#endif // VERBOSE
}

void b5SetLogicFile(LOGICFile* logicFile, byte logicFileNo)
{
	LOGICEntry logicEntry;



	logicEntry = logics[logicFileNo];


	*logicFile;
	*(logicEntry.data) = *logicFile;
}


void b5SetLogicEntry(LOGICEntry* logicEntry, byte logicFileNo)
{
	logics[logicFileNo] = *logicEntry;
}

void b5GetLogicEntry(LOGICEntry* logicEntry, byte logicFileNo)
{
	*logicEntry = logics[logicFileNo];
}


void b5ResetAllScanStarts() // 0, 0x00 
{
	LOGICEntry logicEntry;
	int i;

	for(i = 0; i < 256; i++)
	{
		b5GetLogicEntry(&logicEntry, i);
		logicEntry.entryPoint = 0;
		b5SetLogicEntry(&logicEntry, i);
	}
	return;
}

#pragma code-name (pop)
#pragma wrapped-call (pop)

/***************************************************************************
** initLogics
**
** Purpose: To initialize the array that holds information on the loaded
** logic files and also to load LOGIC.0 into that array. All other logics
** are marked as unloaded. Make sure you call initFiles() before calling
** this function.
***************************************************************************/
#pragma code-name (push, "BANKRAM08")
void b8Dummy() {}
#pragma code-name (pop)
#pragma code-name (push, "BANKRAM06")
void b6InitLogics()
{
	int i;
	LOGICEntry logicEntry;
	for (i = 0; i < 256; i++) {
		b5GetLogicEntry(&logicEntry, i);

		logicEntry.loaded = FALSE;
		logicEntry.entryPoint = 0;
		logicEntry.currentPoint = 0;
		logicEntry.data = &logicFiles[i];
		logicEntry.isLogicZeroOrDependency = FALSE;
		b5SetLogicEntry(&logicEntry, i);
#ifdef VERBOSE
		printf("%d: currentPoint: %p, data: %p, dataBank: %d, loaded %d  &logics[i] %p\n", i, logicEntry.currentPoint, logicEntry.data, logicEntry.dataBank, logicEntry.loaded, &logics[i]);
#endif // VERBOSE
	}
	b6LoadLogicFile(0, FALSE);
}



#pragma wrapped-call (push, trampoline, DEPENDENCY_RESOLVER_BANK)
extern void b4InitMetadata();
extern void b4LoadUnloadDependencies(byte scriptNumber, boolean shouldLoad, boolean forceLoadSubDependencies);
#pragma wrapped-call (pop)
/**************************************************************************
** loadLogicFile
**
** Purpose: To load a LOGIC file, decode the messages, and store in a
** suitable structure.
**************************************************************************/
void b6LoadLogicFile(byte logFileNum, boolean forceLoadSubDependencies)
{
	AGIFile tempAGI;
	AGIFilePosType agiFilePosType;
	LOGICEntry logicEntry;
	LOGICFile logicData;

	b5GetLogicEntry(&logicEntry, logFileNum);

	if (!logicEntry.loaded)
	{
		b10GetLogicDirectory(&agiFilePosType, &logdir[logFileNum]);

#ifdef VERBOSE
		printf("\n%d Retrieved file num %d, Offset %lu\n", logFileNum, agiFilePosType.filePos);
#endif // VERBOSE

		/* Load LOGIC file, calculate logic code length, and copy
		** logic code into tempLOGIC. */


#ifdef VERBOSE
		printf("Loading Logic %d\n", logFileNum);
#endif // VERBOSE
		if (!b6LoadAGIFile(LOGIC, &agiFilePosType, &tempAGI)) return;

		b5SetLogicFile(&logicData, logFileNum);
		logicData.codeBank = tempAGI.codeBank;
		logicData.codeSize = tempAGI.codeSize;
		logicData.logicCode = tempAGI.code;
		logicData.messageBank = tempAGI.messageBank;
		logicData.messages = (byte**)tempAGI.messagePointers;
		logicData.numMessages = tempAGI.noMessages;

		if (logFileNum == 0)
		{
			logicEntry.isLogicZeroOrDependency = TRUE; //This value is set for dependencies as they are loading in dependencyResolver
		}

#ifdef VERBOSE
		printf("The codebank is %d, the code size is %d, the messageBank is %d, \n and the number of messages is %d, the code pointer is non zero and matched against temp agi %d the message pointer is non zero and matches temp agi %d \n",
			logicData.codeBank, logicData.codeSize, logicData.messageBank, logicData.numMessages
			, logicData.logicCode == tempAGI.code && logicData.logicCode
			, logicData.messages == (byte**)tempAGI.messagePointers && logicData.messages
		);

#ifdef VERBOSE
		printf("currentPoint: %p, data: %p, dataBank: %d, loaded %d \n", logicEntry.currentPoint, logicEntry.data, logicEntry.dataBank, logicEntry.loaded);
#endif

#endif // VERBOSE

		b5SetLogicFile(&logicData, logFileNum);

		logicEntry.loaded = TRUE;

		b5SetLogicEntry(&logicEntry, logFileNum);

		b4LoadUnloadDependencies(logFileNum, TRUE, forceLoadSubDependencies);
	}

	if (forceLoadSubDependencies) //This param will be set higher up in the call stack in set_game_id, and passed through b4LoadUnloadResources recursively. We need to make sure that we load all of the sub-sub dependencies of zero, even if the sub dependencies are loaded.
	{
		b4LoadUnloadDependencies(logFileNum, TRUE, forceLoadSubDependencies);
	}
}

/**************************************************************************
** discardLogicFile
**
** Purpose: To deallocate all the memory associated with a LOGICFile
** struct. This function can only be used with dynamically allocated
** LOGICFile structs which is what I plan to use.
**************************************************************************/
void b6DiscardLogicFile(byte logFileNum)
{
	int messNum;
	LOGICFile logicData;
	LOGICEntry logicEntry;

	b5GetLogicFile(&logicData, logFileNum);
	b5GetLogicEntry(&logicEntry, logFileNum);

	if (logicEntry.loaded && !logicEntry.isLogicZeroOrDependency) {
		if (logicEntry.loaded && !b10BankedDealloc((byte*)logicData.messages, logicData.messageBank))
		{
#ifdef VERBOSE
			printf("Failed to deallocate messages for logic %d in bank %d", logFileNum, logicData.codeBank);
#endif // VERBOSE
		}

		if (logicEntry.loaded && !b10BankedDealloc((byte*)logicData.logicCode, logicData.codeBank))
		{
#ifdef VERBOSE
			printf("Failed to deallocate messages for logic %d in bank %d", logFileNum, logicData.codeBank);
#endif
		}

		logicEntry.loaded = FALSE;
		b5SetLogicEntry(&logicEntry, logFileNum);
		b4LoadUnloadDependencies(logFileNum, FALSE, FALSE);
	}
	else if(logicEntry.loaded) //For zero dependencies we have to unload any views, because the palettes may have changed, this includes 
	{
		b4LoadUnloadDependencies(logFileNum, FALSE, FALSE);
	}
}
#pragma code-name (pop)
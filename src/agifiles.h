/**************************************************************************
** AGIFILES.H
**************************************************************************/

#ifndef _AGIFILES_H_
#define _AGIFILES_H_

#include "memoryManager.h"
#include "helpers.h"
#include "general.h"
#include <stdint.h>

#ifdef  __CX16__
#include <cx16.h>
#include "helpers.h"
#endif

#define  LOGIC    0
#define  PICTURE  1
#define  VIEW     2
#define  SOUND    3

#define NO_BYTES_PER_MESSAGE 2
#define FILE_NAME_SIZE 15

#define  EMPTY  0xFFFFF   /* Empty DIR entry */

typedef struct {          /* AGI data file structure */
   unsigned int totalSize; /*TODO: Should be an unsigned long, as this can be three bytes*/
   unsigned int codeSize;
   byte* code;
   byte codeBank;
   byte messageBank;
   unsigned int noMessages;
   byte** messagePointers;
   byte* messageData;
} AGIFile;

typedef enum {
	B6_RESOURCE_LOAD_OK,
	B6_RESOURCE_LOAD_MISSING_DIRECTORY,
	B6_RESOURCE_LOAD_INVALID_DIRECTORY,
	B6_RESOURCE_LOAD_UNSUPPORTED_FORMAT,
	B6_RESOURCE_LOAD_MISSING_RESOURCE,
	B6_RESOURCE_LOAD_MISSING_VOLUME,
	B6_RESOURCE_LOAD_INVALID_RESOURCE,
	B6_RESOURCE_LOAD_READ_ERROR,
	B6_RESOURCE_LOAD_NO_MEMORY,
	B6_RESOURCE_LOAD_CAPACITY_LIMIT
} B6ResourceLoadStatus;

extern B6ResourceLoadStatus b6ResourceLoadStatus;

extern AGIFilePosType logdir[NO_DIRECTORY_ENTRYS];
extern AGIFilePosType picdir[NO_DIRECTORY_ENTRYS];
extern AGIFilePosType viewdir[NO_DIRECTORY_ENTRYS];
extern AGIFilePosType snddir[NO_DIRECTORY_ENTRYS];

extern int numLogics, numPictures, numViews, numSounds;

#pragma wrapped-call (push, trampoline, FILE_LOADER_HELPERS)
extern void b6InitFiles();
extern void b6LoadAGIDirs();
extern boolean b6LoadAGIFile(int resType, AGIFilePosType* location, AGIFile *AGIData);
/* A fresh result owns its allocations on success and is cleared on failure. */
extern boolean b6TryLoadAGIFile(int resType, AGIFilePosType* location, AGIFile* AGIData);
/* Return the open LFN, or zero on an OPEN error. */
extern byte b6Cbm_openForSeeking(const char* fileName);
extern int8_t b6Cx16_fseek(uint8_t channel, uint32_t offset);
#pragma wrapped-call (pop)

extern byte avisDurgan[11];

#endif  /* _AGIFILES_H_ */

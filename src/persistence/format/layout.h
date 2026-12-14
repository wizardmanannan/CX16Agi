#ifndef SAVE_FORMAT_H
#define SAVE_FORMAT_H

#include "../../general.h"
#include "../../controllers.h"
#include "../../object.h"
#include "../../picture.h"
#include "../../random.h"

#define SAVE_RESTORE_CRC_BANK 0x0A
#define SAVE_RESTORE_PAYLOAD_BANK 0x08
#define SAVE_RESTORE_TRANSFER_BANK 0x0C
#define SAVE_RESTORE_DIRECTORY_BANK 0x03
#define SAVE_RESTORE_RESOURCE_BANK 0x0A
#define SAVE_RESTORE_STREAM_BANK 0x0A
#define SAVE_RESTORE_EXTENDED_BANK 0x02
#define SAVE_RESTORE_SNAPSHOT_BANK 0x0C
#define SAVE_RESTORE_WRITE_BANK 0x03

#define SAVE_SNAPSHOT_SPLIT 4480U
#define SAVE_SNAPSHOT_SPLIT2 5748U
#define SAVE_HEADER_SIZE 24
#define SAVE_FIXED_PAYLOAD_SIZE (3072U + 512U + 3U + 2U + NO_RANDOM_NUMBERS + 1U + (LARGEST_PETSCII + 1U))
#define SAVE_OBJECT_WIRE_CAPACITY 255U
#define SAVE_MAX_PAYLOAD_SIZE (SAVE_FIXED_PAYLOAD_SIZE + SAVE_OBJECT_WIRE_CAPACITY + \
	B6_PICTURE_OPERATION_CAPACITY * sizeof(PictureDrawOperation))
#define TRANSFER_CHUNK_SIZE 40

typedef struct {
	FILE* file;
	byte* buffer;
	byte bufferBank;
	byte* buffer2;
	byte bufferBank2;
	byte* buffer3;
	byte bufferBank3;
	unsigned int bufferSplit;
	unsigned int bufferSplit2;
	unsigned int bufferSize;
	unsigned int position;
	unsigned int checksum;
	unsigned int picture;
	boolean writing;
	boolean apply;
	boolean pictureShown;
	boolean pictureBaseValid;
	byte pictureOperationCount;
	byte room;
	unsigned int timer;
} SaveStream;

#pragma wrapped-call (push, trampoline, SAVE_RESTORE_CRC_BANK)
unsigned int b6SaveCrc16Bytes(unsigned int crc, const byte* bytes, unsigned int length);
#pragma wrapped-call (pop)

#pragma wrapped-call (push, trampoline, SAVE_RESTORE_DIRECTORY_BANK)
unsigned int b6SaveGameDirectoryChecksum(void);
#pragma wrapped-call (pop)

#pragma wrapped-call (push, trampoline, SAVE_RESTORE_WRITE_BANK)
boolean b6WriteSaveSnapshot(const char* path, const byte* header, unsigned int payloadSize);
#pragma wrapped-call (pop)

#pragma wrapped-call (push, trampoline, SAVE_RESTORE_SNAPSHOT_BANK)
boolean b6WriteSavePayload(FILE* file, unsigned int payloadSize);
#pragma wrapped-call (pop)

boolean b6SaveDirectoryHasResource(AGIFilePosType* directory, byte resource, int resourceCount);

#pragma wrapped-call (push, trampoline, SAVE_RESTORE_TRANSFER_BANK)
boolean b6TransferSaveData(SaveStream* stream, byte* address, unsigned int length, byte bank,
	boolean banked, boolean copyRead);
boolean b6TransferStagedSaveData(SaveStream* stream, byte* address, unsigned int length, byte bank,
	boolean banked, boolean copyRead);
#pragma wrapped-call (pop)

#pragma wrapped-call (push, trampoline, SAVE_RESTORE_SNAPSHOT_BANK)
void b6SaveSnapshotRead(byte* destination, unsigned int offset, unsigned int length);
void b6SaveSnapshotWrite(unsigned int offset, const byte* source, unsigned int length);
#pragma wrapped-call (pop)

#pragma wrapped-call (push, trampoline, SAVE_RESTORE_PAYLOAD_BANK)
boolean b6TransferSavePayload(SaveStream* stream, unsigned int objectCount);
#pragma wrapped-call (pop)

#pragma wrapped-call (push, trampoline, SAVE_RESTORE_STREAM_BANK)
boolean b6TransferSaveByte(SaveStream* stream, byte* value);
boolean b6TransferSaveWord(SaveStream* stream, unsigned int* value);
boolean b6TransferSaveRuntime(SaveStream* stream);
#pragma wrapped-call (pop)

#pragma wrapped-call (push, trampoline, SAVE_RESTORE_EXTENDED_BANK)
boolean b6TransferSaveExtended(SaveStream* stream);
#pragma wrapped-call (pop)

extern void b6InitSnapshotReader(unsigned int size, SaveStream* stream);
extern void b6InitSnapshotWriter(unsigned int size, SaveStream* stream);
boolean __fastcall__ b6CaptureSaveSnapshot(const char* path, byte objectCount);

#pragma wrapped-call (push, trampoline, SAVE_RESTORE_DIRECTORY_BANK)
extern boolean b6MatchSaveHeader(const byte* header);
#pragma wrapped-call (pop)

#endif

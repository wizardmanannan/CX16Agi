#pragma bss-name (push, "BANKRAM0F")
byte saveSnapshot[SAVE_SNAPSHOT_SPLIT];
#pragma bss-name (pop)
#pragma bss-name (push, "BANKRAM0E")
byte saveSnapshot2[SAVE_SNAPSHOT_SPLIT2 - SAVE_SNAPSHOT_SPLIT];
#pragma bss-name (pop)
#pragma bss-name (push, "BANKRAM01")
byte saveSnapshot3[SAVE_MAX_PAYLOAD_SIZE - SAVE_SNAPSHOT_SPLIT2];
#pragma bss-name (pop)

/* The snapshot assembly initializes and reads these fields directly. */
typedef char save_snapshot_stream_layout[(sizeof(SaveStream) == 31 &&
	offsetof(SaveStream, buffer) == 2 && offsetof(SaveStream, bufferBank) == 4 &&
	offsetof(SaveStream, buffer2) == 5 && offsetof(SaveStream, bufferBank2) == 7 &&
	offsetof(SaveStream, buffer3) == 8 && offsetof(SaveStream, bufferBank3) == 10 &&
	offsetof(SaveStream, bufferSplit) == 11 && offsetof(SaveStream, bufferSplit2) == 13 &&
	offsetof(SaveStream, file) == 0 && offsetof(SaveStream, bufferSize) == 15 &&
	offsetof(SaveStream, position) == 17 && offsetof(SaveStream, checksum) == 19 &&
	SAVE_MAX_PAYLOAD_SIZE == 6360 && TRANSFER_CHUNK_SIZE == 40 &&
	offsetof(SaveStream, picture) == 21 && offsetof(SaveStream, writing) == 23 &&
	offsetof(SaveStream, apply) == 24 && offsetof(SaveStream, pictureShown) == 25 &&
	offsetof(SaveStream, pictureBaseValid) == 26 && offsetof(SaveStream, timer) == 29) ? 1 : -1];

/* capture.s uses two byte counts and overlays the finished stream with the header. */
typedef char save_snapshot_capture_layout[(SAVE_FIXED_PAYLOAD_SIZE == 4065U && MAX_OBJECTS <= SAVE_OBJECT_WIRE_CAPACITY &&
	B6_PICTURE_OPERATION_CAPACITY == 255 && sizeof(PictureDrawOperation) == 8 && SAVE_HEADER_SIZE == 24 &&
	SAVE_RESTORE_PAYLOAD_BANK == 0x08 && SAVE_RESTORE_DIRECTORY_BANK == 0x03 &&
	SAVE_RESTORE_WRITE_BANK == 0x03) ? 1 : -1];

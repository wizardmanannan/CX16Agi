#pragma code-name (push, "CODE")
#ifdef __CC65__
extern boolean __fastcall__ b6BuildSeekOpenName(const char* source, char* destination);
#endif

byte b6Cbm_openForSeeking(const char* fileName)
{
	/* The longest caller name is agi.cx16.spritedebug (20 bytes). */
	enum { maxNameLength = 20 };
	char fileNameAndFlags[maxNameLength + sizeof B6_OPEN_FLAGS];

#ifdef __CC65__
	if (!b6BuildSeekOpenName(fileName, fileNameAndFlags)) return 0;
#else
	const char* end = memchr(fileName, '\0', maxNameLength + 1);
	size_t length;
	if (!end) return 0;
	length = end - fileName;
	memcpy(fileNameAndFlags, fileName, length);
	memcpy(fileNameAndFlags + length, B6_OPEN_FLAGS, sizeof B6_OPEN_FLAGS);
#endif

#ifdef VERBOSE
	printf("Attempting to load file %s", fileNameAndFlags);
#endif // VERBOSE

	{
		byte error = cbm_open(SEQUENTIAL_LFN, FILE_DEVICE, FILE_OPEN_ADDRESS, fileNameAndFlags);
		if (error == 5) cbm_close(SEQUENTIAL_LFN);
		return error ? 0 : SEQUENTIAL_LFN;
	}
}

#if defined(__CC65__) && defined(VERBOSE)
extern int8_t __fastcall__ b6SeekVolume(uint8_t channel, uint32_t offset);

int8_t b6Cx16_fseek(uint8_t channel, uint32_t offset)
{
	printf("Attempting to seek at channel %d offset %lu\n", channel, offset);
	return b6SeekVolume(channel, offset);
}
#elif !defined(__CC65__)
int8_t b6Cx16_fseek(uint8_t channel, uint32_t offset) {
	byte openError;
	char status[41];
	int length;
#define SETNAM 0xFFBD
	static struct cmd {
		char p;
		uint8_t lfn;
		uint32_t offset;
	} cmd;

#ifdef VERBOSE

	printf("Attempting to seek at channel %d offset %lu\n", channel, offset);

#endif

	// open command channel to DOS and send P command.
	// P u8 u32 (no spaces): secondary address and little-endian offset.
	cmd.p = 'p';
	cmd.lfn = channel;
	cmd.offset = offset;
	// can't call cbm_open because the P command is binary and may
	// contain zeros, which C would interpret as null terminator.
	//
	// Roll-your-own inline asm call to SETNAM:
	__asm__("lda #6");
	__asm__("ldx #<%v", cmd);
	__asm__("ldy #>%v", cmd);
	__asm__("jsr %w", SETNAM);
	cbm_k_setlfs(15, FILE_DEVICE, 15);
	openError = cbm_k_open();
	if (openError)
	{
		// Device-not-present leaves a logical file entry in the KERNAL.
		if (openError == 5) cbm_k_close(15);
		return -1;
	}
	// OPEN reports transport errors. DOS returns the command result on 15.
	length = cbm_read(15, status, sizeof status);
	cbm_k_close(15);
	return length < 4 || status[0] != '0' || status[1] != '0' ||
		status[2] != ',' || status[length - 1] != 0x0d ? -1 : 0;
}
#endif
#pragma code-name (pop)

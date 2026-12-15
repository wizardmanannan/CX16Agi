#pragma code-name (push, "CODE")

typedef struct {
	unsigned int remaining;
	byte* next;
	byte* end;
} B6CompressedInput;

typedef struct {
	byte* destination;
	byte bank;
	unsigned int remaining;
	byte* next;
} B6BankedOutput;

/* The synchronous decoder owns the volume scratch until its last refill. */
#define b6V3DecodeInputBuffer GOLDEN_RAM_WORK_AREA
byte b6V3DecodeOutputBuffer[LOCAL_WORK_AREA_SIZE];

#pragma code-name (push, "BANKRAM06")
#ifdef __CC65__
boolean b6ReadCompressedByte(void* context, byte* value);
boolean b6WriteBankedByte(void* context, byte value);
boolean b6RefillCompressedByte(void* context, byte* value)
#else
static boolean b6ReadCompressedByte(void* context, byte* value)
#endif
{
	B6CompressedInput* input = (B6CompressedInput*)context;
	unsigned int amount;
	if (input->next == input->end)
	{
		if (!input->remaining) return FALSE;
		amount = input->remaining;
		if (amount > LOCAL_WORK_AREA_SIZE) amount = LOCAL_WORK_AREA_SIZE;
		if (!b6ReadExactly(b6V3DecodeInputBuffer, amount)) return FALSE;
		input->remaining -= amount;
		input->next = b6V3DecodeInputBuffer;
		input->end = b6V3DecodeInputBuffer + amount;
	}
	*value = *input->next++;
	return TRUE;
}
#pragma code-name (pop)

#pragma code-name (push, "BANKRAM06")
#ifdef __CC65__
boolean b6FlushBankedOutput(B6BankedOutput* output)
#else
static boolean b6FlushBankedOutput(B6BankedOutput* output)
#endif
{
	unsigned int amount = output->next - b6V3DecodeOutputBuffer;
	memCpyBanked(output->destination, b6V3DecodeOutputBuffer, output->bank, amount);
	output->destination += amount;
	output->next = b6V3DecodeOutputBuffer;
	return TRUE;
}
#ifndef __CC65__
static boolean b6WriteBankedByte(void* context, byte value)
{
	B6BankedOutput* output = (B6BankedOutput*)context;
	if (!output->remaining) return FALSE;
	*output->next++ = value;
	if (!--output->remaining || output->next == b6V3DecodeOutputBuffer + LOCAL_WORK_AREA_SIZE)
		return b6FlushBankedOutput(output);
	return TRUE;
}
#endif
#pragma code-name (pop)

/* The expanded body and both publication destinations have independent owners. */
static void b6CopyBankedRange(byte* destination, byte destinationBank,
	byte* source, byte sourceBank, unsigned int size)
{
	unsigned int amount;
	if (destinationBank == sourceBank)
	{
		memCpyBanked(destination, source, sourceBank, size);
		return;
	}
	while (size)
	{
		amount = size;
		if (amount > LOCAL_WORK_AREA_SIZE) amount = LOCAL_WORK_AREA_SIZE;
		memCpyBanked(GOLDEN_RAM_WORK_AREA, source, sourceBank, amount);
		memCpyBanked(destination, GOLDEN_RAM_WORK_AREA, destinationBank, amount);
		source += amount;
		destination += amount;
		size -= amount;
	}
}

static byte* b6ReadAndConvertV3Body(unsigned int compressedSize, unsigned int totalSize,
	byte pictureFlag, byte* bank)
{
	byte* result;
	B6CompressedInput input;
	B6BankedOutput output;
	boolean noMemory = FALSE;
	boolean decoded;
	if (totalSize > LARGE_SIZE)
	{
		b6ResourceLoadStatus = B6_RESOURCE_LOAD_CAPACITY_LIMIT;
		return NULL;
	}
	result = b10TryBankedAlloc((int)totalSize, bank);
	if (!result)
	{
		b6ResourceLoadStatus = B6_RESOURCE_LOAD_NO_MEMORY;
		return NULL;
	}
	/* Success flushes exactly totalSize bytes. Failure discards the allocation. */
	input.remaining = compressedSize;
	input.next = b6V3DecodeInputBuffer;
	input.end = b6V3DecodeInputBuffer;
	output.destination = result;
	output.bank = *bank;
	output.remaining = totalSize;
	output.next = b6V3DecodeOutputBuffer;
	if (pictureFlag)
	{
		decoded = b6ExpandAGIv3Picture(b6ReadCompressedByte, &input, compressedSize,
			b6WriteBankedByte, &output, totalSize);
	}
	else
	{
		decoded = b6ExpandAGIv3LZW(b6ReadCompressedByte, &input, compressedSize,
			b6WriteBankedByte, &output, totalSize, &noMemory);
	}
	if (!decoded)
	{
		b10BankedDealloc(result, *bank);
		if (b6ResourceLoadStatus == B6_RESOURCE_LOAD_OK)
		{
			b6ResourceLoadStatus = noMemory ? B6_RESOURCE_LOAD_NO_MEMORY : B6_RESOURCE_LOAD_INVALID_RESOURCE;
		}
		return NULL;
	}
	return result;
}
#pragma code-name (pop)

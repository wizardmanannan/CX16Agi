#include <assert.h>
#include <stdio.h>
#include <string.h>
#include "../../paletteManager.h"

extern byte bFTextPalette(unsigned pair);
extern const unsigned* gamePaletteForId(const char*);
unsigned writes, vram[256];
#define PORT(n) (*(volatile unsigned char*)(0x9F20 + (n)))

static const unsigned ega[] = {
    0x000,0x00A,0x0A0,0x0AA,0xA00,0xA0A,0xA50,0xAAA,
    0x555,0x55F,0x5F5,0x5FF,0xF55,0xF5F,0xFF5,0xFFF
};
static const char* const games[] = {
    "KQ1","KQ2","KQ3","KQ4","SQ1","SQ2","LSL1",
    "PQ","GR","MH1","MH2","BC","MG","DD"
};
static const char* const fallback[] = {
    "AGID","DEMO","XMAS","XM86","UNKNOWN","","KQ","KQ1X","kq1","LLLLLX","CX","KQ5","SQ2X","S","M","P","Z",0
};
#define COUNT(a) (sizeof(a) / sizeof((a)[0]))

/* Squared distance in the X16's native RGB444 grid. EGA's nearest
 * pair is red and brown, five green steps apart. This catches colors
 * collapsing after quantization, not how pleasing a scene looks. */
static unsigned separation(unsigned a, unsigned b)
{
    int r = (int)(a >> 8) - (int)(b >> 8);
    int g = (int)((a >> 4) & 15) - (int)((b >> 4) & 15);
    int blue = (int)(a & 15) - (int)(b & 15);
    return r*r + g*g + blue*blue;
}

static void checkGrades(void)
{
    unsigned i, j, k;
    const unsigned minimum = separation(ega[4], ega[6]);
    const unsigned* p;
    for (i = 0; i < COUNT(fallback); ++i)
        assert(!memcmp(gamePaletteForId(fallback[i]), ega, sizeof ega));
    assert(gamePaletteForId("KQ4D") == gamePaletteForId("KQ4"));
    assert(gamePaletteForId("LLLLL") == gamePaletteForId("LSL1"));
    assert(gamePaletteForId("PQ1") == gamePaletteForId("PQ"));
    assert(gamePaletteForId("MUMG") == gamePaletteForId("MG"));
    assert(gamePaletteForId("DDP") == gamePaletteForId("DD"));
    for (i = 0; i < COUNT(games); ++i) {
        p = gamePaletteForId(games[i]);
        assert(p[0] == 0 && p[15] == 0xFFF && p[8] < p[7]);
        assert(memcmp(p, ega, sizeof ega));
        for (j = 0; j < i; ++j)
            assert(memcmp(p, gamePaletteForId(games[j]), sizeof ega));
        for (j = 0; j < 16; ++j) {
            assert(p[j] <= 0xFFF);
            for (k = 0; k < j; ++k) {
                if (separation(p[k], p[j]) < minimum) {
                    printf("%s indices %u and %u too close: %03X %03X\n",
                           games[i], k, j, p[k], p[j]);
                    assert(0);
                }
            }
        }
        for (j = 1; j <= 5; ++j)
            for (k = 0; k < 12; k += 4)
                assert(((p[j+8] >> k) & 15) >= ((p[j] >> k) & 15));
    }
}

static void checkUploads(void)
{
    unsigned i, j;
    PaletteGetResult result;
    const unsigned* p;
    memset(vram, 0xCC, sizeof vram);
    PORT(0) = 37;
    PORT(1) = 42;
    PORT(2) = 0x20;
    PORT(5) = 3;
    bFSetGamePalette("UNKNOWN");
    assert(!writes);
    bFSetGamePalette("KQ1");
    assert(writes == 32 && vram[1] == 0x126 && vram[10] == 0x9E4);
    bFInitPaletteManager();
    for (i = 0; i < 12; ++i) {
        assert(bFGetPalette(i == 4 ? 16 + 0xF3 : i+1, &result) == 4+i);
        assert(result == Allocated);
    }
    assert(bFGetPalette(3, &result) == 6 && result == AlreadyAllocated);
    assert(bFGetPalette(16 + 0xF3, &result) == 8 && result == AlreadyAllocated);
    assert(bFGetPalette(0, &result) == 0 && result == AlreadyAllocated);
    assert(bFGetPalette(13, &result) == 0 && result == FailToAllocate);
    assert(writes == 32 + 11*32 + 4);
    assert(vram[6*16+3] == 0 && vram[6*16+1] == 0x126);
    assert(vram[8*16+2] == vram[3]);
    writes = 0;
    bFSetGamePalette("PQ");
    p = gamePaletteForId("PQ1");
    assert(writes == 32 + 11*32 + 4);
    assert(!memcmp(vram, p, sizeof ega));
    for (i = 16; i < 64; ++i) assert(vram[i] == 0xCCCC);
    for (i = 0; i < 12; ++i) {
        for (j = 0; j < 16; ++j) {
            unsigned expected = j == i+1 ? 0 : p[j];
            if (i == 4) expected = j == 1 ? p[15] : j == 2 ? p[3] : 0xCCCC;
            assert(vram[(4+i)*16+j] == expected);
        }
    }
    writes = 0;
    bFSetGamePalette("PQ1");
    assert(!writes);
    bFSetGamePalette(0);
    assert(!memcmp(vram, ega, sizeof ega));
    bFRemoveLastPalette();
    assert(bFGetPalette(13, &result) == 15 && result == Allocated);
    bFInitPaletteManager();
    bFRemoveLastPalette();
    assert(bFGetPalette(1, &result) == 4 && result == Allocated);
    assert(bFTextPalette(0x0F03) == 5);
    assert(vram[5*16+1] == ega[15] && vram[5*16+2] == ega[3]);
    assert(bFGetPalette(0x103, &result) == 5 && result == AlreadyAllocated);
    assert(bFTextPalette(0x0003) == 6);
    assert(vram[6*16+1] == ega[0] && vram[6*16+2] == ega[3]);
    assert(PORT(0) == 37 && PORT(1) == 42 && PORT(2) == 0x20 && PORT(5) == 3);
}

int main(void)
{
    checkGrades();
    checkUploads();
    puts("Game palette tests passed");
    return 0;
}

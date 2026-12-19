#include <assert.h>
#include <stdio.h>
#include <sim65.h>
#include "../../keyboard.h"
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

unsigned char bitmap[168*160], attrs[24];
extern void bFBeforeOverlay(void);
extern void bFNextMode(void);
extern void bFScene(byte picture);
extern void bFMode(byte mode);
extern void bFFrame(void);

extern byte edgeMask(unsigned runs);

static unsigned long cycles(void)
{
    peripherals.counter.select = COUNTER_SELECT_CLOCKCYCLE_COUNTER;
    peripherals.counter.latch = 0;
    return peripherals.counter.value32[0];
}

static void checkScenes(void)
{
    unsigned i, warm;
    unsigned long start, baseline, enhanced, plus;
    assert(KEY_F11 == 0x16); /* CX16 CH_F11 */
    bFInitPaletteManager();
    bFSetGamePalette("KQ3");
    bFMode(0);
    start = cycles();
    bFScene(7);
    baseline = cycles() - start;
    assert(!memcmp(vram, ega, sizeof ega));
    bFMode(1);
    start = cycles();
    bFScene(7);
    enhanced = cycles() - start;
    assert(vram[15] == 0);
    for (i = 0; i < 12; ++i) bFFrame();
    assert(!memcmp(vram, gamePaletteForId("KQ3"), sizeof ega));
    bitmap[0] = bitmap[1] = bitmap[160] = 0x22;
    bitmap[161] = 0xAA;
    bitmap[162] = 0;
    bitmap[26879] = 0xFF;
    bFNextMode();
    assert(bitmap[161] == 0x2A);
    /* Previous row starts one pixel farther right than this one. */
    assert(edgeMask(0x0403) == 0x0F);
    assert(edgeMask(0x0303) == 0xFF);
    assert(edgeMask(0x0803) == 0xFF);
    assert(bitmap[162] == 0 && bitmap[26879] == 0xFF);
    start = cycles();
    bFScene(7);
    plus = cycles() - start;
    printf("sim65 picture 7 setup cycles (mock ports) classic %lu enhanced %lu plus %lu\n",
           baseline, enhanced, plus);
    for (i = 0; i < 16; ++i) bFFrame();
    assert(attrs[2] == 24 && attrs[3] == 1 && attrs[4] == 166);
    assert(attrs[6] == 8 && attrs[7] == 16);
    assert(attrs[8] == 0x73 && attrs[16] == 0x73);
    bFBeforeOverlay();
    assert(bitmap[161] == 0xAA);
    warm = vram[6];
    assert(warm != gamePaletteForId("KQ3")[6]);
    bFScene(9);
    for (i = 0; i < 8; ++i) bFFrame();
    assert(vram[15] == 0x77F);
    for (i = 8; i < 16; ++i) bFFrame();
    assert(vram[6] != warm);
    /* A ripple needs actual water at its anchor, even in a coastal room. */
    bFScene(20);
    for (i = 0; i < 18; ++i) bFFrame();
    assert(attrs[14] == 0 && attrs[22] == 0);
    memset(bitmap + 120*160 + 40, 0x33, 24);
    bFScene(20);
    for (i = 0; i < 18; ++i) bFFrame();
    assert(attrs[14] == 8 && attrs[12] == 156);
    assert(attrs[8] == 0x76);
    for (i = 0; i < 8; ++i) bFFrame();
    assert(attrs[8] == 0x7D);
    bFBeforeOverlay();
    memset(bitmap + 120*160 + 40, 0, 24);
    assert(attrs[14] == 0);
    bFAfterOverlay();
    bFFrame();
    assert(attrs[14] == 0 && bitmap[161] == 0x2A);
    assert(vram[15] == 0xFFF);
    /* A flame on the far right must rise without wrapping to the left. */
    memset(bitmap + 80*160 + 144, 0x44, 10);
    bFScene(6);
    for (i = 0; i < 18; ++i) bFFrame();
    assert(attrs[14] == 8 && attrs[11] == 1);
    warm = attrs[12];
    for (i = 0; i < 8; ++i) bFFrame();
    assert(attrs[12] < warm && attrs[8] == 0x7B);
    memset(bitmap + 88*160 + 144, 0x22, 10);
    bFScene(19);
    for (i = 0; i < 18; ++i) bFFrame();
    assert(attrs[14] == 8 && attrs[11] == 1);
    warm = attrs[10];
    for (i = 0; i < 8; ++i) bFFrame();
    assert(attrs[8] == 0x7C);
    assert(attrs[10] != warm);
    /* Original simulated setup cost on this sparse picture. */
    assert(plus < 1444677UL);
    bFScene(70);
    for (i = 0; i < 16; ++i) bFFrame();
    assert(attrs[8] == 0x78);
    warm = vram[1];
    for (; i < 128; ++i) bFFrame();
    assert(vram[1] != warm);
    for (; i < 136; ++i) bFFrame();
    assert(vram[1] == warm);
    bFScene(45);
    for (i = 0; i < 16; ++i) bFFrame();
    assert(attrs[6] == 0 && attrs[8] == 0x77);
    assert(vram[1] == 0x117);
    bFScene(46);
    for (i = 0; i < 8; ++i) bFFrame();
    assert(vram[15] == 0xF77); /* red arrives before the other channels */
    for (i = 8; i < 16; ++i) bFFrame();
    assert(vram[1] == 0x227);
    bFScene(47);
    for (i = 0; i < 16; ++i) bFFrame();
    assert(vram[1] == 0x218);
    bFSetGamePalette("KQ3");
    bFFrame();
    assert(vram[1] == 0x218);
    bFSetGamePalette("SQ1");
    assert(attrs[14] == 0 && attrs[22] == 0);
    assert(bitmap[161] == 0xAA);
    /* Picture numbers are local to the game. SQ1 has no KQ3 sunrise. */
    bFScene(46);
    for (i = 0; i < 8; ++i) bFFrame();
    assert(vram[15] == 0x777);
    bFNextMode();
    assert(edgeMask(0x0403) == 0xFF);
    assert(attrs[6] == 0 && attrs[14] == 0 && attrs[22] == 0);
    assert(!memcmp(vram, ega, sizeof ega));
    bFNextMode();
    bFSetGamePalette("SQ1");
    bFScene(7);
    for (i = 0; i < 12; ++i) bFFrame();
    assert(!memcmp(vram, gamePaletteForId("SQ1"), sizeof ega));
}

int main(void)
{
    checkGrades();
    checkUploads();
    checkScenes();
    puts("Game palette tests passed");
    return 0;
}

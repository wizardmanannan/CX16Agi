#include <assert.h>
#include <stdio.h>
#include <stdlib.h>
#include <sim65.h>
#include "../../keyboard.h"
#include <string.h>
#include "../../paletteManager.h"

extern byte bFTextPalette(unsigned pair);
extern const unsigned* gamePaletteForId(const char*);
unsigned writes, vram[256];
volatile byte ports[6];
#define PORT(n) ports[n]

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

/* Preserve at least 60% of strong EGA light/dark boundaries. The weights
 * approximate luma in tenths of one RGB444 level, without floating point. */
static int brightness(unsigned color)
{
    return 3*(color >> 8) + 6*((color >> 4) & 15) + (color & 15);
}

static void checkBoundary(const unsigned* palette, byte a, byte b)
{
    int original = brightness(ega[a]) - brightness(ega[b]);
    int graded = brightness(palette[a]) - brightness(palette[b]);
    if ((original >= 40 && graded*5 < original*3) ||
        (original <= -40 && graded*5 > original*3))
        fprintf(stderr, "contrast %x/%x (%03x/%03x) %d vs %d\n",
                a, b, palette[a], palette[b], graded, original);
    if (original >= 40) assert(graded * 5 >= original * 3);
    if (original <= -40) assert(graded * 5 <= original * 3);
}

/* Adjacent color pairs from the reference scenes. Retain the cases even
 * on hosts without the external screenshots. */
static void checkReadability(void)
{
    static const struct { const char* id; byte pair; } edges[] = {
        {"KQ1",0x34}, {"KQ2",0x18}, {"KQ3",0x34}, {"KQ3",0x79},
        {"KQ3",0xCE}, {"KQ4",0x9A}, {"BC",0x34}, {"BC",0x7E},
        {"GR",0x18}, {"GR",0x9E}, {"GR",0xCE}, {"GR",0x7E},
        {"MH1",0x7E}, {"MH2",0x9A}, {"MG",0x18}, {"MG",0x34},
        {"MG",0x79}, {"MG",0x9E}
    };
    byte i;
    for (i = 0; i < COUNT(edges); ++i)
        checkBoundary(gamePaletteForId(edges[i].id), edges[i].pair >> 4, edges[i].pair & 15);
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
    assert(writes == 64 + 11*32 + 4);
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
extern void guardFrame(void);

extern byte edgeMask(unsigned runs);
extern unsigned scanContour(byte start);

static unsigned long cycles(void)
{
    peripherals.counter.select = COUNTER_SELECT_CLOCKCYCLE_COUNTER;
    peripherals.counter.latch = 0;
    return peripherals.counter.value32[0];
}

/* Small, deliberately irregular view records exercise the production offsets. */
byte offsetOfFlags = 3, offsetOfXPos = 0, offsetOfYPos = 1, offsetOfXSize = 2;
byte offsetOfPriority = 5, sizeOfViewTab = 7, offsetOfCurrentView = 6, water;
byte viewtab[20*32] = {140,130,8,1,0,10};
byte patterns[512];
byte ground = 0x44, mirrorPhase;

static void checkAutomatic(void)
{
    unsigned i, j;
    const unsigned* base;
    PaletteGetResult result;
    bFInitPaletteManager();
    bFSetGamePalette("KQ1");
    bFMode(2);
    assert(bFGetPalette(4, &result) == 4);
    base = gamePaletteForId("KQ1");
    memset(bitmap, 0x22, sizeof bitmap);
    memset(bitmap, 0x99, 160 * 48);
    bFScene(81);
    for (i = 0; i < 18; ++i) bFFrame();
    assert(vram[2] == base[2] + 0x10);
    assert(vram[66] == base[2]);
    assert(vram[10] != base[10] && vram[8] != base[8]);
    assert(attrs[14] == 8 && attrs[8] == 0x75);
    bFBeforeOverlay();
    memset(bitmap, 0x33, sizeof bitmap);
    memset(bitmap, 0x99, 160 * 48);
    bFAfterOverlay();
    assert(vram[2] == base[2] && vram[3] == base[3]);
    /* Same histogram, cyan above the horizon only. Don't turn sky into sea. */
    bFBeforeOverlay();
    memset(bitmap, 0x33, sizeof bitmap);
    memset(bitmap + 160*112, 0x99, 160*56);
    bFAfterOverlay();
    assert(!memcmp(vram, base, sizeof ega));
    bFBeforeOverlay();
    memset(bitmap, 0x33, sizeof bitmap);
    memset(bitmap, 0x99, 160*48);
    bFAfterOverlay();
    for (i = 0; i < 32; ++i) bFFrame();
    assert(!attrs[14] && !attrs[22]); /* cyan surface without water priority */
    bFBeforeOverlay();
    ground = 0x33;
    bFAfterOverlay();
    for (i = 0; i < 32; ++i) bFFrame();
    assert(vram[3] == base[3] + 1);
    assert(attrs[14] == 8 && attrs[8] == 0x76);
    ground = 0x44;
    memset(bitmap, 0, sizeof bitmap);
    bitmap[160] = 0x22;
    bitmap[161] = 0xAA;
    bitmap[162] = 0x22;
    memset(bitmap+320, 0x22, 8);
    /* A red detail against green is a protected edge, even on a step. */
    bitmap[330] = 0x22;
    bitmap[331] = 0xCC;
    bitmap[489] = 0x22;
    bitmap[490] = bitmap[491] = 0xCC;
    memset(bitmap+480, 0x22, 3);
    memset(bitmap+483, 0x33, 5);
    /* Reverse slope, a single bright inset, vertical pinstripes. */
    memset(bitmap+352, 0x22, 3);
    memset(bitmap+355, 0x33, 6);
    memset(bitmap+512, 0x22, 4);
    memset(bitmap+516, 0x33, 5);
    memset(bitmap+365, 0x22, 6);
    bitmap[370] = 0x33;
    memset(bitmap+525, 0x22, 4);
    bitmap[529] = 0x33;
    for (i = 52; i < 60; ++i)
        bitmap[320+i] = bitmap[480+i] = i & 1 ? 0xAA : 0x22;
    for (i = 0; i < 160; ++i) {
        bitmap[640+i] = i & 1 ? 0x22 : 0xAA;
        bitmap[800+i] = i & 1 ? 0xAA : 0x22;
    }
    bFScene(81);
    for (i = 0; i < 160; ++i)
        assert(bitmap[800+i] == (i & 1 ? 0xAA : 0x22));
    assert(bitmap[516] == 0x23);
    assert(bitmap[529] == 0x33);
    for (i = 52; i < 60; ++i)
        assert(bitmap[480+i] == (i & 1 ? 0xAA : 0x22));
    assert(bitmap[490] == 0xCC);
    assert(bitmap[483] == 0x33); /* straight ledge, not a one-pixel step */
    assert(bitmap[161] == 0xAA); /* single-pixel highlight */
    for (i = 0; i < 18; ++i) bFFrame();
    assert(!memcmp(vram, base, sizeof ega));
    assert(attrs[14] == 0);
    assert(patterns[0] == 8 && patterns[31] == 0 && patterns[33] == 8);
    assert(patterns[416] == 0x40 && patterns[447] == 0);
    viewtab[2] = 3;
    bFFrame();
    assert(attrs[6] == 8 && attrs[7] == 0);
    viewtab[2] = 8;
    ground = 0x34; /* At x=144 the high priority nibble is water. */
    bFFrame();
    assert(!attrs[6]);
    viewtab[0] = 141;
    bFFrame();
    assert(attrs[6] == 8);
    viewtab[0] = 140;
    ground = 0xF4;
    bFFrame();
    assert(!attrs[6]);
    ground = 0x44;
    water = 1;
    viewtab[14] = 40;
    viewtab[15] = 80;
    viewtab[16] = 6;
    viewtab[17] = 1;
    bFFrame();
    assert(!attrs[6] && attrs[14] == 8 && attrs[10] == 82);
    water = 0;
    viewtab[6] = 89;
    bFFrame();
    assert(!attrs[6] && attrs[14] == 8);
    viewtab[6] = 91;
    bFFrame();
    assert(!attrs[6]);
    viewtab[6] = 26;
    viewtab[17] = 5;
    viewtab[19] = 15;
    bFFrame();
    assert(attrs[6] == 8 && attrs[14] == 0);
    viewtab[17] = 1;
    viewtab[18] = 1;
    bFFrame();
    assert(attrs[14] == 0);
    viewtab[6] = 0;
    /* A foreground actor should win the two free slots over a distant one. */
    viewtab[18] = 0;
    viewtab[7] = 10; viewtab[8] = 20; viewtab[9] = 6; viewtab[10] = 1;
    viewtab[21] = 60; viewtab[22] = 140; viewtab[23] = 8; viewtab[24] = 1;
    bFFrame();
    assert(attrs[12] == 176 && attrs[20] == 116);
    viewtab[22] = 167;
    bFFrame();
    assert(attrs[12] == 116 && attrs[20] == 56);
    memset(viewtab + 7, 0, sizeof viewtab - 7);
    sizeOfViewTab = 32;
    viewtab[19*32] = 75;
    viewtab[19*32+1] = 109;
    viewtab[19*32+2] = 8;
    viewtab[19*32+3] = 1;
    bFFrame();
    assert(attrs[14] == 8 && attrs[12] == 145 && !attrs[22]);
    assert(attrs[8] == 0x7E && attrs[15] == 16);
    assert(patterns[448] == 0 && patterns[450] == 8 && patterns[511] == 0);
    memset(viewtab+7, 0, sizeof viewtab-7);
    sizeOfViewTab = 7;
    assert(bFGetPalette(0, &result) == 5 && result == Allocated);
    assert(bFGetPalette(0, &result) == 5 && result == AlreadyAllocated);
    bFScene(1);
    for (i = 0; i < 16; ++i) bFFrame();
    assert(vram[1] != base[1] && !memcmp(vram+80, base, sizeof ega));
    bFMode(0);
    assert(!memcmp(vram, ega, sizeof ega));
    for (i = 0; i < 3; ++i) assert(!attrs[6+i*8]);
    for (j = 0; j < sizeof bitmap; ++j)
        assert((bitmap[j] & 15) == (bitmap[j] >> 4));
}

static void checkCoastAndMine(void)
{
    unsigned i, j, k, held[16];
    unsigned long start, elapsed = 0;
    memset(bitmap, 0x44, sizeof bitmap);
    bFInitPaletteManager();
    bFSetGamePalette("KQ2");
    bFMode(2);
    for (i = 1; i <= 43; i += 7) {
        bFScene(i);
        for (j = 0; j < 16; ++j) bFFrame();
        assert(vram[1] == 0x127 && vram[3] == 0x0BC);
        for (j = 1; j < 16; ++j)
            for (k = 0; k < j; ++k) assert(separation(vram[j], vram[k]) >= 25);
    }
    for (i = 97; i <= 98; ++i) {
        viewtab[6] = i;
        bFFrame();
        assert(!attrs[6]);
    }
    viewtab[6] = 104;
    bFFrame();
    assert(!attrs[6]);
    viewtab[6] = 0;
    bFFrame();
    assert(attrs[6] == 8);
    bFScene(2);
    assert(vram[1] == 0x127 && vram[15] == 0xFFF);
    writes = 0;
    for (i = 1; i <= 12; ++i) {
        memcpy(held, vram, sizeof held);
        start = cycles();
        bFFrame();
        elapsed += cycles() - start;
        assert(vram[15] == 0xFFF && vram[0] == 0);
        assert(vram[1] == (i < 12 ? 0x127 : 0x128));
        assert(vram[3] == (i < 3 ? 0x0BC : 0x0AB));
        if (i % 3) assert(!memcmp(held, vram, sizeof held));
    }
    printf("sim65 coast crossfade %lu cycles, %u palette bytes\n", elapsed, writes);
    /* Previously 83,216 cycles and 384 bytes over the same 12 IRQs. */
    assert(writes == 4 * 32);
    assert(elapsed < 55000UL);
    assert(!memcmp(vram, gamePaletteForId("KQ2"), sizeof ega));
    bFSetGamePalette("GR");
    bFScene(193);
    for (i = 0; i < 16; ++i) bFFrame();
    assert(vram[6] == 0xC82 && vram[14] == 0xFE7);
    for (j = 1; j < 16; ++j)
        for (k = 0; k < j; ++k) assert(separation(vram[j], vram[k]) >= 25);
    bFMode(0);
}

static void checkDaventry(void)
{
    static const byte scenes[][14] = {
        {1,2}, {3,14,24,30,34,38}, {4,5,7,8,17,18,20,23,26,32,33,42,43},
        {50,51,66,67,68,69,74}, {54,55}, {56,57,60,61,64,80}, {12}, {81}
    };
    static const unsigned blue[] = {0x137, 0x126, 0x138, 0x116, 0x227, 0x249, 0x137, 0x126};
    byte i, n, pic, tick, a, b;
    bFInitPaletteManager();
    bFSetGamePalette("KQ1");
    bFMode(2);
    for (i = 0; i < COUNT(scenes); ++i) {
        for (n = 0; scenes[i][n]; ++n) {
            pic = scenes[i][n];
            memset(bitmap, 0x22, sizeof bitmap);
            memset(bitmap, 0x99, 160*48);
            bFScene(pic);
            for (tick = 0; tick < 18; ++tick) bFFrame();
            assert(vram[1] == blue[i]);
            assert(vram[0] == 0 && vram[15] == 0xFFF);
            for (a = 1; a < 16; ++a)
                for (b = 0; b < a; ++b)
                    assert(separation(vram[a], vram[b]) >= 25);
            if (i == 1) assert(vram[3] == 0x098 && attrs[14] == 8 && attrs[8] == 0x75);
            if (i == 5) assert(vram[2] == 0x195 && !attrs[14]);
            if (pic == 12) assert(vram[10] == 0x8D5 && vram[7] == 0xCCB);
            if (pic == 81) assert(vram[2] == 0x1A3);
        }
    }
    bFMode(0);
}

static void checkScenes(void)
{
    unsigned i, warm;
    unsigned long start, baseline, enhanced, plus;
    PaletteGetResult result;
    assert(KEY_F11 == 0x16); /* CX16 CH_F11 */
    patterns[511] = 0xA5; /* stale VRAM before a palette manager reset */
    bFInitPaletteManager();
    bFSetGamePalette("KQ3");
    assert(bFGetPalette(4, &result) == 4);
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
    for (i = 0; i < 12; ++i) {
        warm = vram[15];
        guardFrame();
        assert(vram[15] > warm);
        assert(vram[0] == 0);
    }
    assert(!memcmp(vram, gamePaletteForId("KQ3"), sizeof ega));
    bitmap[0] = bitmap[1] = bitmap[160] = 0x22;
    bitmap[161] = 0xAA;
    bitmap[162] = 0;
    bitmap[26879] = 0xFF;
    assert(patterns[511] == 0xA5); /* no effects uploaded yet */
    bFNextMode();
    assert(bitmap[161] == 0x2A);
    assert(patterns[511] == 0);
    /* Previous row starts one pixel farther right than this one. */
    assert(edgeMask(0x0110) == 0x0F); /* opaque first run has no inset */
    assert(edgeMask(0x100F) == 0xFF); /* previous opaque row */
    assert(edgeMask(0x0403) == 0x0F);
    assert(edgeMask(0x0503) == 0x0F); /* two-pixel diagonal step */
    assert(edgeMask(0x0603) == 0xFF); /* abrupt silhouette change */
    assert(edgeMask(0x0303) == 0xFF);
    assert(edgeMask(0x0803) == 0xFF);
    assert(bitmap[162] == 0 && bitmap[26879] == 0xFF);
    /* Mark one padding byte to detect redundant VERA uploads. */
    patterns[511] = 0x5A;
    start = cycles();
    bFScene(7);
    plus = cycles() - start;
    printf("sim65 picture 7 setup cycles (mock ports) classic %lu enhanced %lu plus %lu\n",
           baseline, enhanced, plus);
    for (i = 0; i < 16; ++i) guardFrame();
    assert(attrs[2] == 24 && attrs[3] == 1 && attrs[4] == 166);
    assert(attrs[6] == 8 && attrs[7] == 16);
    assert(attrs[8] == 0x73 && attrs[16] == 0x73);
    /* Flight modes can change before AGI updates the actor priority. */
    viewtab[6] = 25;
    bFFrame();
    assert(attrs[6] == 0);
    viewtab[6] = 26;
    bFFrame();
    assert(attrs[6] == 0);
    viewtab[6] = 0;
    bFFrame();
    assert(attrs[6] == 8);
    start = cycles();
    bFBeforeOverlay();
    start = cycles() - start;
    printf("sim65 picture 7 restore %lu cycles\n", start);
    assert(bitmap[161] == 0xAA && bitmap[26879] == 0xFF);
    assert(patterns[511] == 0x5A);
    patterns[511] = 0;
    /* Sparse restore was 1,164,920 cycles, then 674,528 with bulk writes.
       Only the row with the reconstructed tip needs a VERA pass. */
    assert(start < 17648UL); /* Previous single-row restore cost. */
    warm = vram[6];
    assert(warm != gamePaletteForId("KQ3")[6]);
    bFScene(9);
    assert(vram[64+6] == gamePaletteForId("KQ3")[6]);
    for (i = 0; i < 8; ++i) bFFrame();
    assert(vram[15] == 0x88F);
    for (i = 8; i < 16; ++i) bFFrame();
    assert(vram[6] != warm);
    /* A ripple needs actual water at its anchor, even in a coastal room. */
    start = cycles();
    bFScene(20);
    baseline = cycles() - start;
    for (i = 0; i < 16; ++i) guardFrame();
    start = cycles();
    bFFrame();
    enhanced = cycles() - start;
    bFFrame();
    printf("empty coast setup %lu steady IRQ %lu cycles\n", baseline, enhanced);
    /* Baseline 982195 setup, 2824 steady. Allow for branch page crossings. */
    assert(baseline < 920000UL && enhanced < 2300UL);
    assert(attrs[14] == 0 && attrs[22] == 0);
    /* The dark moat reaches the last sampled row. */
    memset(bitmap + 160*160 + 80, 0x11, 20);
    ground = 0x33;
    bFScene(20);
    for (i = 0; i < 18; ++i) bFFrame();
    assert(attrs[14] == 8 && attrs[12] == 196);
    ground = 0x44;
    bFScene(20);
    for (i = 0; i < 18; ++i) bFFrame();
    assert(!attrs[14]);
    memset(bitmap + 160*160 + 80, 0, 20);
    viewtab[7] = 44;
    viewtab[8] = 122;
    viewtab[9] = 8;
    viewtab[10] = 1;
    bFFrame();
    assert(attrs[14] == 8 && attrs[12] == 158 && !attrs[22]);
    memset(bitmap + 120*160 + 40, 0x33, 24);
    bFScene(20);
    for (i = 0; i < 18; ++i) bFFrame();
    assert(attrs[14] == 8 && attrs[12] == 156);
    assert(attrs[8] == 0x76 && attrs[15] == 1);
    assert(attrs[22] == 8 && attrs[20] == 158);
    memset(viewtab+7, 0, 7);
    warm = vram[20];
    for (i = 0; i < 8; ++i) bFFrame();
    assert(attrs[8] == 0x7D && vram[20] != warm);
    warm = attrs[10];
    for (i = 0; i < 24; ++i) bFFrame();
    assert(attrs[10] > warm && attrs[10] <= 84 && !attrs[22]);
    assert(vram[17] == 0x123 && vram[18] == 0xFEC && vram[19] == 0xA42);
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
    assert(plus < 427628UL); /* Half of 855,255 at 95faf78df4. */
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
    assert(vram[15] == 0xF88); /* red arrives before the other channels */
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
    assert(vram[15] == 0x888);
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

/* Replay the same Classic bitmap through the assembled scene entry points.
 * X16 -dump V begins with VRAM. No files are created by the test. */
static unsigned colors[3][16];
static byte row[320*3];
static unsigned long setup[3], frame[3], peak[3];

static void capture(byte pic)
{
    byte mode, i;
    unsigned long start;
    for (mode = 0; mode < 3; ++mode) {
        start = cycles();
        if (!mode) bFScene(pic);
        else bFNextMode();
        setup[mode] = cycles() - start;
        peak[mode] = 0;
        for (i = 0; i < 16; ++i) {
            start = cycles();
            bFFrame();
            start = cycles() - start;
            if (start > peak[mode]) peak[mode] = start;
        }
        start = cycles();
        bFFrame();
        frame[mode] = cycles() - start;
        memcpy(colors[mode], vram, sizeof ega);
    }
    assert(!memcmp(colors[0], ega, sizeof ega));
}

static void compareGames(void)
{
    static const byte fill[] = {2,3,6,7,1,5,0};
    static const signed char delta[] = {16,1,16,1,1,1,-1};
    unsigned i, j, index, c, k;
    for (i = 0; i < COUNT(games); ++i) {
        bFMode(0);
        bFSetGamePalette(games[i]);
        for (index = 0; index < COUNT(fill); ++index) {
            c = fill[index];
            memset(bitmap, c*17, sizeof bitmap);
            memset(bitmap, 0x88, 160*48);
            ground = c == 3 ? 0x33 : 0x44;
            capture(81);
            assert(!memcmp(colors[1], gamePaletteForId(games[i]), sizeof ega));
            if (index==0 && !strcmp(games[i],"SQ2")) assert(colors[2][10]==0x8F3);
            if (index==6 && !strcmp(games[i],"SQ1")) assert(colors[2][9]==0x58F);
            if (index==4 && !strcmp(games[i],"LSL1")) assert(colors[2][13]==0xF6E);
            if (index==4 && !strcmp(games[i],"KQ4")) {
                checkBoundary(colors[2], 12, 11);
                assert(colors[2][5]==0x92A);
            }
            if (!c) c = 8;
            if (index==6 && !strcmp(games[i],"MH1")) assert(colors[2][9]==0x47D);
            if (index==6 && !strcmp(games[i],"MH2")) assert(colors[2][9]==0x48E);
            if (index==0 && !strcmp(games[i],"BC")) assert(colors[2][10]==0x8E3);
            if (index==3 && !strcmp(games[i],"PQ")) assert(colors[2][7]==0xBCC);
            else if (index==2 && !strcmp(games[i],"MG")) assert(colors[2][6]==0xB82);
            else if (index==1 && !strcmp(games[i],"DD")) assert(colors[2][3]==0x0AB);
            else assert(colors[2][c] == colors[1][c] + delta[index]);
            assert(!colors[2][0] && colors[2][15] == 0xFFF);
            c = 0;
            for (j = 1; j < 15; ++j)
                if (colors[2][j] != colors[1][j]) ++c;
            assert(c >= 3);
            if(frame[2]>=4000UL || peak[2]>=9000UL)
                printf("%s treatment %u frame %lu peak %lu\n",games[i],index,frame[2],peak[2]);
            assert(frame[2] < 4000UL && peak[2] < 9000UL);
            for (j = 1; j < 16; ++j)
                for (k = 0; k < j; ++k)
                    assert(separation(colors[2][j], colors[2][k]) >= 25);
            if (index+1 < COUNT(fill)) bFMode(0);
        }
    }
}

static int compareDump(const char* gameId, const char* picture, const char* path, byte outputMode)
{
    unsigned x, y, m, n, offset, color;
    byte pair;
    FILE* f;
    char* end;
    unsigned long pic = strtoul(picture, &end, 10);
    if (!pic || *end || pic > 255 || !memcmp(gamePaletteForId(gameId), ega, sizeof ega))
        return 1;
    f = fopen(path, "rb");
    if (!f) return 1;
    if (fseek(f, 0x1680L, SEEK_SET) || fread(bitmap, 1, sizeof bitmap, f) != sizeof bitmap) {
        fclose(f);
        return 1;
    }
    for (n = 0; n < sizeof bitmap; ++n) {
        if ((bitmap[n] >> 4) != (bitmap[n] & 15)) {
            fclose(f);
            return 1;
        }
    }
    bFInitPaletteManager();
    bFSetGamePalette(gameId);
    bFMode(0);
    capture((byte)pic);
    /* Check every restored pixel against the recording, including black
     * outlines. A changed half-pixel may borrow only its left neighbour. */
    assert(!fseek(f, 0x1680L, SEEK_SET));
    for (y = 0; y < 168; ++y) {
        assert(fread(row, 1, 160, f) == 160);
        for (x = 0; x < 160; ++x) {
            pair = bitmap[y*160+x];
            assert((pair & 15) == (row[x] & 15));
            if (pair != row[x]) {
                assert(x && row[x] && row[x-1]);
                assert((pair >> 4) == (row[x-1] & 15));
            }
        }
    }
    fclose(f);
    if (pic == 255) {
        /* Check each distinct horizontal and vertical boundary once.
         * Reuse the scanline scratch space as a 16 x 16 presence table. */
        memset(row, 0, 256);
        for (n = 0; n < sizeof bitmap; ++n) {
            offset = (bitmap[n] & 15) << 4;
            if (n % 160) row[offset | (bitmap[n-1] & 15)] = 1;
            if (n >= 160) row[offset | (bitmap[n-160] & 15)] = 1;
        }
        for (n = 0; n < 256; ++n)
            if (row[n])
                for (m = 1; m < 3; ++m)
                    checkBoundary(colors[m], n >> 4, n & 15);
    }
    for (m = 0; m < 3; ++m) {
        fprintf(stderr, "mode %u setup %lu frame %lu peak %lu cycles\n", m, setup[m], frame[m], peak[m]);
        assert(colors[m][0] == 0 && colors[m][15] == 0xFFF);
        for (x = 1; x < 16; ++x)
            for (y = 0; y < x; ++y) assert(colors[m][x] != colors[m][y]);
    }
    if (outputMode == 1) return 0;
    if (outputMode == 2) {
        /* Text transport for viewers. The low nibble holds the original
         * index so the three panels share one packed framebuffer. */
        static const char hex[] = "0123456789ABCDEF";
        for (m = 0; m < 3; ++m) {
            for (x = 0; x < 16; ++x) printf("%03X", colors[m][x]);
            putchar('\n');
        }
        for (n = 0; n < sizeof bitmap; n += 160) {
            for (x = 0; x < 160; ++x) {
                pair = bitmap[n+x];
                row[2*x] = hex[pair >> 4];
                row[2*x+1] = hex[pair & 15];
            }
            if (fwrite(row, 1, 320, stdout) != 320) return 1;
            putchar('\n');
        }
        return 0;
    }
    printf("P6\n960 168\n255\n");
    for (y = 0; y < 168; ++y) {
        for (m = 0; m < 3; ++m) {
            offset = 0;
            for (x = 0; x < 320; ++x) {
                pair = bitmap[y*160 + x/2];
                color = colors[m][m == 2 && !(x & 1) ? pair >> 4 : pair & 15];
                row[offset++] = (color >> 8)*17;
                row[offset++] = ((color >> 4) & 15)*17;
                row[offset++] = (color & 15)*17;
            }
            if (fwrite(row, 1, sizeof row, stdout) != sizeof row) return 1;
        }
    }
    return 0;
}

static void checkPresentation(void)
{
    unsigned i;
    byte failures = 0;
    static const byte dark[] = {7,6,2,3};
    static const byte lit[] = {8,14,10,11};
    bFInitPaletteManager();
    bFSetGamePalette("KQ1");
    bFMode(2);
    memset(bitmap, 0, sizeof bitmap);
    for (i=0; i<4; ++i) {
        unsigned y;
        for (y=0; y<5; ++y) {
            memset(bitmap+y*160+i*16, dark[i]*17, 6);
            memset(bitmap+y*160+i*16+6, lit[i]*17, 6);
        }
    }
    memset(bitmap+80, 0x22, 8);
    memset(bitmap+88, 0x33, 6);
    memset(bitmap+240, 0x22, 5);
    memset(bitmap+245, 0x33, 9);
    memset(bitmap+120*160+40,0x22,14);
    bFScene(3);
    if (edgeMask(0x8304)!=0xF0 || edgeMask(0x8307)!=0xFF) {
        puts("missing trailing mask"); ++failures;
    }
    /* Each row encodes nine logical pixels. Both edges move by one.
     * The second row wraps NEXT_DATA_INDEX while inspecting the tail. */
    memcpy(bitmap+250, "\xF2\x25\xF2\x00\xF1\x27\xF1\x00\xF2\x24\x31\xF2\x00", 13);
    assert((scanContour(250)&3)==0);
    assert(scanContour(254)==3); /* final opaque run ends at wrapped index 0 */
    memcpy(bitmap+12, bitmap+258, 5);
    assert((scanContour(12)&3)==1); /* one-pixel tail stays solid */
    if (bitmap[245]!=0x23) { puts("missing curved shoulder"); ++failures; }
    if (bitmap[326]!=0x78 || bitmap[342]!=0x6E || bitmap[358]!=0xAA ||
        bitmap[374]!=0x3B || bitmap[166]!=0x88) {
        puts("flat material edges"); ++failures;
    }
    for(i=0;i<16;++i) bFFrame();
    if (attrs[10]!=80 || attrs[12]!=156 || !(attrs[14]&8)) {
        puts("missing rooted grass"); ++failures;
    }
    memset(bitmap,0,sizeof bitmap);
    bFScene(52);
    for(i=0;i<8;++i) bFFrame();
    if(vram[15]!=0x88F) { puts("missing dive reveal"); ++failures; }
    bFSetGamePalette("KQ3");
    bFScene(74);
    bFFrame();
    assert(!attrs[14] && !attrs[22]);
    mirrorPhase=16;
    for(i=1;i<16;++i) bFFrame();
    if(attrs[10]<126 || attrs[10]>150 || attrs[12]>90 || !attrs[14]) {
        puts("missing mirror light"); ++failures;
    }
    memset(bitmap,0x11,sizeof bitmap);
    memset(bitmap,0x88,48*160);
    bFScene(81);
    for(i=0;i<6;++i) bFFrame();
    if ((vram[7]>>8) <= (vram[7]&15)) { puts("missing sunset"); ++failures; }
    bFSetGamePalette("PQ");
    memset(bitmap,0x77,sizeof bitmap);
    memset(bitmap,0x88,48*160);
    bFScene(81);
    for(i=0;i<16;++i) bFFrame();
    if (vram[7]!=0xBCC) { puts("missing urban steel accent"); ++failures; }
    bFMode(0);
    memset(bitmap,0,sizeof bitmap);
    assert(!failures);
}

static void checkMaterials(void)
{
    byte i, failures = 0;
    PaletteGetResult result;
    const unsigned* base = gamePaletteForId("SQ2");
    bFInitPaletteManager();
    bFSetGamePalette("SQ2");
    bFMode(2);
    memset(bitmap, 0x33, sizeof bitmap);
    memset(bitmap, 0x99, 48*160);
    ground = 0x44;
    bFScene(81);
    for (i=0; i<18; ++i) bFFrame();
    if (vram[3] != base[3]) { puts("cyan wall graded as water"); ++failures; }
    bFBeforeOverlay();
    memset(bitmap, 0, sizeof bitmap);
    /* Cyan points on the classifier grid, but only one real water strip. */
    {
        unsigned p;
        for (p=48*160; p<sizeof bitmap; p+=8) bitmap[p]=0x33;
    }
    memset(bitmap+120*160+40, 0x33, 24);
    ground = 0x33;
    bFAfterOverlay();
    if (vram[3]!=base[3]) { puts("one water strip tinted whole room"); ++failures; }
    bFFrame();
    assert(attrs[14] && attrs[8]==0x76);
    bFBeforeOverlay();
    ground = 0x44;
    memset(bitmap, 0, sizeof bitmap);
    memset(bitmap+80*160, 0x66, 88*160);
    memset(bitmap+128*160, 0x77, 40*160);
    memset(bitmap+32, 0x22, 6);
    memset(bitmap+38, 0x33, 6);
    memset(bitmap+192, 0x22, 4);
    memset(bitmap+196, 0x33, 8);
    memset(bitmap+352, 0x22, 6);
    memset(bitmap+358, 0x33, 6);
    /* Fire requires a hot core. A longer red sign alone stays still. */
    memset(bitmap+64*160+12, 0x44, 12);
    memset(bitmap+64*160+90, 0x44, 6);
    bitmap[64*160+96] = 0xEE;
    bFAfterOverlay();
    for (i=0; i<64; ++i) bFFrame();
    if (bitmap[196]!=0x23 || bitmap[358]!=0x23) { puts("two-pixel slopes lost"); ++failures; }
    if (edgeMask(0x0305)!=0x0F || edgeMask(0x0304)!=0x0F ||
        edgeMask(0x0001)!=0xFF) { puts("inward silhouette steps lost"); ++failures; }
    if (!attrs[14] || attrs[10]<180 || attrs[10]>184 || attrs[8]!=0x74) {
        puts("missing local flame"); ++failures;
    }
    viewtab[2] = 6;
    bFFrame();
    if (attrs[0]!=0x7E) { puts("near six-pixel actor shadow too small"); ++failures; }
    viewtab[2] = 8;
    bFBeforeOverlay();
    memset(bitmap, 0x22, sizeof bitmap);
    memset(bitmap, 0x99, 48*160);
    bFAfterOverlay();
    if (vram[10]!=base[10]+15) { puts("missing SQ2 canopy accent"); ++failures; }
    for (i=1; i<=12; ++i) assert(bFGetPalette(i, &result)==i+3);
    assert(bFGetPalette(0, &result)==0 && result==AlreadyAllocated);
    bFScene(81);
    bFFrame();
    if (memcmp(vram, base, sizeof ega)) { puts("shared actor recolored"); ++failures; }
    bFInitPaletteManager();
    bFMode(0);
    memset(bitmap, 0, sizeof bitmap);
    assert(!failures);
}

int main(int argc, char** argv)
{
    if (argc == 4) return compareDump(argv[1], argv[2], argv[3], 0);
    if (argc == 5 && !strcmp(argv[4], "--check")) return compareDump(argv[1], argv[2], argv[3], 1);
    if (argc == 5 && !strcmp(argv[4], "--indexed")) return compareDump(argv[1], argv[2], argv[3], 2);
    if (argc != 1) return 1;
    assert((unsigned)bitmap + sizeof bitmap <= (unsigned)ports || (unsigned)bitmap >= (unsigned)ports + sizeof ports);
    checkGrades();
    checkReadability();
    checkUploads();
    checkPresentation();
    checkMaterials();
    checkScenes();
    checkAutomatic();
    checkCoastAndMine();
    checkDaventry();
    compareGames();
    puts("Game palette tests passed");
    return 0;
}

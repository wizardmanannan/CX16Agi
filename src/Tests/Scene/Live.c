/* Exercise the linked game, keyboard and VERA together under x16emu.
 * Filesystem access is confined to an independent temporary game copy. */
#define _GNU_SOURCE
#include <ctype.h>
#include <dirent.h>
#include <errno.h>
#include <fcntl.h>
#include <limits.h>
#include <png.h>
#include <signal.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/sendfile.h>
#include <sys/stat.h>
#include <sys/wait.h>
#include <unistd.h>
#include "tas-capture.h"

static char root[] = "obj/palette-test/live-XXXXXX";
static int stage;
static void cleanup(void)
{
    DIR *dir = fdopendir(stage);
    if (!dir)
        return;
    struct dirent *e;
    while ((e = readdir(dir)))
        if (strcmp(e->d_name, ".") && strcmp(e->d_name, ".."))
            unlinkat(stage, e->d_name, 0);
    closedir(dir);
    if (rmdir(root))
        perror(root);
}

static void copyFile(const char *src, const char *name)
{
    int in = open(src, O_RDONLY);
    struct stat info;
    if (in < 0 || fstat(in, &info)) {
        perror(src);
        exit(1);
    }
    /* 8 KiB minus two scanlines, dirty flags and saved ROM tiles.
       The old linked bank shipped 8062 bytes including blank scratch. */
    if (!strcmp(src, "agi.cx16.0E") && info.st_size > 8192 - 2*160 - 168 - 11*16) {
        fprintf(stderr, "Bank 14 loads %ld bytes, expected at most 7528\n", (long)info.st_size);
        exit(1);
    }
    char file[128];
    if (strlen(name) >= sizeof file)
        exit(1);
    strcpy(file, name);
    for (char *p = file; *p; ++p)
        *p = toupper((unsigned char)*p);
    int out = openat(stage, file, O_WRONLY | O_CREAT | O_EXCL, 0600);
    if (out < 0 || sendfile(out, in, NULL, info.st_size) != info.st_size) {
        perror(file);
        exit(1);
    }
    close(in);
    close(out);
    if (strcmp(file, name) && linkat(stage, file, stage, name, 0))
        exit(1);
    for (char *p = file; *p; ++p)
        *p = tolower((unsigned char)*p);
    if (linkat(stage, name, stage, file, 0) && errno != EEXIST)
        exit(1);
}

static void prepare(const char *games, int game)
{
    static const char *data[] = {"LOGDIR",    "PICDIR", "SNDDIR", "VIEWDIR", "OBJECT",
                                 "WORDS.TOK", "VOL.0",  "VOL.1",  "VOL.2",   "VOL.3"};
    char path[PATH_MAX];
    copyFile("agi.cx16", "agi.cx16");
    for (int i = 1; i <= 18; ++i) {
        snprintf(path, sizeof path, "agi.cx16.%02X", i);
        copyFile(path, path);
    }
    copyFile("agi.cx16.INIT", "agi.cx16.INIT");
    copyFile("agi.cx16.DEBUG", "agi.cx16.DEBUG");
    copyFile("agi.cx16.SPRITEDEBUG", "agi.cx16.SPRITEDEBUG");
    for (int i = 0; i < (game == 1 ? 9 : 10); ++i) {
        snprintf(path, sizeof path, "%s/Kings-Quest-%d/%s", games, game, data[i]);
        copyFile(path, data[i]);
    }
    FILE *script = fdopen(openat(stage, "input.tas", O_CREAT | O_WRONLY, 0600), "w");
    if (!script)
        exit(1);
    fprintf(script,
            "0:Return\n55000000:Return\n55000000:Return\n30000000:Return\n%u:\\K16\n%u:"
            "\\K16\n%u:\\K16\n8000000:look\n35000000:Return\n8000000:look\n%s",
            game == 1 ? 65000000 : 15000000, game == 1 ? 10000000 : 5000000,
            game == 1 ? 10000000 : 15000000,
            game == 1 ? "20000000:Return\n5000000:\\K16\n8000000:\\K1D\n85000000:__EXIT__\n"
                      : "20000000:__EXIT__\n");
    if (fclose(script))
        exit(1);
}

static uint8_t payload[640 * 480 * 4], frames[3][168][320][3];
static unsigned color(const uint8_t *pixel)
{
    return (pixel[0] >> 4) * 256 + (pixel[1] >> 4) * 16 + (pixel[2] >> 4);
}

static int checkScene(int game)
{
    /* Enhanced, Enhanced+, Classic. Check the castle stone or the hall
     * walls and the hero's face/tunic independently of background motion. */
    const unsigned wall[] = {game == 1 ? 0xBBB : 0xAAA, game == 1 ? 0xCCB : 0xCBA, 0xAAA};
    const unsigned timber[] = {0xA62, game == 1 ? 0xA62 : 0xA63, 0xA50};
    int x0 = game == 1 ? 214 : 180, y0 = game == 1 ? 64 : 124;
    for (int m = 0; m < 3; ++m) {
        unsigned stone = 0, wood = 0, skin = 0, cloth = 0, ink = 0, lost = 0, sparkle = 0;
        for (int y = 0; y < 168; ++y)
            for (int x = 0; x < 320; ++x) {
                unsigned c = color(frames[m][y][x]);
                stone += c == wall[m];
                if (game == 3 && x >= 82 && x < 106 && y >= 42 && y < 98)
                    sparkle += c == 0xFFF;
                wood += c == timber[m];
                if (x >= x0 && x < x0 + 32 && y >= y0 && y < y0 + 44) {
                    skin += c == (m == 2 ? 0xF55 : 0xF76);
                    cloth += c == (m == 2 ? 0x5FF : game == 1 ? 0x6FF : 0x7EF);
                }
                if (!color(frames[2][y][x])) {
                    ++ink;
                    lost += c != 0;
                }
            }
        fprintf(stderr, "mode %d wall %u timber %u skin %u cloth %u ink changed %u/%u sparkle %u\n",
                (m + 1) % 3, stone, wood, skin, cloth, lost, ink, sparkle);
        if (sparkle > 32 || stone < 9000 || wood < 5000 || skin < 30 || cloth < 36 || ink < 4000 || lost > ink / 20)
            return 1;
    }
    return 0;
}

/* Limit the profile to banked instructions linked from Palette.o.
 * Exclude unrelated routines sharing those banks and all host I/O. */
static int profile(void)
{
    FILE *map = fopen("agi.cx16.map", "r");
    if (!map)
        return 1;
    char line[512];
    unsigned lo[256] = {0}, hi[256] = {0}, bank, start, size, pc;
    int found = 0;
    while (fgets(line, sizeof line, map)) {
        if (!strncmp(line, "Palette.o:", sizeof "Palette.o:" - 1)) {
            found = 1;
            continue;
        }
        if (!found)
            continue;
        if (line[0] != ' ')
            break;
        if (sscanf(line, " BANKRAM%x Offs=%x Size=%x", &bank, &start, &size) == 3 && bank < 256) {
            lo[bank] = 0xa000 + start;
            hi[bank] = lo[bank] + size;
        }
    }
    fclose(map);
    int fd = openat(stage, "profile.csv", O_RDONLY);
    if (fd < 0)
        return 1;
    FILE *csv = fdopen(fd, "r");
    if (!csv) {
        close(fd);
        return 1;
    }
    unsigned long long cycles[256] = {0}, cost;
    while (fgets(line, sizeof line, csv))
        if (sscanf(line, "%x,%x,%*u,%llu", &bank, &pc, &cost) == 3 && bank < 256 &&
            pc >= lo[bank] && pc < hi[bank])
            cycles[bank] += cost;
    fclose(csv);
    fprintf(stderr, "Banked graphics cycles: 9=%llu 14=%llu 15=%llu\n", cycles[9], cycles[14],
            cycles[15]);
    return !cycles[9] || !cycles[14] || !cycles[15];
}

static int capture(FILE *stream, int game)
{
    TasCaptureHeader h;
    unsigned rules = 0, travel = 0, lakeFrames = 0, title = 0;
    unsigned sampled = 0, count = 0, shortest = UINT_MAX, longest = 0;
    unsigned moving = 0, transitions = 0, position = 0, shifts = 0;
    unsigned crossing = 0, crossingMin = UINT_MAX, crossingMax = 0;
    uint64_t crossingCycles = 0;
    /* Leave the full reveal before switching to Classic. Capture the first
     * complete Classic hall before KQ3's timed wizard entrance. */
    const unsigned offsets[] = {0, game == 1 ? 10000000 : 5500000, game == 1 ? 20000000 : 6000000};
    uint64_t last = 0, priorFrame = 0;
    const unsigned start = game == 1 ? 209000000 : 159000000;
    while (fread(&h, 1, sizeof h, stream) == sizeof h) {
        if (memcmp(h.magic, TAS_CAPTURE_MAGIC, 8) || h.version != TAS_CAPTURE_VERSION ||
            h.header_size != sizeof h || h.payload_size > sizeof payload ||
            fread(payload, 1, h.payload_size, stream) != h.payload_size)
            return 1;
        if (h.type != TAS_CAPTURE_VIDEO)
            continue;
        if (h.width != 640 || h.height != 480 || h.payload_size != sizeof payload ||
            memcmp(h.pixel_format, "BGRA8888", 8))
            return 1;
        uint64_t now = h.cycle_start;
        /* Sample KQ3's illustrated opening before the first playable hall. */
        if (game == 3 && now > 100000000 && now < 130000000 && count % 4 == 0) {
            unsigned gold = 0, coral = 0;
            for (unsigned n = 0; n < sizeof payload; n += 8) {
                unsigned c =
                    256 * (payload[n + 2] >> 4) + 16 * (payload[n + 1] >> 4) + (payload[n] >> 4);
                gold += c == 0xfd6;
                coral += c == 0xf76;
            }
            if (gold > 4000 && coral > 2500)
                ++title;
        }
        if (now >= start && last >= start) {
            if (h.frame_number != priorFrame + 1 || now <= last)
                return 1;
            uint64_t delta = now - last;
            if (delta > UINT_MAX)
                return 1;
            /* Keep the original steady-state bound. Report the new lake
             * load separately, including bursts during filesystem reads. */
            if (game == 1 && now > 340000000 && now < 380000000) {
                ++crossing;
                crossingCycles += delta;
                if (delta < crossingMin)
                    crossingMin = delta;
                if (delta > crossingMax)
                    crossingMax = delta;
            } else {
                if (delta < shortest)
                    shortest = delta;
                if (delta > longest)
                    longest = delta;
            }
        }
        if (sampled < 3 && now >= start + offsets[sampled]) {
            for (int y = 0; y < 168; ++y)
                for (int x = 0; x < 320; ++x) {
                    uint8_t *p = payload + 4 * ((y + 36) * 2 * 640 + x * 2);
                    for (int c = 0; c < 3; ++c)
                        frames[sampled][y][x][c] = p[2 - c];
                }
            if (game == 3 && sampled == 2) {
                unsigned timber = 0;
                for (int y = 0; y < 168; ++y)
                    for (int x = 0; x < 320; ++x)
                        timber += color(frames[2][y][x]) == 0xA50;
                if (timber >= 5000 && now < start + 21000000)
                    ++sampled;
            } else {
                ++sampled;
            }
        }
        if (now >= start && now < start + 36000000) {
            unsigned bright = 0, stone = 0, glint = 0;
            for (int y = 0; y < 168; ++y)
                for (int x = 0; x < 320; ++x) {
                    uint8_t *p = payload + 4 * ((y + 36) * 2 * 640 + x * 2);
                    unsigned c = (p[2] >> 4) * 256 + (p[1] >> 4) * 16 + (p[0] >> 4);
                    stone += c == 0xCCB || c == 0xCBA;
                    bright += c > 0x800;
                    if ((game == 1 && y >= 144 && (c == 0x4cf || c == 0x9ff)) ||
                        (game == 3 && x >= 108 && x < 182 && y < 100 && c == 0xfd6))
                        glint = y * 320 + x;
                }
            /* A dim frame must return to the graded picture. Track a
             * moving highlight only while its own palette is active. */
            if (bright < 1000 && now < start + 10000000)
                ++transitions;
            if (stone > 10000 && glint) {
                if (position && position != glint)
                    ++shifts;
                position = glint;
                ++moving;
            }
        }
        if (now > start + 31000000) {
            unsigned paper = 0;
            for (unsigned n = 0; n < sizeof payload; n += 16)
                if (payload[n] == 0xcc && payload[n + 1] == 0xee && payload[n + 2] == 0xff)
                    ++paper;
            if (game == 3 && paper > 1000 && !rules) {
                /* Inset double rules occupy two lines two pixels apart. */
                for (int y = 0; y < 236; ++y) {
                    unsigned matched = 0;
                    for (int x = 0; x < 320; ++x) {
                        uint8_t *p = payload + 8 * (y * 640 + x);
                        if (p[2] == 0xaa && p[1] == 0x44 && p[0] == 0x22 &&
                            p[8 * 640 * 2 + 2] == 0xaa && p[8 * 640 * 2 + 1] == 0x44 &&
                            p[8 * 640 * 2] == 0x22)
                            ++matched;
                    }
                    if (matched > 70) {
                        ++rules;
                        break;
                    }
                }
            }
            if (game == 1 && now > 320000000 && count % 8 == 0) {
                unsigned lake = 0, hero = 0;
                for (int y = 0; y < 168; ++y)
                    for (int x = 0; x < 320; ++x) {
                        uint8_t *p = payload + 8 * ((y + 36) * 640 + x);
                        unsigned c = 256 * (p[2] >> 4) + 16 * (p[1] >> 4) + (p[0] >> 4);
                        lake += c == 0x138;
                        hero += c == 0xf76 && x > 240;
                    }
                if (hero > 25)
                    ++travel;
                if (travel && lake > 4000)
                    ++lakeFrames;
            }
        }
        ++count;
        priorFrame = h.frame_number;
        last = now;
    }
    fprintf(stderr, "KQ%d frames %u, steady cycles/VSYNC %u..%u, fade %u, effects %u (%u moves)\n",
            game, count, shortest, longest, transitions, moving, shifts);
    fprintf(stderr, "KQ%d double rules %u walk %u lake %u title %u\n", game, rules, travel,
            lakeFrames, title);
    if (game == 1) {
        if (!crossing)
            return 1;
        unsigned mean = crossingCycles / crossing;
        fprintf(stderr, "Lake crossing %u frames, %u..%u cycles, mean %u\n", crossing, crossingMin,
                crossingMax, mean);
        if (mean < 134380 || mean > 134420 || crossingMax > 4 * 134400)
            return 1;
    }
    return (game == 3 ? (!rules || !title) : lakeFrames < 3) || sampled != 3 || checkScene(game) ||
           shortest < 134380 || longest > 134420 || transitions < 3 || !shifts;
}

int main(int argc, char **argv)
{
    char exe[PATH_MAX], rom[PATH_MAX];
    if (argc < 4 || !realpath(argv[1], exe) || !realpath(argv[2], rom)) {
        perror("live emulator or ROM");
        return 1;
    }
    if (!mkdtemp(root))
        return 1;
    stage = open(root, O_DIRECTORY | O_RDONLY | O_CLOEXEC);
    if (stage < 0) {
        rmdir(root);
        return 1;
    }
    atexit(cleanup);
    prepare(argv[3], argc > 4 ? atoi(argv[4]) : 1);
    int channel[2];
    if (pipe(channel))
        return 1;
    pid_t child = fork();
    if (child < 0)
        return 1;
    if (!child) {
        close(channel[0]);
        if (fchdir(stage) || dup2(channel[1], 3) < 0 || dup2(2, 1) < 0)
            _exit(126);
        close(channel[1]);
        setenv("TAS_CAPTURE_FD", "3", 1);
        setenv("SDL_AUDIODRIVER", "dummy", 1);
        setenv("SDL_VIDEODRIVER", "dummy", 1);
        alarm(180);
        /* Warp skips drawing 63 of every 64 frames. */
        execl(exe, exe, "-rom", rom, "-prg", "agi.cx16", "-run", "-fsroot", ".", "-startin", ".",
              "-headless", "-zeroram", "-sound", "none", "-profile", "profile.csv", "-tas",
              "input.tas", (char *)NULL);
        _exit(127);
    }
    close(channel[1]);
    FILE *stream = fdopen(channel[0], "rb");
    if (!stream) {
        close(channel[0]);
        waitpid(child, NULL, 0);
        return 1;
    }
    int bad = capture(stream, argc > 4 ? atoi(argv[4]) : 1);
    fclose(stream);
    int status;
    if (waitpid(child, &status, 0) != child || status)
        return 1;
    bad |= profile();
    if (!bad && argc > 5) {
        static uint8_t out[168][3][320][3];
        for (int y = 0; y < 168; ++y)
            for (int i = 0; i < 3; ++i)
                memcpy(out[y][i], frames[(i + 2) % 3][y], sizeof out[y][i]);
        png_image image = {
            .version = PNG_IMAGE_VERSION, .width = 960, .height = 168, .format = PNG_FORMAT_RGB};
        if (!png_image_write_to_file(&image, argv[5], 0, out, 0, NULL))
            return 1;
    }
    return bad;
}

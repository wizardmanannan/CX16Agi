/* Optional Linux replay of the repository's 692x388 recordings. Feed the
 * guest an anonymous Classic bitmap, never a file in a game directory. */
#define _GNU_SOURCE
#include <gif_lib.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/mman.h>
#include <unistd.h>

static const unsigned ega[] = {
    0x000,0x00A,0x0A0,0x0AA,0xA00,0xA0A,0xA50,0xAAA,
    0x555,0x55F,0x5F5,0x5FF,0xF55,0xF5F,0xFF5,0xFFF
};

static unsigned nearest(GifColorType pixel)
{
    unsigned best = 0, distance = ~0u;
    for (unsigned i = 0; i < 16; ++i) {
        int color = ega[i];
        int r = pixel.Red - (color >> 8) * 17;
        int g = pixel.Green - ((color >> 4) & 15) * 17;
        int b = pixel.Blue - (color & 15) * 17;
        unsigned d = r*r + g*g + b*b;
        if (d < distance) {
            distance = d;
            best = i;
        }
    }
    return best;
}

static int sampleFrame(GifFileType *gif, unsigned char *bitmap, unsigned frame)
{
    GifRecordType kind;
    GifPixelType line[692];
    int transparent = -1;
    memset(bitmap, 0, 168*160);
    while (DGifGetRecordType(gif, &kind) == GIF_OK) {
        if (kind == EXTENSION_RECORD_TYPE) {
            int code;
            GifByteType *data;
            if (DGifGetExtension(gif, &code, &data) != GIF_OK) return 0;
            if (code == GRAPHICS_EXT_FUNC_CODE && data && data[0] == 4) {
                if ((data[1] & 28) > 4) return 0; /* unsupported disposal */
                transparent = data[1] & 1 ? data[4] : -1;
            }
            while (data)
                if (DGifGetExtensionNext(gif, &data) != GIF_OK) return 0;
            continue;
        }
        if (kind != IMAGE_DESC_RECORD_TYPE || DGifGetImageDesc(gif) != GIF_OK)
            return 0;
        GifImageDesc *image = &gif->Image;
        ColorMapObject *map = image->ColorMap ? image->ColorMap : gif->SColorMap;
        if (!map || image->Width != 692 || image->Height != 388 ||
            image->Interlace || image->Top || image->Left) return 0;
        /* Full-size frames still depend on earlier pixels through transparency. */
        int y = 0;
        for (int row = 0; row < 388; ++row) {
            if (DGifGetLine(gif, line, 692) != GIF_OK) return 0;
            /* The AGI viewport in both desktop recordings is 360 x 192. */
            if (y >= 168 || row != 96 + (2*y+1)*192/336) continue;
            for (int x = 0; x < 160; ++x) {
                int index = line[166 + (2*x+1)*360/320];
                if (index == transparent) continue;
                if (index >= map->ColorCount) return 0;
                bitmap[y*160+x] = nearest(map->Colors[index]) * 17;
            }
            ++y;
        }
        if (y != 168) return 0;
        if (!frame--) return 1;
        transparent = -1;
    }
    return 0;
}

int main(int argc, char **argv)
{
    unsigned char bitmap[168*160];
    char path[64];
    int err;
    if (argc != 6 && argc != 7) return 1;
    GifFileType *gif = DGifOpenFileName(argv[5], &err);
    if (!gif) return 1;
    int ok = sampleFrame(gif, bitmap, strcmp(argv[3], "KQ3") == 0 ? 570 : 0);
    if (DGifCloseFile(gif, &err) != GIF_OK || !ok) return 1;
    /* Reject blank title frames and desktop chrome masquerading as a
     * successful replay. Both samples contain substantial scenery. */
    unsigned visible = 0;
    for (unsigned i = 0; i < sizeof bitmap; ++i)
        if (bitmap[i]) ++visible;
    if (visible < sizeof bitmap / 2) {
        fprintf(stderr, "Insufficient scene coverage: %u of %zu pixels\n", visible, sizeof bitmap);
        return 1;
    }
    int fd = memfd_create("classic-bitmap", 0);
    if (fd < 0 || pwrite(fd, bitmap, sizeof bitmap, 0x1680) != sizeof bitmap)
        return 1;
    snprintf(path, sizeof path, "/proc/self/fd/%d", fd);
    execlp(argv[1], argv[1], "-x", "450000000", argv[2], argv[3], argv[4],
           path, argv[6], (char *)NULL);
    perror("sim65");
    return 1;
}

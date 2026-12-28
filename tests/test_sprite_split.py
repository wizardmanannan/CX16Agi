"""Round-trip production two-dimensional cel splitting on a 65C02.

Only allocation is supplied by the fixture. The actual splitter, trampoline,
sound IRQ and timer run from the source tree. Synthetic original RLE is decoded
independently after splitting, including short rows and dense unequal pieces.
"""

from pathlib import Path
import tempfile
import unittest

from py65.devices.mpu65c02 import MPU
from test_add_to_pic import encode_rows
import test_picture_irq as irq
from test_picture_graphics_irq import video_state


SRC = Path(__file__).resolve().parents[1] / "src"
CEL, SOURCE_BANK, SOURCE, OUTPUT_BANK, OUTPUT = 0x6000, 0x31, 0xA040, 0x32, 0xA040


def build_splitter(directory):
    offsets = directory / "offsets.c"
    offsets.write_text('''#include "graphics.h"
#include <stddef.h>
byte sizeOfCel = sizeof(Cel);
byte offsetOfCelWidth = offsetof(Cel, width);
byte offsetOfCelHeight = offsetof(Cel, height);
byte offsetOfCelTrans = offsetof(Cel, transparency);
byte offsetOfBmp = offsetof(Cel, bmp);
byte offsetOfBmpBank = offsetof(Cel, bitmapBank);
byte offsetOfFlipped = offsetof(Cel, flipped);
byte offsetOfSplitCelPointers = offsetof(Cel, splitCelPointers);
byte offsetOfSplitCelBank = offsetof(Cel, splitCelBank);
byte offsetOfSplitSegments = offsetof(Cel, splitSegments);
''')
    assembly = '''
.import pushax, popax
.import _offsetOfCelWidth, _offsetOfCelHeight, _offsetOfBmp, _offsetOfBmpBank
.import _offsetOfSplitCelPointers, _offsetOfSplitCelBank, _offsetOfSplitSegments
.segment "CODE"
fixtureAllocationSize: .word 0
fixtureAllocationCalls: .byte 0
.segment "BANKRAM10"
_b10BankedAlloc:
    sta sreg
    stx sreg + 1
    lda #$32
    sta (sreg)
    jsr popax
    sta fixtureAllocationSize
    stx fixtureAllocationSize + 1
    inc fixtureAllocationCalls
    lda #$40
    ldx #$A0
    rts
'''
    assembly += irq.without_dependencies("splitView.s")
    return irq.build(directory, extra_asm=assembly, c_sources=(offsets,),
                     extra_exports=("_bESplitCel", "_bCSplitBuffer", "splitReadByte", "splitWriteByte",
                                    "fixtureAllocationSize", "fixtureAllocationCalls"))


def patterned_pixels(width, height, transparent=3):
    return [[transparent if (y % 9 == 0 or x >= width - y % 17)
             else (x // 11 + y // 7) % 16 for x in range(width)] for y in range(height)]


class SpriteSplitTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.temp = tempfile.TemporaryDirectory()
        cls.directory = Path(cls.temp.name)
        cls.labels = build_splitter(cls.directory)

    @classmethod
    def tearDownClass(cls):
        cls.temp.cleanup()

    def field(self, memory, name, value, size=1):
        address = CEL + memory[self.labels[name]]
        for index in range(size):
            memory[address + index] = value >> (8 * index) & 255

    def run_split(self, pixels, width=None, height=None, mirrored=False, interrupted=False, p=0x20,
                  transparent=3, source_rle=None):
        width = len(pixels[0]) if width is None else width
        height = len(pixels) if height is None else height
        memory = irq.load(self.directory, self.labels)
        irq.setup_sound(memory, self.labels)
        for offset in (0, 0x10):
            memory.bank(0x40)[offset:offset + 2] = (60000).to_bytes(2, "little")
        raw = encode_rows(pixels, transparent) if source_rle is None else source_rle
        self.assertLessEqual(len(raw), 8000)
        memory.bank(SOURCE_BANK)[SOURCE - 0xA000:SOURCE - 0xA000 + len(raw)] = raw
        memory.bank(OUTPUT_BANK)[:] = bytes([0xA5]) * 8192
        for name, value, size in (
                ("_offsetOfCelWidth", width, 1), ("_offsetOfCelHeight", height, 1),
                ("_offsetOfCelTrans", transparent, 1), ("_offsetOfBmp", SOURCE, 2),
                ("_offsetOfBmpBank", SOURCE_BANK, 1), ("_offsetOfFlipped", int(mirrored), 1)):
            self.field(memory, name, value, size)
        scratch = self.labels["_bCSplitBuffer"] - 0xA000
        memory.bank(12)[scratch + 32:scratch + 4000] = bytes([0x59]) * (4000 - 32)
        irq.word(memory, self.labels["c_sp"], 0x9800)
        memory[0], memory[1] = 14, 5
        before_video = video_state(memory)
        before_vram = bytes(memory.vram)
        before_source = bytes(memory.bank(SOURCE_BANK))
        cpu = MPU(memory=memory, pc=self.labels["_bESplitCel"])
        cpu.a, cpu.x, cpu.p = CEL & 255, CEL >> 8, p
        cpu.stPushWord(0x1FFE)
        visits = {SOURCE_BANK: 0, OUTPUT_BANK: 0}
        accepted = {SOURCE_BANK: 0, OUTPUT_BANK: 0}
        blocked = 0
        for _ in range(2_000_000):
            if cpu.pc == 0x1FFF:
                break
            if interrupted and cpu.pc in (self.labels["splitReadByte"] + 4,
                                          self.labels["splitWriteByte"] + 5):
                bank = memory[0]
                self.assertIn(bank, visits)
                visits[bank] += 1
                if visits[bank] % 137 == 1:
                    registers = cpu.a, cpu.x, cpu.y, cpu.p & ~0x10, cpu.sp
                    before_zp = bytes(memory.ram[:256])
                    state = video_state(memory)
                    ticks = irq.word(memory, self.labels["_vSyncCounter"])
                    if p & 4:
                        self.assertEqual(irq.interrupt(cpu, memory), 0)
                        blocked += 1
                    else:
                        self.assertGreater(irq.interrupt(cpu, memory), 0)
                        accepted[bank] += 1
                        self.assertEqual(irq.word(memory, self.labels["_vSyncCounter"]), (ticks + 1) & 65535)
                    self.assertEqual((cpu.a, cpu.x, cpu.y, cpu.p & ~0x10, cpu.sp), registers)
                    self.assertEqual(memory[0], bank)
                    self.assertEqual(video_state(memory), state)
                    allowed = set(range(self.labels["_ZP_CURRENTLY_PLAYING_NOTE_1"],
                                        self.labels["_ZP_CURRENTLY_PLAYING_NOTE_1"] + 8))
                    for name in ("SOUND_SREG", "IRQ_TMP_2"):
                        allowed.update(range(self.labels[name], self.labels[name] + 2))
                    self.assertFalse([index for index in range(256)
                                      if memory.ram[index] != before_zp[index] and index not in allowed])
            cpu.step()
        else:
            self.fail(f"Splitter did not return: bank={memory[0]:02X}, PC={cpu.pc:04X}")
        self.assertEqual(cpu.sp, 255)
        self.assertEqual(cpu.p & 4, p & 4)
        self.assertEqual(irq.word(memory, self.labels["c_sp"]), 0x9800)
        self.assertEqual((memory[0], memory[1]), (14, 5))
        self.assertEqual(irq.word(memory, self.labels["_pictureIrqDepth"]), 0)
        self.assertEqual(video_state(memory), before_video)
        self.assertEqual(memory.vram[:0x1F9C0], before_vram[:0x1F9C0])
        self.assertEqual(memory.vram[0x1FA00:], before_vram[0x1FA00:])
        self.assertEqual(bytes(memory.bank(SOURCE_BANK)), before_source)
        self.assertEqual(memory.bank(12)[scratch + 32:scratch + 4000], bytes([0x59]) * (4000 - 32))
        if interrupted:
            if p & 4:
                self.assertGreater(blocked, 0)
                self.assertEqual(sum(accepted.values()), 0)
            else:
                self.assertTrue(all(accepted.values()), accepted)
        return memory

    def check_round_trip(self, pixels, **options):
        height, width = len(pixels), len(pixels[0])
        columns, rows = (width + 31) // 32, (height + 63) // 64
        count = columns * rows
        memory = self.run_split(pixels, **options)
        self.assertEqual(memory[self.labels["fixtureAllocationCalls"]], 1)
        self.assertEqual(irq.word(memory, CEL + memory[self.labels["_offsetOfSplitCelPointers"]]), OUTPUT)
        self.assertEqual(memory[CEL + memory[self.labels["_offsetOfSplitCelBank"]]], OUTPUT_BANK)
        self.assertEqual(memory[CEL + memory[self.labels["_offsetOfSplitSegments"]]], count)
        data = memory.bank(OUTPUT_BANK)
        base = OUTPUT - 0xA000
        cursor = base + 2 * count
        sizes = []
        for piece in range(count):
            pointer = int.from_bytes(data[base + piece * 2:base + piece * 2 + 2], "little") - 0xA000
            self.assertEqual(pointer, cursor, "Piece streams must be contiguous after the pointer table")
            row, column = divmod(piece, columns)
            piece_width, piece_height = min(32, width - column * 32), min(64, height - row * 64)
            for y in range(piece_height):
                decoded = []
                while data[cursor]:
                    token = data[cursor]
                    decoded += [token >> 4] * (token & 15)
                    cursor += 1
                    self.assertLessEqual(len(decoded), piece_width)
                cursor += 1
                decoded += [options.get("transparent", 3)] * (piece_width - len(decoded))
                self.assertEqual(decoded, pixels[row * 64 + y][column * 32:column * 32 + piece_width])
            sizes.append(cursor - pointer)
        allocated = irq.word(memory, self.labels["fixtureAllocationSize"])
        self.assertEqual(cursor - base, allocated)
        self.assertEqual(data[:base], bytes([0xA5]) * base)
        self.assertEqual(data[cursor:], bytes([0xA5]) * (8192 - cursor))
        return allocated, sizes

    def test_horizontal_and_vertical_boundaries(self):
        for width, height in ((31, 64), (32, 65), (33, 64), (33, 65),
                              (51, 68), (64, 128), (65, 129), (128, 65),
                              (160, 168), (128, 255)):
            with self.subTest(width=width, height=height):
                self.check_round_trip(patterned_pixels(width, height))

    def test_mirrored_source_keeps_original_row_major_data(self):
        self.check_round_trip(patterned_pixels(51, 129), mirrored=True)

    def test_empty_and_short_rows_do_not_shift_later_pieces(self):
        pixels = [[3] * 96 for _ in range(129)]
        for y, x in ((0, 31), (1, 32), (63, 95), (64, 63), (127, 0), (128, 64)):
            pixels[y][x] = 7
        self.check_round_trip(pixels)

    def test_dense_piece_can_exceed_old_equal_partition(self):
        pixels = [[5 + x % 2 if y < 64 and x < 32 else 3 for x in range(51)] for y in range(68)]
        allocated, sizes = self.check_round_trip(pixels)
        self.assertLess(allocated, 4000)
        self.assertGreater(sizes[0], (4000 - 32) // 4)

    def test_total_split_data_can_exceed_old_scratch_capacity(self):
        pixels = [[5 + x % 2 if y < 64 and x < 64 else 3 for x in range(128)] for y in range(65)]
        allocated, _ = self.check_round_trip(pixels)
        self.assertGreater(allocated, 4000)
        self.assertLessEqual(allocated, 8000)

    def test_real_sound_irq_during_source_and_destination_bank_access(self):
        for p in (0x20, 0x24):
            with self.subTest(p=p):
                self.check_round_trip(patterned_pixels(51, 129), interrupted=True, p=p)

    def test_invalid_dimensions_do_not_allocate_or_publish(self):
        for width, height in ((0, 64), (32, 0), (255, 255)):
            with self.subTest(width=width, height=height):
                memory = self.run_split([], width=width, height=height)
                self.assertEqual(memory[self.labels["fixtureAllocationCalls"]], 0)
                self.assertEqual(irq.word(memory, CEL + memory[self.labels["_offsetOfSplitCelPointers"]]), 0)
                self.assertEqual(memory.bank(OUTPUT_BANK), bytes([0xA5]) * 8192)


if __name__ == "__main__":
    unittest.main()

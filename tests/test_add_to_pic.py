"""Execute the production C and assembly add.to.pic painter on a 65C02.

Requires Python 3, py65, cc65, ca65 and ld65 (set CC65_BIN if not on PATH).
The fixture models banked RAM and VERA. It compares complete VRAM against an
independent pixel reference, including picture colors, priorities and bounds.
It does not run the full AGI script VM or the hardware display scanout.
"""

import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest

from py65.devices.mpu65c02 import MPU
from test_sprite_reuse import Memory


SRC = Path(__file__).resolve().parents[1] / "src"
PRIORITY_START = 0x9600
WIDTH, HEIGHT = 160, 168
BUFFER_SIZE = 500
PAINTER_BANK = 0x0E
BITMAP_BANK = 0x42


def tool(name):
    if "CC65_BIN" in os.environ:
        return str(Path(os.environ["CC65_BIN"]) / name)
    return shutil.which(name) or name


def sprite_invalidation_fixture():
    """Observe invalidation calls; the real cache is tested with linked sprites."""
    return '''
.segment "CODE"
fixtureAllInvalidations: .byte 0
fixtureSingleInvalidations: .byte 0
fixtureInvalidatedEntry: .byte $FF
fixtureInvalidationBank: .byte 0
fixtureInvalidationDepth: .word 0
fixtureInvalidationI: .byte 0
.export fixtureAllInvalidations, fixtureSingleInvalidations, fixtureInvalidatedEntry
.export fixtureInvalidationBank, fixtureInvalidationDepth, fixtureInvalidationI
.segment "BANKRAM0E"
.export _bEInvalidateSpriteImage, _bEInvalidateSpriteImages
_bEInvalidateSpriteImage:
    sta fixtureInvalidatedEntry
    inc fixtureSingleInvalidations
    bra fixtureRecordInvalidation
_bEInvalidateSpriteImages:
    inc fixtureAllInvalidations
fixtureRecordInvalidation:
    lda $00
    sta fixtureInvalidationBank
    lda _pictureIrqDepth
    sta fixtureInvalidationDepth
    lda _pictureIrqDepth + 1
    sta fixtureInvalidationDepth + 1
    php
    pla
    and #4
    sta fixtureInvalidationI
    rts
'''


def buffered_painter_sources(directory):
    """Compile the real buffering helpers and a caller of the public banked API."""
    helpers = (SRC / "helpers.c").read_text()

    def function(signature):
        start = helpers.index(signature)
        return helpers[start:helpers.index("\n}", start) + 2]

    path = directory / "buffered_painter_helpers.c"
    path.write_text(
        '#include "view.h"\n'
        '#pragma code-name (push, "BANKRAM05")\n' +
        function("void b5RefreshBufferNonGolden(") + "\n" +
        function("void b5RefreshBuffer(BufferStatus*") + "\n" +
        '#pragma code-name (pop)\n'
        '#pragma code-name (push, "CODE")\n' +
        function("void* memCpyBanked(") + "\n" +
        '''
/* The declaration in view.h must arrange the real bank transition. */
void fixtureDrawCelToPicture(Cel* cel, int x, int y, byte priority, byte border)
{
    bEDrawCelToPicture(cel, x, y, priority, border);
}
#pragma code-name (pop)
''')
    return (path,)


def picture_row_source(*, include_trampoline):
    """Share the production buffered assembly reader with the IRQ fixture."""
    helpers = (SRC / "helpersAsm.s").read_text()
    start = helpers.index(".macro REFRESH_BUFFER_ABS")
    end = helpers.index(".import _debugBank" if include_trampoline else ".macro TRAMPOLINE", start)
    return ('\n.import popa, popax, _b5RefreshBuffer\n' + helpers[start:end] +
            '\n.include "pictureCelAsm.s"\n')


def build(directory):
    subprocess.run([tool("cc65"), "--cpu", "65c02", "-t", "cx16", "-O",
                    "-I", str(SRC), str(SRC / "pictureCel.c"),
                    "-o", str(directory / "pictureCel.s")], check=True)
    subprocess.run([tool("ca65"), str(directory / "pictureCel.s"),
                    "-o", str(directory / "pictureCel.o")], check=True)
    commands = (SRC / "commands.c").read_text()
    start = commands.index("void b2Force_update()")
    end = commands.index("\n}", start) + 2
    force = directory / "force_update.c"
    force.write_text('#include "commands.h"\n#pragma code-name (push, "BANKRAM02")\n' +
                     commands[start:end] + '\n')
    subprocess.run([tool("cc65"), "--cpu", "65c02", "-t", "cx16", "-O",
                    "-I", str(SRC), str(force), "-o", str(directory / "force_update.s")], check=True)
    subprocess.run([tool("ca65"), str(directory / "force_update.s"),
                    "-o", str(directory / "force_update.o")], check=True)
    helper_objects = []
    for source in buffered_painter_sources(directory):
        assembly = source.with_suffix(".s")
        obj = source.with_suffix(".o")
        subprocess.run([tool("cc65"), "--cpu", "65c02", "-t", "cx16", "-O",
                        "-I", str(SRC), str(source), "-o", str(assembly)], check=True)
        subprocess.run([tool("ca65"), str(assembly), "-o", str(obj)], check=True)
        helper_objects.append(obj)
    fixture = directory / "fixture.s"
    irq = (SRC / "irqAsm.s").read_text()
    picture_guard = irq[irq.index(".export _beginPictureUpdate, _endPictureUpdate, _pictureIrqDepth"):
                        irq.index(".macro CALL_CLEAR")]
    fixture.write_text('''.setcpu "65C02"
.importzp ptr4, tmp4
.import callptr4
.include "global.s"
.include "globalViews.s"
.include "globalGraphics.s"
.export _b9PreComputedPriority, _trampoline
.segment "BANKRAM09"
_b9PreComputedPriority: .res 256, 0
.segment "CODE"
_trampoline:
    sta savedA
    lda $00
    pha
    lda tmp4
    sta $00
    lda savedA
    jsr callptr4
    sta savedA
    pla
    sta $00
    lda savedA
    rts
.segment "DATA"
savedA: .byte 0
fixtureNextOperand: .byte 0
fixtureOperandReads: .byte 0
.export fixtureNextOperand, fixtureOperandReads, _loadAndIncWinCode
\n.segment "CODE"
_loadAndIncWinCode:
    inc fixtureOperandReads
    lda fixtureNextOperand
    ldx #0
    rts
\n.segment "CODE"
''' + picture_guard + sprite_invalidation_fixture() +
                       picture_row_source(include_trampoline=True))
    config = directory / "fixture.cfg"
    config.write_text('''MEMORY {
 ZP: start=$20, size=$60, type=rw;
 RAM: start=$4000, size=$5000, file=%O, fill=yes;
 B2: start=$A000, size=$2000, file="%O.02", fill=yes;
 B5: start=$A000, size=$2000, file="%O.05", fill=yes;
 B9: start=$A000, size=$2000, file="%O.09", fill=yes;
 BE: start=$A000, size=$2000, file="%O.0e", fill=yes;
}
SEGMENTS {
 ZEROPAGE: load=ZP, type=zp;
 CODE: load=RAM, type=rw;
 RODATA: load=RAM, type=ro;
 DATA: load=RAM, type=rw;
 BSS: load=RAM, type=bss;
 BANKRAM02: load=B2, type=rw;
 BANKRAM05: load=B5, type=rw;
 BANKRAM09: load=B9, type=rw;
 BANKRAM0E: load=BE, type=rw;
}
''')
    subprocess.run([tool("ca65"), str(fixture), "-I", str(SRC), "-o", str(directory / "fixture.o")], check=True)
    compiler = Path(tool("cc65")).resolve()
    library = compiler.parent.parent / "lib" / "cx16.lib"
    subprocess.run([tool("ld65"), "-C", str(config), "-o", str(directory / "fixture.bin"),
                    "-m", str(directory / "fixture.map"),
                    "-Ln", str(directory / "fixture.lbl"), str(directory / "fixture.o"),
                    str(directory / "pictureCel.o"), str(directory / "force_update.o"),
                    *(str(path) for path in helper_objects),
                    str(library)], check=True)
    return {line.split()[2].lstrip("."): int(line.split()[1], 16)
            for line in (directory / "fixture.lbl").read_text().splitlines()}


def default_priority_table():
    return [max(4, y // 12 + 1) for y in range(HEIGHT)]


def encode_rows(pixels, transparent):
    """Make valid AGI RLE, including omitted transparent row tails."""
    result = bytearray()
    for source in pixels:
        row = list(source)
        while row and row[-1] == transparent:
            row.pop()
        x = 0
        while x < len(row):
            count = 1
            while x + count < len(row) and row[x + count] == row[x] and count < 15:
                count += 1
            result.append(row[x] << 4 | count)
            x += count
        result.append(0)
    return result


def reference(visual, priority, pixels, x, baseline, value, border,
              transparent, mirrored, table):
    """AGI drawCel/addToPic semantics, independent of the RLE implementation."""
    visual = [row[:] for row in visual]
    priority = [row[:] for row in priority]
    height = len(pixels)
    width = len(pixels[0]) if height else 0
    if not width or not height:
        return visual, priority
    value = value or table[min(HEIGHT - 1, max(0, baseline))]
    top = baseline - height + 1
    for row_number, row in enumerate(pixels):
        row = row[::-1] if mirrored else row
        yy = top + row_number
        for column, color in enumerate(row):
            xx = x + column
            if color == transparent or not (0 <= xx < WIDTH and 0 <= yy < HEIGHT):
                continue
            original = priority[yy][xx]
            if original <= 2:
                lower = next((priority[sy][xx] for sy in range(yy + 1, HEIGHT)
                              if priority[sy][xx] > 2), None)
                visible = lower is None or lower <= value
            else:
                visible = original <= value
            if visible:
                visual[yy][xx] = color
                if original > 2:
                    priority[yy][xx] = value
    if border <= 3 and 0 <= baseline < HEIGHT:
        band_rows = [baseline]
        for yy in range(baseline - 1, max(-1, baseline - height), -1):
            if table[yy] != table[baseline]:
                break
            band_rows.append(yy)
        for yy in band_rows:
            for xx in range(x, x + width):
                if yy in (min(band_rows), baseline) or xx in (x, x + width - 1):
                    if 0 <= xx < WIDTH:
                        priority[yy][xx] = border
    return visual, priority


def put_maps(vram, visual, priority):
    for y in range(HEIGHT):
        for x in range(WIDTH):
            vram[(y + 36) * 160 + x] = visual[y][x] * 17
        for x in range(0, WIDTH, 2):
            vram[PRIORITY_START + y * 80 + x // 2] = priority[y][x] << 4 | priority[y][x + 1]


class AddToPicTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.temp = tempfile.TemporaryDirectory()
        cls.directory = Path(cls.temp.name)
        cls.labels = build(cls.directory)

    @classmethod
    def tearDownClass(cls):
        cls.temp.cleanup()

    def test_entire_picture_cel_module_stays_in_bank_e(self):
        # An entry point in bank E alone would miss private helpers in CODE.
        lines = (self.directory / "fixture.map").read_text().splitlines()
        segments = []
        for line in lines[lines.index("pictureCel.o:") + 1:]:
            if not line.startswith((" ", "\t")):
                break
            segments.append(line.split()[0])
        self.assertEqual(segments, [f"BANKRAM{PAINTER_BANK:02X}"])
        self.assertTrue(0xA000 <= self.labels["_bEDrawPictureRows"] < 0xC000)

    def check_case(self, pixels, x=11, baseline=60, value=8, border=15,
                   transparent=1, mirrored=False, priority=None, table=None,
                   irq_disabled=False, source_address=0xA100):
        visual = [[(x + 3 * y) % 16 for x in range(WIDTH)] for y in range(HEIGHT)]
        priority = priority or [[4] * WIDTH for _ in range(HEIGHT)]
        table = table or default_priority_table()
        expected_visual, expected_priority = reference(
            visual, priority, pixels, x, baseline, value, border, transparent, mirrored, table)
        memory = Memory()
        program = (self.directory / "fixture.bin").read_bytes()
        memory.ram[0x4000:0x4000 + len(program)] = program
        for bank in (5, 9, PAINTER_BANK):
            memory.bank(bank)[:] = (self.directory / f"fixture.bin.{bank:02x}").read_bytes()
        table_offset = self.labels["_b9PreComputedPriority"] - 0xA000
        memory.bank(9)[table_offset:table_offset + HEIGHT] = bytes(table)
        memory.vram[:] = bytes([0xA5]) * len(memory.vram)
        put_maps(memory.vram, visual, priority)
        expected = bytearray(memory.vram)
        put_maps(expected, expected_visual, expected_priority)

        height = len(pixels)
        width = len(pixels[0]) if height else 0
        stream = encode_rows(pixels, transparent)
        self.assertGreaterEqual(source_address, 0xA000)
        self.assertLessEqual(source_address + len(stream), 0xC000)
        source_offset = source_address - 0xA000
        memory.bank(BITMAP_BANK)[source_offset:source_offset + len(stream)] = stream
        # A final fixed-size refill may copy beyond the resource's last row.
        # Poison those bytes so reading them as cel data would change pixels.
        memory.ram[0xC000:0xC200] = bytes([0xE7]) * 0x200
        # Cel layout from graphics.h: width, height, transparency, bmp,
        # bitmapBank, flipped, then the unused split-bitmap fields.
        memory.ram[0x3000:0x300D] = bytes([
            width, height, transparent, source_address & 255, source_address >> 8,
            BITMAP_BANK, int(mirrored), 0, 0, 0, 1, 1, 1])
        memory[0] = 0x55
        memory.addr, memory.mode = [0x1FFFF, 0x12345], [0x18, 0x40]
        memory.ctrl, memory.fx = 0x0B, 0xF7
        saved_vera = (memory.addr[:], memory.mode[:], memory.ctrl, memory.fx)

        stack = 0x3800
        args = bytes([value]) + (baseline & 65535).to_bytes(2, "little") + \
            (x & 65535).to_bytes(2, "little") + (0x3000).to_bytes(2, "little")
        memory.ram[stack - len(args):stack] = args
        sp = self.labels["c_sp"]
        memory[sp], memory[sp + 1] = (stack - len(args)) & 255, (stack - len(args)) >> 8
        self.assertTrue(0xA000 <= self.labels["_bEDrawCelToPicture"] < 0xC000)
        self.assertLess(self.labels["_fixtureDrawCelToPicture"], 0xA000)
        cpu = MPU(memory=memory, pc=self.labels["_fixtureDrawCelToPicture"])
        cpu.a, cpu.x = border, 0
        cpu.p = 0x24 if irq_disabled else 0x20
        cpu.stPushWord(0x3FFE)
        refills = painter_entries = 0
        for _ in range(2_000_000):
            if cpu.pc == 0x3FFF:
                break
            if cpu.pc == self.labels["_bEDrawCelToPicture"] and memory[0] == PAINTER_BANK:
                painter_entries += 1
            if cpu.pc == self.labels["_b5RefreshBuffer"] and memory[0] == 5:
                refills += 1
            cpu.step()
        else:
            self.fail(f"Painter did not return (PC={cpu.pc:04X})")
        self.paint_cycles = cpu.processorCycles
        differences = [(i, actual, wanted) for i, (actual, wanted) in
                       enumerate(zip(memory.vram, expected)) if actual != wanted]
        self.assertEqual(differences[:12], [], f"{len(differences)} wrong VRAM bytes")
        self.assertEqual(memory[0], 0x55)
        self.assertEqual(painter_entries, 1)
        self.assertEqual(refills, (len(stream) + BUFFER_SIZE - 1) // BUFFER_SIZE
                         if width and height else 0)
        if width and height:
            # A completed paint leaves plain VERA access selected. Its address
            # pointers and increment settings are scratch state for the call.
            self.assertEqual((memory.ctrl, memory.fx), (0, 0))
        else:
            # The empty-cel fast path must not disturb any hardware state.
            self.assertEqual((memory.addr, memory.mode, memory.ctrl, memory.fx), saved_vera)
        self.assertEqual(cpu.p & 4, 4 if irq_disabled else 0)
        depth = self.labels["_pictureIrqDepth"]
        self.assertEqual(memory[depth] | memory[depth + 1] << 8, 0)
        self.assertEqual(cpu.sp, 255)
        self.assertEqual(memory[sp] | memory[sp + 1] << 8, stack)
        self.assertEqual(memory[self.labels["fixtureAllInvalidations"]], int(bool(width and height)))
        self.assertEqual(memory[self.labels["fixtureSingleInvalidations"]], 0)
        if width and height:
            self.assertEqual(memory[self.labels["fixtureInvalidationBank"]], 14)
            call_depth = self.labels["fixtureInvalidationDepth"]
            self.assertEqual(memory[call_depth] | memory[call_depth + 1] << 8, 1)
            self.assertEqual(memory[self.labels["fixtureInvalidationI"]], 4 if irq_disabled else 0)
        return memory

    def test_force_update_invalidates_only_the_command_operand(self):
        for entry in (0, 4, 19, 255):
            for disabled in (False, True):
                with self.subTest(entry=entry, irq_disabled=disabled):
                    memory = Memory()
                    program = (self.directory / "fixture.bin").read_bytes()
                    memory.ram[0x4000:0x4000 + len(program)] = program
                    for bank, suffix in ((2, "02"), (14, "0e")):
                        memory.bank(bank)[:] = (self.directory / f"fixture.bin.{suffix}").read_bytes()
                    memory[self.labels["fixtureNextOperand"]] = entry
                    memory[0] = 2
                    memory.addr, memory.mode = [0x1FFFF, 0x12345], [0x18, 0x40]
                    memory.ctrl, memory.fx = 0x0B, 0xF7
                    saved_vera = (memory.addr[:], memory.mode[:], memory.ctrl, memory.fx)
                    sp, stack = self.labels["c_sp"], 0x3800
                    memory[sp], memory[sp + 1] = stack & 255, stack >> 8
                    cpu = MPU(memory=memory, pc=self.labels["_b2Force_update"])
                    cpu.p = 0x24 if disabled else 0x20
                    cpu.stPushWord(0x3FFE)
                    for _ in range(10000):
                        if cpu.pc == 0x3FFF:
                            break
                        cpu.step()
                    else:
                        self.fail("force.update did not return")
                    self.assertEqual(memory[self.labels["fixtureOperandReads"]], 1)
                    self.assertEqual(memory[self.labels["fixtureSingleInvalidations"]], 1)
                    self.assertEqual(memory[self.labels["fixtureInvalidatedEntry"]], entry)
                    self.assertEqual(memory[self.labels["fixtureAllInvalidations"]], 0)
                    self.assertEqual(memory[self.labels["fixtureInvalidationBank"]], 14)
                    self.assertEqual(memory[self.labels["fixtureInvalidationI"]], 4 if disabled else 0)
                    self.assertEqual((memory[0], cpu.p & 4, cpu.sp), (2, 4 if disabled else 0, 255))
                    self.assertEqual(memory[sp] | memory[sp + 1] << 8, stack)
                    self.assertEqual((memory.addr, memory.mode, memory.ctrl, memory.fx), saved_vera)
                    self.assertEqual(memory.vram, bytes(len(memory.vram)))

    def test_original_colors_transparency_and_neighbor_nibbles(self):
        pixels = [[0, 1, 2, 15, 1], [1, 0, 8, 1, 1], [4, 7, 1, 0, 12]]
        for x in (10, 11):
            with self.subTest(x=x):
                self.check_case(pixels, x=x)
        # Even when no source pixel is opaque, a nonempty cel must finish
        # with the same defined VERA mode and leave the picture untouched.
        for disabled in (False, True):
            with self.subTest(transparent_only=True, irq_disabled=disabled):
                self.check_case([[1] * 5 for _ in range(3)], irq_disabled=disabled)

    def test_priority_comparison_and_existing_control_pixels(self):
        priority = [[(x * 3 + y * 5) % 16 for x in range(WIDTH)] for y in range(HEIGHT)]
        pixels = [[(x + y) % 16 for x in range(9)] for y in range(5)]
        for value in (4, 8, 15):
            with self.subTest(priority=value):
                self.check_case(pixels, value=value, priority=priority)

    def test_control_columns_use_downward_priority_and_keep_control_values(self):
        priority = [[4] * WIDTH for _ in range(HEIGHT)]
        for y in range(59, HEIGHT):
            for x in range(11, 16):
                priority[y][x] = x % 3
        for x, value in zip(range(11, 15), (15, 8, 4, 3)):
            priority[64][x] = value
        self.check_case([[0, 2, 4, 8, 15], [2, 4, 8, 15, 0]], priority=priority)

    def test_mirrored_cel_uses_original_rle_with_reversed_columns(self):
        pixels = [[0, 2, 1, 3, 4], [1, 7, 8, 1, 15], [12, 1, 1, 1, 0]]
        for x in (10, 11):
            with self.subTest(x=x):
                self.check_case(pixels, x=x, mirrored=True)

    def test_priority_zero_uses_baseline_table_and_restores_ram_bank(self):
        pixels = [[0, 4, 8, 12]]
        for baseline in (47, 48, 59, 60):
            with self.subTest(baseline=baseline):
                self.check_case(pixels, baseline=baseline, value=0)
        custom = [4] * 100 + [12] * 68
        self.check_case(pixels, baseline=110, value=0, table=custom)

    def test_control_border_uses_priority_band_height(self):
        pixels = [[1] * 5 for _ in range(18)]
        pixels[0][2] = 0
        for border in range(4):
            with self.subTest(border=border):
                self.check_case(pixels, baseline=130, border=border)
        self.check_case([[0] for _ in range(4)], baseline=60, border=2)

    def test_clipping_keeps_all_other_vram_untouched(self):
        pixels = [[0, 2, 1, 4, 15], [1, 4, 7, 0, 12], [8, 1, 15, 0, 1]]
        for x, baseline in ((-2, 1), (158, 169), (-10, 60), (11, -1)):
            with self.subTest(x=x, baseline=baseline):
                self.check_case(pixels, x=x, baseline=baseline)

    def test_three_bars_fit_in_one_frame_of_cpu_time(self):
        # Synthetic title lettering. Time only the wrapped painter, including
        # the initial banked copy. IRQ delivery is tested separately.
        row = [12] * 8 + [1] * 12 + [12] * 8 + [1] * 12 + [12] * 8
        self.check_case([row] * 32, x=11, baseline=60)
        self.assertLess(self.paint_cycles, 8_000_000 // 60)

    def test_runs_crossing_screen_edges_and_priority_bytes(self):
        # The first and last visible runs can both be partial. In reverse
        # order a 255-pixel source also tests an origin beyond byte range.
        row = [2] * 15 + [1] * 15 + [0] * 13 + [15] * 11 + [3] * 9
        pixels = [(row * 4 + [8] * 3)[offset:] + [7] * offset for offset in range(3)]
        for x in (-98, -4, 3, 153):
            for mirrored in (False, True):
                with self.subTest(x=x, mirrored=mirrored):
                    self.check_case(pixels, x=x, baseline=1, mirrored=mirrored)

    def test_packed_pair_with_one_control_and_one_display_priority(self):
        priority = [[4] * WIDTH for _ in range(HEIGHT)]
        priority[166][10:18] = [0, 4, 4, 1, 2, 4, 4, 0]
        priority[167][10:18] = [9, 4, 4, 8, 7, 4, 4, 15]
        self.check_case([[12] * 8], x=10, baseline=166, priority=priority)
        priority[167][10:18] = [0, 4, 4, 1, 2, 4, 4, 0]
        self.check_case([[12] * 8], x=10, baseline=167, priority=priority)

    def test_long_rle_preserves_irq_state_and_leaves_plain_vera_access(self):
        pixels = [[(x + y) % 16 for x in range(32)] for y in range(20)]
        self.check_case(pixels, x=40, baseline=100, irq_disabled=True)

    def test_buffer_refills_keep_runs_and_row_terminators_aligned(self):
        # 249 single-pixel runs plus the terminator make exactly 250 bytes.
        # Thus a new run starts at offsets 500 and 1000 after two full rows.
        rows = [[2 + (x & 1) for x in range(249)] for _ in range(6)]
        stream = encode_rows(rows, 1)
        self.assertEqual(len(stream), 1500)
        self.assertEqual((stream[499], stream[999]), (0, 0))
        self.assertNotEqual(stream[500], 0)
        self.assertNotEqual(stream[1000], 0)
        self.check_case(rows, x=-45, value=0, border=2, mirrored=True)

        # The first row omits one transparent tail pixel. The next row's
        # terminator is then the first byte of the second 500-byte refill.
        rows = [[2 + (x & 1) for x in range(250)] for _ in range(5)]
        rows[0][-1] = 1
        stream = encode_rows(rows, 1)
        self.assertGreater(len(stream), 1000)
        self.assertNotEqual(stream[499], 0)
        self.assertEqual(stream[500], 0)
        self.check_case(rows, x=-45, value=0, border=2)

    def test_final_buffer_refill_can_extend_past_the_bitmap_bank(self):
        pixels = [[2 + (x & 1) for x in range(31)] for _ in range(20)]
        stream = encode_rows(pixels, 1)
        self.assertGreater(len(stream), BUFFER_SIZE)
        # The cel itself stays in one bank, ending exactly at $BFFF. The
        # existing fixed-size copy may fetch unused ROM bytes after its end.
        self.check_case(pixels, source_address=0xC000 - len(stream),
                        value=0, border=2, irq_disabled=True)

    def test_empty_cel_preserves_machine_and_video_state(self):
        for disabled in (False, True):
            with self.subTest(irq_disabled=disabled):
                self.check_case([], irq_disabled=disabled)
                self.check_case([[]], irq_disabled=disabled)


if __name__ == "__main__":
    unittest.main()

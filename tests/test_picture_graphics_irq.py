"""Interrupt production cel painting and flood filling with the real sound IRQ.

Uses the IRQ/sound/timer fixture from test_picture_irq. The only extra device
model is VERA's four-byte cache write and read-ahead behavior, following r49
video.c. Synthetic pictures have an independent pixel reference; whole VRAM
is checked except the PSG registers that the sound handler intentionally uses.
"""

from collections import deque
from pathlib import Path
import tempfile
import unittest

from py65.devices.mpu65c02 import MPU
from test_add_to_pic import (default_priority_table, encode_rows, put_maps, reference,
                             sprite_invalidation_fixture, buffered_painter_sources,
                             BUFFER_SIZE, PAINTER_BANK, BITMAP_BANK)
import test_picture_irq as irq


SRC = Path(__file__).resolve().parents[1] / "src"
WIDTH, HEIGHT = 160, 168
PRIORITY_START = 0x9600
RETURN = 0x1FFF
STACK = 0x9800


class GraphicsMemory(irq.Memory):
    """The IRQ model plus the actual fill routines' VERA cache operations."""

    def __init__(self):
        super().__init__()
        self.prefetched = [0, 0]
        self.cache_writes = 0

    def refresh(self, port):
        self.prefetched[port] = self.vram[self.addr[port]]

    def __getitem__(self, address):
        if address in (0x9F23, 0x9F24):
            port = address - 0x9F23
            self.data_accesses.append(("read", port, self.addr[port], self.fx))
            if self.fx & 0x3F:
                raise AssertionError("Unexpected active FX mode on a data read")
            value = self.prefetched[port]
            self.increment(port)
            self.refresh(port)
            return value
        return super().__getitem__(address)

    def __setitem__(self, address, value):
        value &= 255
        if address in (0x9F23, 0x9F24):
            port = address - 0x9F23
            target = self.addr[port]
            self.data_accesses.append(("write", port, target, self.fx))
            if 0x1F9C0 <= target < 0x1FA00 and self.fx:
                raise AssertionError("Sound IRQ wrote PSG with FX enabled")
            self.increment(port)
            if self.fx:
                if self.fx != 0x40 or self.mult_control & 0x10:
                    raise AssertionError("Unexpected FX mode on a picture write")
                self.cache_writes += 1
                target &= 0x1FFFC
                for byte, cached in enumerate(self.cache):
                    mask = value >> (2 * byte) & 3
                    old = self.vram[target + byte]
                    if mask == 0:
                        self.vram[target + byte] = cached
                    elif mask == 1:
                        self.vram[target + byte] = old & 15 | cached & 0xF0
                    elif mask == 2:
                        self.vram[target + byte] = old & 0xF0 | cached & 15
            else:
                self.vram[target] = value
            self.vram_writes += 1
            self.refresh(port)
            return
        super().__setitem__(address, value)
        if address in (0x9F20, 0x9F21, 0x9F22):
            self.refresh(self.ctrl & 1)


def graphics_source():
    helpers = (SRC / "helpersAsm.s").read_text()
    start = helpers.index(".macro REFRESH_BUFFER_ABS")
    end = helpers.index(";Assumes args are in a/x and C stack", start)
    # TMP's production definition is in wordsAsm.s; fillStack.s shares it.
    source = '\n.import popa, popax, pusha, pushax, _b5RefreshBuffer\nTMP = ZP_TMP_6\n'
    source += helpers[start:end]
    for path in ("lineDrawing.s", "fillStack.s", "fillAsm.s"):
        source += irq.without_dependencies(path)
    source += '''
.segment "CODE"
_picColour: .byte 6
_priColour: .byte 9
_picDrawEnabled: .byte 1
_priDrawEnabled: .byte 1
.segment "BANKRAM09"
_b9PreComputedPriority: .res 256, 0
.export _b9PreComputedPriority
'''
    return source + sprite_invalidation_fixture()


def video_state(memory):
    return (tuple(memory.addr), tuple(memory.mode), memory.ctrl, memory.fx,
            bytes(memory.cache), memory.cache_index, memory.cache_nibble_index,
            memory.mult_control, memory.accumulator, bytes(memory.composer))


class PictureGraphicsIrqTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.temp = tempfile.TemporaryDirectory()
        cls.directory = Path(cls.temp.name)
        cls.labels = irq.build(
            cls.directory, extra_asm=graphics_source(),
            c_sources=(SRC / "pictureCel.c", *buffered_painter_sources(cls.directory)),
            extra_exports=("_b8SetupLineTables", "_b8AsmPlotPriHLineFast",
                           "_b8AsmFloodFill", "_b8AsmFloodFillVisOnly",
                           "_picColour", "_priColour", "_picDrawEnabled",
                           "_priDrawEnabled"))

    @classmethod
    def tearDownClass(cls):
        cls.temp.cleanup()

    def memory(self):
        memory = irq.load(self.directory, self.labels, GraphicsMemory)
        irq.setup_sound(memory, self.labels)
        # Long notes keep both normal and latched-noise channels active during
        # the whole draw. The real handler must decrement them on every VSYNC.
        for offset in (0, 0x10):
            memory.bank(0x40)[offset:offset + 2] = (60000).to_bytes(2, "little")
        memory[0] = 6
        memory[self.labels["b6Hund"]] = 59
        memory[0x400 + 11] = 7
        memory[0], memory[1] = 8, 5
        memory.vram[:] = bytes((i * 37 + 17) & 255 for i in range(0x20000))
        memory.cache_index, memory.cache_nibble_index = 3, 1
        memory.mult_control, memory.accumulator = 0x0F, 0x123456
        irq.word(memory, self.labels["c_sp"], STACK)
        return memory

    def inject(self, cpu, memory):
        registers = (cpu.a, cpu.x, cpu.y, cpu.p & ~0x10, cpu.sp)
        state = video_state(memory)
        banks = memory[0], memory[1]
        zp = bytes(memory.ram[:256])
        self.assertGreater(irq.interrupt(cpu, memory), 0)
        self.assertEqual((cpu.a, cpu.x, cpu.y, cpu.p & ~0x10, cpu.sp), registers)
        self.assertEqual(video_state(memory), state)
        self.assertEqual((memory[0], memory[1]), banks)
        allowed = set(range(self.labels["_ZP_CURRENTLY_PLAYING_NOTE_1"],
                            self.labels["_ZP_CURRENTLY_PLAYING_NOTE_1"] + 8))
        for name in ("SOUND_SREG", "IRQ_TMP_2"):
            allowed.update(range(self.labels[name], self.labels[name] + 2))
        self.assertFalse([i for i in range(256)
                          if memory.ram[i] != zp[i] and i not in allowed])

    def run_routine(self, memory, name, a=0, x=0, y=0, p=0x20, interrupted=True):
        cpu = MPU(memory=memory, pc=self.labels[name])
        cpu.a, cpu.x, cpu.y, cpu.p = a, x, y, p
        cpu.stPushWord(RETURN - 1)
        interrupts = masked_writes = active_cache = attempts = 0
        refill_calls = painter_entries = 0
        attempted_banks, interrupt_banks = set(), set()
        depth = self.labels["_pictureIrqDepth"]
        for step in range(3_000_000):
            if cpu.pc == RETURN:
                break
            guarded = irq.word(memory, depth) != 0
            opcode = memory[cpu.pc]
            pending_mask = memory.fx == 0x40 and cpu.a != 0 and opcode == 0x8D and \
                memory[cpu.pc + 1] == 0x23 and memory[cpu.pc + 2] == 0x9F
            if cpu.pc == self.labels["_bEDrawCelToPicture"] and memory[0] == PAINTER_BANK:
                painter_entries += 1
            if cpu.pc == self.labels["_b5RefreshBuffer"] and memory[0] == 5:
                refill_calls += 1
            # Exercise the first helper-bank and source-bank instructions,
            # rather than hoping a periodic IRQ happens during a refill.
            refill_irq = memory[0] in (5, BITMAP_BANK) and memory[0] not in attempted_banks
            if interrupted and guarded and (step % 701 == 0 or pending_mask or refill_irq):
                attempts += 1
                attempted_banks.add(memory[0])
                if cpu.p & 4:
                    self.assertEqual(irq.interrupt(cpu, memory), 0)
                else:
                    active_cache += bool(memory.fx & 0x40)
                    masked_writes += bool(pending_mask)
                    self.inject(cpu, memory)
                    interrupts += 1
                    interrupt_banks.add(memory[0])
            cpu.step()
        else:
            self.fail(f"{name} did not return at PC={cpu.pc:04X}")
        self.assertEqual(cpu.sp, 255)
        return cpu, dict(interrupts=interrupts, masked_writes=masked_writes,
                         active_cache=active_cache, attempts=attempts,
                         refill_calls=refill_calls, painter_entries=painter_entries,
                         attempted_banks=attempted_banks, interrupt_banks=interrupt_banks)

    def assert_vram(self, memory, expected):
        differences = [i for i, (actual, wanted) in enumerate(zip(memory.vram, expected))
                       if actual != wanted and not 0x1F9C0 <= i < 0x1FA00]
        self.assertEqual(differences[:12], [], f"{len(differences)} wrong VRAM bytes")

    def assert_sound_ticks(self, memory, count):
        self.assertGreater(count, 1)
        self.assertEqual(irq.word(memory, self.labels["_vSyncCounter"]), count)
        self.assertEqual(memory[0x400 + 11], 7 + (59 + count) // 60)
        self.assertEqual(memory.bank(6)[self.labels["b6Hund"] - 0xA000], (59 + count) % 60)
        ticks = self.labels["_bBCh1Ticks"] - 0xA000
        for channel in (2, 3):
            actual = int.from_bytes(memory.bank(11)[ticks + channel * 2:ticks + channel * 2 + 2], "little")
            self.assertEqual(actual, 60000 - count + 1)
        for name in ("fixtureInputCalls", "fixtureMenuCalls", "fixtureStatusCalls", "fixtureKernelCalls"):
            self.assertEqual(memory[self.labels[name]], 0)

    def test_priority_cache_span_survives_irq_before_partial_nibble_write(self):
        memory = self.memory()
        irq.call(memory, self.labels, "_b8SetupLineTables")
        token = irq.call(memory, self.labels, "_beginPictureUpdate").a
        expected = bytearray(memory.vram)
        x0, x1, yy = 3, 94, 57
        for xx in range(x0, x1 + 1):
            address = PRIORITY_START + yy * 80 + xx // 2
            expected[address] &= 0xF0 if xx & 1 else 0x0F
        memory[0xAF], memory[0xB3] = 0, x0  # COLOR and X0_VAL in production.
        _, counts = self.run_routine(memory, "_b8AsmPlotPriHLineFast", a=x1, y=yy)
        irq.call(memory, self.labels, "_endPictureUpdate", a=token)
        self.assert_vram(memory, expected)
        self.assertGreater(memory.cache_writes, 0)
        self.assertGreater(counts["masked_writes"], 0)
        self.assertGreater(counts["active_cache"], 0)
        self.assert_sound_ticks(memory, counts["interrupts"])

    def flood(self, visual_enabled):
        memory = self.memory()
        visual = [[3] * WIDTH for _ in range(HEIGHT)]
        priority = [[12] * WIDTH for _ in range(HEIGHT)]
        for yy in range(52, 77):
            for xx in range(11, 87):
                if not (41 <= xx <= 44 and 58 <= yy <= 70):
                    visual[yy][xx], priority[yy][xx] = 15, 4
        # This second white region must stay untouched by the seed above it.
        for yy in range(82, 86):
            for xx in range(30, 37):
                visual[yy][xx], priority[yy][xx] = 15, 4
        put_maps(memory.vram, visual, priority)
        expected = bytearray(memory.vram)
        seed = 20, 60
        seen, queue = {seed}, deque([seed])
        while queue:
            xx, yy = queue.popleft()
            for nx, ny in ((xx - 1, yy), (xx + 1, yy), (xx, yy - 1), (xx, yy + 1)):
                if 0 <= nx < WIDTH and 0 <= ny < HEIGHT and (nx, ny) not in seen and \
                        (visual[ny][nx] == 15 if visual_enabled else priority[ny][nx] == 4):
                    seen.add((nx, ny))
                    queue.append((nx, ny))
        for xx, yy in seen:
            if visual_enabled:
                visual[yy][xx] = 6
            priority[yy][xx] = 9 if visual_enabled else 0
        put_maps(expected, visual, priority)
        irq.call(memory, self.labels, "_b8SetupLineTables")
        token = irq.call(memory, self.labels, "_beginPictureUpdate").a
        memory[self.labels["_picDrawEnabled"]] = int(visual_enabled)
        memory[self.labels["_priDrawEnabled"]] = 1
        memory[self.labels["_picColour"]] = 6
        memory[self.labels["_priColour"]] = 9 if visual_enabled else 0
        memory[STACK - 1] = seed[1]
        irq.word(memory, self.labels["c_sp"], STACK - 1)
        _, counts = self.run_routine(memory, "_b8AsmFloodFill", a=seed[0])
        irq.call(memory, self.labels, "_endPictureUpdate", a=token)
        self.assert_vram(memory, expected)
        self.assertEqual(irq.word(memory, self.labels["c_sp"]), STACK)
        self.assertGreater(counts["active_cache"], 0)
        self.assertGreater(counts["masked_writes"], 0)
        self.assert_sound_ticks(memory, counts["interrupts"])

    def test_real_dual_plane_flood_keeps_scan_stack_and_both_ports(self):
        self.flood(True)

    def test_real_priority_only_flood_keeps_zero_color_and_nibble_boundaries(self):
        self.flood(False)

    def painter(self, disabled, nested=False):
        memory = self.memory()
        width, height = 52, 24
        pixels = [[(xx + 3 * yy) % 16 for xx in range(width)] for yy in range(height)]
        visual = [[(xx + yy) % 16 for xx in range(WIDTH)] for yy in range(HEIGHT)]
        priority = [[4] * WIDTH for _ in range(HEIGHT)]
        for yy in range(54, HEIGHT):
            priority[yy][13] = 0  # A control column with no lower priority.
            priority[yy][17] = 2
        priority[85][17] = 15  # A column whose lower priority hides cel pixels.
        table = default_priority_table()
        expected_visual, expected_priority = reference(
            visual, priority, pixels, 11, 73, 0, 2, 1, True, table)
        put_maps(memory.vram, visual, priority)
        expected = bytearray(memory.vram)
        put_maps(expected, expected_visual, expected_priority)
        offset = self.labels["_b9PreComputedPriority"] - 0xA000
        memory.bank(9)[offset:offset + HEIGHT] = bytes(table)
        stream = encode_rows(pixels, 1)
        self.assertGreater(len(stream), 2 * BUFFER_SIZE)
        memory.bank(BITMAP_BANK)[0x100:0x100 + len(stream)] = stream
        memory.ram[0x1000:0x100D] = bytes([
            width, height, 1, 0, 0xA1, BITMAP_BANK, 1, 0, 0, 0, 1, 1, 1])
        memory[0] = 0x55
        memory.addr, memory.mode, memory.ctrl, memory.fx = [0x1FFFF, 0x12345], [0x18, 0x40], 0x0B, 0xF4
        memory.cache[:] = bytes([0x13, 0x57, 0x9B, 0xDF])
        saved = video_state(memory)
        args = bytes([0]) + (73).to_bytes(2, "little") + \
            (11).to_bytes(2, "little") + (0x1000).to_bytes(2, "little")
        memory.ram[STACK - len(args):STACK] = args
        irq.word(memory, self.labels["c_sp"], STACK - len(args))
        if nested:
            outer_token = irq.call(memory, self.labels, "_beginPictureUpdate",
                                   p=0x24 if disabled else 0x20).a
        self.assertTrue(0xA000 <= self.labels["_bEDrawCelToPicture"] < 0xC000)
        self.assertLess(self.labels["_fixtureDrawCelToPicture"], 0xA000)
        cpu, counts = self.run_routine(memory, "_fixtureDrawCelToPicture", a=2,
                                      p=0x24 if disabled else 0x20)
        if nested and not disabled:
            # The caller's outer guard must still protect the next IRQ after
            # painting returns, including the new plain-access VERA state.
            self.inject(cpu, memory)
            counts["interrupts"] += 1
        self.assert_vram(memory, expected)
        self.assertEqual((memory.ctrl, memory.fx), (0, 0))
        # Address ports may change across the whole paint. Cache contents,
        # multiplier state and display configuration must remain untouched.
        # inject() separately requires exact VERA preservation at each IRQ.
        self.assertEqual(video_state(memory)[4:], saved[4:])
        self.assertEqual(memory[0], 0x55)
        self.assertEqual(counts["painter_entries"], 1)
        self.assertEqual(counts["refill_calls"], (len(stream) + BUFFER_SIZE - 1) // BUFFER_SIZE)
        self.assertTrue({5, BITMAP_BANK} <= counts["attempted_banks"])
        self.assertEqual(cpu.p & 4, 4 if disabled else 0)
        self.assertEqual(irq.word(memory, self.labels["c_sp"]), STACK)
        self.assertEqual(irq.word(memory, self.labels["_pictureIrqDepth"]), int(nested))
        self.assertEqual(memory[self.labels["fixtureAllInvalidations"]], 1)
        self.assertEqual(memory[self.labels["fixtureInvalidationBank"]], 14)
        self.assertEqual(irq.word(memory, self.labels["fixtureInvalidationDepth"]), 1 + int(nested))
        self.assertEqual(memory[self.labels["fixtureInvalidationI"]], 4 if disabled else 0)
        if disabled:
            self.assertGreater(counts["attempts"], 0)
            self.assertEqual(counts["interrupts"], 0)
            self.assertEqual(irq.word(memory, self.labels["_vSyncCounter"]), 0)
        else:
            self.assertTrue({5, BITMAP_BANK} <= counts["interrupt_banks"])
            self.assert_sound_ticks(memory, counts["interrupts"])
            self.assertTrue(any(port == 1 and 0x1F9C0 <= address < 0x1FA00
                                for _, port, address, _ in memory.data_accesses))
        if nested:
            state = video_state(memory)
            ended = irq.call(memory, self.labels, "_endPictureUpdate", a=outer_token, p=cpu.p)
            self.assertEqual(irq.word(memory, self.labels["_pictureIrqDepth"]), 0)
            self.assertEqual(ended.p & 4, 4 if disabled else 0)
            self.assertEqual(memory[0], 0x55)
            self.assertEqual(video_state(memory), state)

    def test_banked_mirrored_painter_keeps_sound_running_and_leaves_plain_vera_access(self):
        for nested in (False, True):
            with self.subTest(nested=nested):
                self.painter(False, nested=nested)

    def test_painter_preserves_an_already_disabled_callers_irq_state(self):
        for nested in (False, True):
            with self.subTest(nested=nested):
                self.painter(True, nested=nested)


if __name__ == "__main__":
    unittest.main()

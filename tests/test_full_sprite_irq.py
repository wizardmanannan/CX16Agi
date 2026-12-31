"""Interrupt the fully linked sprite renderer with its production sound IRQ.

The default builds this checkout in a TemporaryDirectory using CC65_BIN or
cl65 on PATH. An explicit CX16AGI_BUILD can select an existing matching build
with assembler debug symbols. No game assets are required. A stale build fails
instead of silently testing a different version. Rendering, allocation, C
helpers and the guarded IRQ all execute from the linked program. The fixtures
model r49's two IRQ return frames and the JSRFAR bank switch.
"""

import hashlib
import json
import os
from pathlib import Path
import re
import tempfile
import unittest

from py65.devices.mpu65c02 import MPU
from test_picture_graphics_irq import GraphicsMemory, video_state
from test_add_to_pic import encode_rows
from test_picture_irq import interrupt, setup_sound, word
from build_engine import build_engine


ROOT = Path(__file__).resolve().parents[1]
STACK, RETURN = 0x9000, 0x7FFF
TAB, METADATA, VIEW, CEL = 0x6000, 0x6100, 0x6200, 0x6300
ENTRY, VIEW_NUMBER = 4, 10


def labels_from_build(directory):
    labels = {line.split()[2].lstrip("."): int(line.split()[1], 16)
              for line in (directory / "agi.lbl").read_text().splitlines()}
    # These private labels are needed to measure IRQs inside the real renderer
    # and to exclude only the IRQ's dedicated scratch from ZP preservation.
    wanted = {"custom_irq_handler", "SOUND_SREG", "IRQ_TMP_2", "b6Hund",
              "celToVeraLowRam_end", "celToVeraLowRam_skipBasedOnPriority",
              "b4ShakeScreen", "b9UpdateObjects", "cwCurrentCode"}
    for line in (directory / "agi.dbg").read_text().splitlines():
        if not line.startswith("sym\t"):
            continue
        name = re.search(r'\bname="([^"]+)"', line)
        value = re.search(r"\bval=(0x[0-9A-Fa-f]+|[0-9]+)", line)
        if name and value and name[1] in wanted:
            labels[name[1]] = int(value[1], 0)
    missing = wanted.difference(labels)
    if missing:
        raise AssertionError(f"Missing debug labels: {sorted(missing)}")
    return labels


class FullSpriteIrqTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.temp = tempfile.TemporaryDirectory()
        cls.build = Path(os.environ["CX16AGI_BUILD"]).resolve() if "CX16AGI_BUILD" in os.environ else \
            build_engine(ROOT, Path(cls.temp.name))
        cls.labels = labels_from_build(cls.build)
        report = cls.build / "build_report.json"
        if report.exists():
            recorded = json.loads(report.read_text())["source_sha256"]
            for name in ("view.c", "viewAsm.s", "celToVera.s", "irqAsm.s", "screenShake.s",
                         "spriteAllocatorAsm.s", "spriteReuse.s"):
                actual = hashlib.sha256((ROOT / "src" / name).read_bytes()).hexdigest()
                if actual != recorded.get(name, recorded.get("src/" + name)):
                    raise AssertionError(f"Stale linked build: src/{name}")

    @classmethod
    def tearDownClass(cls):
        cls.temp.cleanup()

    def run_code(self, memory, name, bank=None, a=0, x=0, p=0x24,
                 interrupted=False, limit=2_000_000):
        if bank is not None:
            memory[0] = bank
        cpu = MPU(memory=memory, pc=self.labels[name])
        cpu.a, cpu.x, cpu.p = a, x, p
        cpu.stPushWord(RETURN - 1)
        accepted = rendering = attempts = conversions = 0
        for step in range(limit):
            if cpu.pc == RETURN:
                break
            if cpu.pc == self.labels["_celToVera"]:
                conversions += 1
            if interrupted and step % 701 == 0 and word(memory, self.labels["_pictureIrqDepth"]):
                attempts += 1
                if cpu.p & 4:
                    self.assertEqual(interrupt(cpu, memory), 0)
                else:
                    in_renderer = self.labels["_celToVera"] <= cpu.pc <= self.labels["celToVeraLowRam_end"]
                    self.check_interrupt(cpu, memory)
                    accepted += 1
                    rendering += in_renderer
            cpu.step()
        else:
            self.fail(f"{name} did not return: bank={memory[0]:02X}, PC={cpu.pc:04X}")
        self.assertEqual(cpu.sp, 255)
        return cpu, dict(interrupts=accepted, rendering=rendering, attempts=attempts,
                         conversions=conversions)

    def check_interrupt(self, cpu, memory):
        registers = (cpu.a, cpu.x, cpu.y, cpu.p & ~0x10, cpu.sp)
        vera = video_state(memory)
        banks = memory[0], memory[1]
        zp = bytes(memory.ram[:256])
        self.assertGreater(interrupt(cpu, memory), 0)
        self.assertEqual((cpu.a, cpu.x, cpu.y, cpu.p & ~0x10, cpu.sp), registers)
        self.assertEqual(video_state(memory), vera)
        self.assertEqual((memory[0], memory[1]), banks)
        allowed = set(range(self.labels["_ZP_CURRENTLY_PLAYING_NOTE_1"],
                            self.labels["_ZP_CURRENTLY_PLAYING_NOTE_1"] + 8))
        for name in ("SOUND_SREG", "IRQ_TMP_2"):
            allowed.update(range(self.labels[name], self.labels[name] + 2))
        self.assertFalse([i for i in range(256)
                          if memory.ram[i] != zp[i] and i not in allowed])

    def load(self):
        memory = GraphicsMemory()
        data = (self.build / "agi.cx16").read_bytes()
        start = int.from_bytes(data[:2], "little")
        memory.ram[start:start + len(data) - 2] = data[2:]
        for bank in range(1, 19):
            suffix = f"{bank:02X}"
            data = (self.build / f"agi.cx16.{suffix}").read_bytes()
            size = self.labels[f"__BANKRAM{suffix}_SIZE__"]
            self.assertIn(len(data), (size, size + 2))
            if size:
                memory.bank(bank)[:size] = data[-size:]
        end = self.labels["__BSS_RUN__"] + self.labels["__BSS_SIZE__"]
        self.assertLess(end, TAB, "Fixture structs overlap the linked program")
        word(memory, self.labels["sp"], STACK)
        # Real r49 dispatcher saves ROM bank and creates a second IRQ frame.
        handler = self.labels["custom_irq_handler"]
        memory.ram[0x0200:0x0213] = bytes([
            0x48, 0xA5, 1, 0x48, 0x64, 1, 0xA9, 2, 0x48,
            0xA9, 0x30, 0x48, 0x08, 0x48, 0xDA, 0x5A,
            0x4C, handler & 255, handler >> 8])
        memory.ram[0x0230:0x0235] = bytes([0x68, 0x85, 1, 0x68, 0x40])
        # Any accidental ordinary IRQ chaining must be visible to the test.
        memory.ram[0x0240:0x0247] = bytes([0xEE, 0, 3, 0x7A, 0xFA, 0x68, 0x40])
        word(memory, 0xFFFE, 0x0200)
        word(memory, self.labels["default_irq_vector"], 0x0240)
        memory[1] = 5
        self.run_code(memory, "_bDInitSpriteMemoryManager", bank=13)
        self.run_code(memory, "_bDResetSpriteMemoryManager", bank=13)
        self.run_code(memory, "_b8SetupLineTables", bank=8)
        setup_sound(memory, self.labels)
        for offset in (0, 0x10):
            memory.bank(0x40)[offset:offset + 2] = (60000).to_bytes(2, "little")
        memory[0] = 6
        memory[self.labels["b6Hund"]] = 59
        memory[0x400 + 11] = 7
        return memory

    def allocate(self, memory, count):
        addresses = []
        for _ in range(count):
            self.run_code(memory, "pusha", bank=13, a=64)
            cpu, _ = self.run_code(memory, "_bDFindFreeVramBlock", bank=13, a=64)
            address = cpu.a | cpu.x << 8 | memory[self.labels["sreg"]] << 16
            self.assertNotEqual(address, 0)
            addresses.append(address)
        return addresses

    def field(self, memory, base, name, value, size=1):
        address = base + memory[self.labels[name]]
        for i in range(size):
            memory[address + i] = value >> (i * 8) & 255

    def copy_to_bank(self, memory, source, bank, destination, size):
        data = bytes(memory[source + i] for i in range(size))
        memory[0] = bank
        for i, value in enumerate(data):
            memory[destination + i] = value

    def read_group(self, memory, address):
        memory[0] = 0x30
        return [sum(memory[address + piece * 4 + i] << (i * 8) for i in range(4))
                for piece in range(2)]

    def setup(self, memory, pixels, flipped, occupied, fresh, existing_back):
        loop_size, cel_size = memory[self.labels["_sizeOfLoop"]], memory[self.labels["_sizeOfCel"]]
        for offset, value, size in (
                ("_offsetOfCurrentLoop", 1, 1), ("_offsetOfCurrentCel", 3, 1),
                ("_offsetOfXPos", 20, 2), ("_offsetOfYPos", 85, 2),
                ("_offsetOfPriority", 5, 1), ("_offsetOfCurrentView", VIEW_NUMBER, 1),
                ("_offsetOfEntryNum", ENTRY, 1), ("_offsetOfFlags", 0x2D1, 2),
                ("_offsetOfDirection", 3, 1)):
            self.field(memory, TAB, offset, value, size)
        for offset, value, size in (
                ("_offsetOfViewMetadataBank", 0x30, 1),
                ("_offsetoOfLoopsVeraAddressesPointers", 0xA000, 2),
                ("_offsetOfVeraAddresses", 0xA100, 2),
                ("_offsetOfViewNum", VIEW_NUMBER, 1),
                ("_offsetOfBackBuffers", 0xA180, 2)):
            self.field(memory, METADATA, offset, value, size)
        for offset, value, size in (
                ("_offsetOfLoops", 0xA000, 2), ("_offsetOfLoopsBank", 0x31, 1),
                ("_offsetOfMaxVeraSlots", 2, 1), ("_offsetOfNumberOfLoops", 2, 1),
                ("_offsetOfMaxCels", 4, 1)):
            self.field(memory, VIEW, offset, value, size)
        memory[0] = 0x31
        loop = 0xA000 + loop_size
        for offset, value, size in (
                ("_offsetOfNumberOfCels", 4, 1), ("_offsetOfCels", 0xA100, 2),
                ("_offsetOfCelsBank", 0x32, 1), ("_offsetOfAllocationWidth", 3, 1),
                ("_offsetOfAllocationHeight", 3, 1)):
            self.field(memory, loop, offset, value, size)
        bitmap = 0xA100
        for cel_index in range(4):
            memory[0] = 0x32
            cel = 0xA100 + cel_index * cel_size
            for offset, value, size in (
                    ("_offsetOfCelWidth", 34, 1), ("_offsetOfCelHeight", 38, 1),
                    ("_offsetOfCelTrans", 1, 1), ("_offsetOfFlipped", int(flipped), 1),
                    ("_offsetOfSplitCelPointers", 0xA000 + cel_index * 4, 2),
                    ("_offsetOfSplitCelBank", 0x33, 1), ("_offsetOfSplitSegments", 2, 1)):
                self.field(memory, cel, offset, value, size)
            memory[0] = 0x33
            for piece in range(2):
                word(memory, 0xA000 + cel_index * 4 + piece * 2, bitmap)
                stream = encode_rows([row[piece * 32:(piece + 1) * 32] for row in pixels], 1)
                self.assertLessEqual(bitmap + len(stream), 0xC000)
                for value in stream:
                    memory[bitmap] = value
                    bitmap += 1
        memory[0] = 0x30
        word(memory, 0xA002, 0xA100)
        if not fresh:
            for piece, address in enumerate(occupied[:2]):
                memory.bank(0x30)[0x100 + 3 * 8 + piece * 4:0x104 + 3 * 8 + piece * 4] = address.to_bytes(4, "little")
                memory.vram[address:address + 2048] = bytes([0xEE]) * 2048
        if existing_back:
            self.field(memory, METADATA, "_offsetOfBackBufferSize", 128)
            for piece, address in enumerate(occupied[2:4]):
                memory.bank(0x30)[0x180 + piece * 4:0x184 + piece * 4] = address.to_bytes(4, "little")
        self.copy_to_bank(memory, TAB, 9, self.labels["_viewtab"] + ENTRY * memory[self.labels["_sizeOfViewTab"]], memory[self.labels["_sizeOfViewTab"]])
        self.copy_to_bank(memory, METADATA, 14, self.labels["_viewTableMetadata"] + ENTRY * 10, 10)
        self.copy_to_bank(memory, VIEW, 17, self.labels["_loadedViews"] + VIEW_NUMBER * memory[self.labels["_sizeOfView"]], memory[self.labels["_sizeOfView"]])
        memory[0] = 14
        word(memory, self.labels["_bESpritesUpdatedBufferPointer"], self.labels["_bESpritesUpdatedBuffer"])

    def priority(self, memory):
        priority = [[4] * 160 for _ in range(168)]
        for y in range(48, 86):
            for x in range(35, 41):
                priority[y][x] = 9
            priority[y][21] = 0
            priority[y][52] = 2
        priority[86][21] = 15
        priority[86][52] = 4
        for y in range(168):
            for x in range(0, 160, 2):
                memory.vram[0x9600 + y * 80 + x // 2] = priority[y][x] << 4 | priority[y][x + 1]
        return priority

    def expected_pieces(self, pixels, priority, flipped, left=20, top=48, object_priority=5):
        result = [bytearray(2048), bytearray(2048)]
        for y, row in enumerate(pixels):
            for x, color in enumerate(row):
                xx, yy = left + (33 - x if flipped else x), top + y
                p = priority[yy][xx]
                while p <= 2 and yy + 1 < 168:
                    yy += 1
                    p = priority[yy][xx]
                if color != 1 and (p <= 2 or p <= object_priority):
                    result[x // 32][y * 32 + x % 32] = (1 if color == 0 else color) * 17
        return result

    def assert_vram_equal(self, actual, expected):
        self.assertEqual(actual[:0x1F9C0], expected[:0x1F9C0])
        self.assertEqual(actual[0x1FA00:], expected[0x1FA00:])

    def assert_sound(self, memory, counts, disabled, rendered):
        count = counts["interrupts"]
        if disabled:
            self.assertEqual(count, 0)
        else:
            self.assertGreater(count, 0)
            if rendered:
                self.assertGreater(counts["rendering"], 0)
            ticks = self.labels["_bBCh1Ticks"] - 0xA000
            for channel in (2, 3):
                value = int.from_bytes(memory.bank(11)[ticks + channel * 2:ticks + channel * 2 + 2], "little")
                self.assertEqual(value, 60000 - count + 1)
        self.assertEqual(word(memory, self.labels["_vSyncCounter"]), count)
        self.assertEqual(memory[0x400 + 11], 7 + (59 + count) // 60)
        self.assertEqual(memory.bank(6)[self.labels["b6Hund"] - 0xA000], (59 + count) % 60)
        self.assertEqual(memory[0x0300], 0, "Ordinary IRQ handler ran while sprites were incomplete")

    def blit_case(self, mode, flipped, disabled, interrupted, manage_guard):
        memory = self.load()
        fresh = mode in ("fresh", "fallback", "front_failure")
        pressure = mode in ("fallback", "back_failure", "front_failure")
        existing_back = mode == "cached"
        occupied = self.allocate(memory, 30 if mode == "fallback" else 32 if pressure else 4)
        pixels = [[1 if y < 2 or y >= 36 or x == 0 else
                   0 if y == 18 else 2 if 5 <= x < 29 and 8 <= y < 30 else 6
                   for x in range(34)] for y in range(38)]
        self.setup(memory, pixels, flipped, occupied, fresh, existing_back)
        priority = self.priority(memory)
        before = bytes(memory.vram)
        before_free = word(memory, self.labels["_spriteFreeBlocks"])
        outer_token = None
        if not manage_guard:
            outer, _ = self.run_code(memory, "_beginPictureUpdate", bank=9,
                                     p=0x24 if disabled else 0x20)
            outer_token = outer.a
        self.run_code(memory, "pusha", bank=9, a=ENTRY)
        cpu, counts = self.run_code(memory, "_agiBlit", bank=9, a=int(manage_guard),
                                    p=0x24 if disabled else 0x20, interrupted=interrupted)
        self.assertEqual(memory[0], 9)
        self.assertEqual(cpu.p & 4, 4 if disabled else 0)
        self.assertEqual(word(memory, self.labels["sp"]), STACK)
        self.assertEqual(word(memory, self.labels["_pictureIrqDepth"]), 0 if manage_guard else 1)
        if outer_token is not None:
            ended, _ = self.run_code(memory, "_endPictureUpdate", a=outer_token, p=cpu.p)
            self.assertEqual(ended.p & 4, 4 if disabled else 0)
            self.assertEqual(word(memory, self.labels["_pictureIrqDepth"]), 0)
        front = self.read_group(memory, 0xA100 + 3 * 8)
        back = self.read_group(memory, 0xA180)
        memory[0] = 14
        start = self.labels["_bESpritesUpdatedBuffer"]
        end = word(memory, self.labels["_bESpritesUpdatedBufferPointer"])
        records = [bytes(memory[a + i] for i in range(7)) for a in range(start, end, 7)]
        queued = [int.from_bytes(record[:2], "little") << 5 for record in records]
        after_free = word(memory, self.labels["_spriteFreeBlocks"])
        success = mode not in ("back_failure", "front_failure")
        self.assertEqual(cpu.a, int(success))
        if not success:
            self.assertEqual(queued, [])
            self.assertEqual(after_free, before_free)
            self.assert_vram_equal(memory.vram, before)
        else:
            self.assertEqual(len(queued), 2)
            if mode == "fallback":
                self.assertEqual((queued, back), (front, [0, 0]))
                self.assertEqual(after_free, before_free - 128)
            elif mode == "fresh":
                self.assertEqual(queued, front)
                self.assertTrue(all(back))
                self.assertEqual(after_free, before_free - 256)
            else:
                self.assertEqual(queued, back)
                self.assertTrue(all(back))
            self.assertEqual(counts["conversions"], 2,
                             "Each piece should be converted only once per blit")
            for address, expected in zip(queued, self.expected_pieces(pixels, priority, flipped)):
                self.assertEqual(memory.vram[address:address + 2048], expected)
            positions = [(2 * (20 + 34 - piece * 32) - 64) & 65535 if flipped else 40 + piece * 64
                         for piece in range(2)]
            self.assertEqual([int.from_bytes(record[2:4], "little") for record in records], positions)
            self.assertEqual([record[4] for record in records], [84, 84])
        if interrupted:
            self.assert_sound(memory, counts, disabled, success)
        return bytes(memory.vram), (cpu.a, front, back, records, after_free)

    def check_blit(self, mode):
        for flipped in (False, True):
            for disabled in (False, True):
                for manage_guard in (False, True):
                    with self.subTest(mode=mode, mirrored=flipped, caller_irq_disabled=disabled,
                                      manages_own_guard=manage_guard):
                        baseline_vram, baseline_state = self.blit_case(mode, flipped, disabled, False, manage_guard)
                        actual_vram, actual_state = self.blit_case(mode, flipped, disabled, True, manage_guard)
                        self.assert_vram_equal(actual_vram, baseline_vram)
                        self.assertEqual(actual_state, baseline_state)

    def test_draw_shake_erase_shows_overlay_before_end_of_cycle(self):
        memory, labels = self.load(), self.labels
        pixels = [[2] * 34 for _ in range(38)]
        self.setup(memory, pixels, False, [], fresh=True, existing_back=False)
        priority = self.priority(memory)

        # Ego and ZAP share a cel and position but have separate allocations.
        # The priority-9 strip masks ego's pixels only, so order is observable.
        ego = labels["_viewtab"]
        size = memory[labels["_sizeOfViewTab"]]
        zap = ego + ENTRY * size
        memory[0] = 9
        for i in range(size):
            memory[ego + i] = memory[zap + i]
        for obj, entry, flags, depth in ((ego, 0, 0x255, 5), (zap, ENTRY, 0x244, 15)):
            self.field(memory, obj, "_offsetOfFlags", flags, 2)  # Only ego starts DRAWN.
            self.field(memory, obj, "_offsetOfEntryNum", entry)
            self.field(memory, obj, "_offsetOfPriority", depth)
            self.field(memory, obj, "_offsetOfXSize", 34)
            self.field(memory, obj, "_offsetOfYSize", 38)
        self.field(memory, ego, "_offsetOfPrevX", 18)
        self.field(memory, ego, "_offsetOfPrevY", 84)
        self.field(memory, ego, "_offsetOfStopped", 1)
        memory.bank(0x34)[:] = memory.bank(0x30)
        self.field(memory, METADATA, "_offsetOfViewMetadataBank", 0x34)
        self.copy_to_bank(memory, METADATA, 14, labels["_viewTableMetadata"], 10)

        memory[labels["_mainLoopCounter"]] = memory[labels["_lastMainLoopCounter"]] = 255
        memory.composer[4:8] = bytes([0, 160, 0, 240])
        window = labels["codeWindow"]
        memory.ram[window:window + 3] = bytes([ENTRY, 1, ENTRY])  # draw, shake, erase operands
        expected = [piece for depth in (15, 5) for piece in
                    self.expected_pieces(pixels, priority, False, object_priority=depth)]

        def run_banked(name, bank, stop):
            memory[0] = bank
            cpu = MPU(memory=memory, pc=labels[name])
            cpu.p = 0x20
            if stop == RETURN:
                cpu.stPushWord(RETURN - 1)
            returns, frames = [], 0
            for _ in range(2_000_000):
                if returns and cpu.pc == returns[-1][0]:
                    _, memory[0] = returns.pop()
                if cpu.pc == stop:
                    self.assertEqual((cpu.sp, memory[0], word(memory, labels["sp"])), (255, bank, STACK))
                    return frames
                if cpu.pc == 0xFF6E:  # r49 JSRFAR, including the nested terminator call
                    operands = cpu.stPopWord() + 1
                    returns.append((operands + 3, memory[0]))
                    cpu.stPushWord(operands + 2)
                    cpu.pc, memory[0] = word(memory, operands), memory[operands + 2]
                if cpu.waiting:
                    cpu.waiting = False  # Masked IRQ wakes WAI. Execute CLI.
                    cpu.step()
                    self.assertGreater(interrupt(cpu, memory), 0)
                    if frames == 0:
                        self.assertEqual(memory.composer[4:8], bytes([4, 164, 4, 244]))
                    for n, piece in enumerate(expected):
                        slot = 0x1FC08 + n * 8
                        attrs = memory.vram[slot:slot + 8]
                        self.assertTrue(attrs[6] & 12)
                        self.assertEqual(attrs[2:6], bytes([40 + 64 * (n % 2), 0, 84, 0]))
                        address = (int.from_bytes(attrs[:2], "little") & 0xFFF) << 5
                        self.assertEqual(memory.vram[address:address + 2048], piece)
                    frames += 1
                cpu.step()
            self.fail(f"{name} did not return")

        self.run_code(memory, "_b2Draw", bank=2, p=0x20)
        self.assertEqual(run_banked("b4ShakeScreen", 4, labels["mainLoop"]), 33)
        self.assertEqual(memory[labels["_lastMainLoopCounter"]], 0)
        memory[0] = 9
        self.assertEqual(memory[ego + memory[labels["_offsetOfPrevX"]]], 18)
        self.assertEqual(memory[ego + memory[labels["_offsetOfPrevY"]]], 84)
        self.assertEqual(memory[ego + memory[labels["_offsetOfStopped"]]], 1)

        self.run_code(memory, "_b2Erase", bank=2, p=0x20)
        self.assertEqual(memory[labels["cwCurrentCode"]], 3)
        self.assertEqual(run_banked("b9UpdateObjects", 9, RETURN), 0)
        self.assertEqual(memory[ego + memory[labels["_offsetOfPrevX"]]], 20)
        self.assertEqual(memory[ego + memory[labels["_offsetOfPrevY"]]], 85)
        self.assertEqual(memory[ego + memory[labels["_offsetOfStopped"]]], 0)
        memory[labels["_mainLoopCounter"]] += 1
        self.assertGreater(interrupt(MPU(memory=memory, pc=RETURN), memory), 0)
        active = [bool(memory.vram[0x1FC0E + 8 * n] & 12) for n in range(4)]
        self.assertEqual(active, [True, True, False, False])  # Only ego remains.

    def test_fresh_split_front_and_back_rendering(self):
        self.check_blit("fresh")

    def test_fresh_front_reserves_back_and_cached_movement_redraws_both_buffers(self):
        cases = (("new_back", False, False, False),
                 ("existing_back", True, False, False),
                 ("displaying_back", True, True, False),
                 ("pressure_reuse", True, False, True))
        pixels = [[1 if y < 2 or y >= 36 or x == 0 else
                   0 if y == 18 else 2 if 5 <= x < 29 and 8 <= y < 30 else 6
                   for x in range(34)] for y in range(38)]
        for name, existing_back, on_back, pressure in cases:
            for flipped in (False, True):
                with self.subTest(mode=name, mirrored=flipped):
                    memory = self.load()
                    occupied = self.allocate(memory, 26 if pressure else 4)
                    self.setup(memory, pixels, flipped, occupied, True, existing_back)
                    priority = self.priority(memory)
                    metadata = self.labels["_viewTableMetadata"] + ENTRY * 10
                    tab = self.labels["_viewtab"] + ENTRY * memory[self.labels["_sizeOfViewTab"]]
                    memory[0] = 14
                    self.field(memory, metadata, "_offsetOfIsOnBackBuffer", int(on_back))
                    if pressure:
                        # Cel 0 owns a compatible, unreferenced split group.
                        # The real low-memory path must transfer both pieces.
                        for piece, address in enumerate(occupied[:2]):
                            memory.bank(0x30)[0x100 + piece * 4:0x104 + piece * 4] = \
                                address.to_bytes(4, "little")
                    if existing_back:
                        for address in occupied[2:4]:
                            memory.vram[address:address + 2048] = bytes([0xDD]) * 2048
                    before_free = word(memory, self.labels["_spriteFreeBlocks"])
                    total = dict(interrupts=0, rendering=0, attempts=0)
                    for frame in range(3):
                        # Move each frame so a completed front from the previous
                        # call cannot satisfy the current priority-mask request.
                        memory[0] = 9
                        self.field(memory, tab, "_offsetOfXPos", 20 + frame, 2)
                        memory[0] = 14
                        start = self.labels["_bESpritesUpdatedBuffer"]
                        word(memory, self.labels["_bESpritesUpdatedBufferPointer"], start)
                        before_vram = bytes(memory.vram)
                        self.run_code(memory, "pusha", bank=9, a=ENTRY)
                        cpu, counts = self.run_code(memory, "_agiBlit", bank=9, a=1,
                                                    p=0x20, interrupted=True)
                        for key in total:
                            total[key] += counts[key]
                        self.assertEqual((cpu.a, cpu.p & 4, cpu.sp, memory[0]), (1, 0, 255, 9))
                        self.assertEqual(word(memory, self.labels["sp"]), STACK)
                        self.assertEqual(word(memory, self.labels["_pictureIrqDepth"]), 0)
                        self.assertEqual(counts["conversions"], 2)
                        front = self.read_group(memory, 0xA100 + 3 * 8)
                        back = self.read_group(memory, 0xA180)
                        self.assertTrue(all(front) and all(back))
                        self.assertFalse(set(front).intersection(back))
                        memory[0] = 14
                        end = word(memory, self.labels["_bESpritesUpdatedBufferPointer"])
                        self.assertEqual(end - start, 14)
                        records = [bytes(memory[a + i] for i in range(7))
                                   for a in range(start, end, 7)]
                        queued = [int.from_bytes(record[:2], "little") << 5 for record in records]
                        self.assertEqual(queued, back if frame == 1 else front)
                        self.assertEqual(memory[metadata + memory[self.labels["_offsetOfIsOnBackBuffer"]]],
                                         int(frame == 1))
                        expected_vram = bytearray(before_vram)
                        for address, expected in zip(queued, self.expected_pieces(
                                pixels, priority, flipped, left=20 + frame)):
                            self.assertEqual(memory.vram[address:address + 2048], expected)
                            expected_vram[address:address + 2048] = expected
                        self.assert_vram_equal(memory.vram, expected_vram)
                        self.assertEqual(word(memory, self.labels["_spriteFreeBlocks"]),
                                         before_free - (0 if pressure else 128 if existing_back else 256))
                        if pressure:
                            self.assertEqual(front, occupied[:2])
                            self.assertEqual(self.read_group(memory, 0xA100), [0, 0])
                        if existing_back:
                            self.assertEqual(back, occupied[2:4])
                    self.assert_sound(memory, total, False, True)

    def test_growing_back_buffer_frees_only_old_allocation_size(self):
        memory = self.load()
        front = self.allocate(memory, 2)
        old = []
        # Two 8x8 back buffer allocations followed by an unrelated neighbor.
        for _ in range(3):
            self.run_code(memory, "pusha", bank=13, a=8)
            cpu, _ = self.run_code(memory, "_bDFindFreeVramBlock", bank=13, a=8)
            address = cpu.a | cpu.x << 8 | memory[self.labels["sreg"]] << 16
            self.assertNotEqual(address, 0)
            old.append(address)
        pixels = [[6 for _ in range(34)] for _ in range(38)]
        self.setup(memory, pixels, False, front + old[:2], False, True)
        self.priority(memory)
        memory[0] = 14
        metadata = self.labels["_viewTableMetadata"] + ENTRY * 10
        self.field(memory, metadata, "_offsetOfBackBufferSize", 16)
        before_free = word(memory, self.labels["_spriteFreeBlocks"])
        self.run_code(memory, "pusha", bank=9, a=ENTRY)
        cpu, _ = self.run_code(memory, "_agiBlit", bank=9, a=1, p=0x20)
        self.assertEqual(cpu.a, 1)
        self.assertTrue(all(self.read_group(memory, 0xA180)))
        self.assertEqual(word(memory, self.labels["_spriteFreeBlocks"]), before_free - 128)
        self.run_code(memory, "_bDRunSpriteGarbageCollector", bank=13)
        self.assertEqual(word(memory, self.labels["_spriteFreeBlocks"]), before_free - 128 + 2)
        table = self.labels["_bDSpriteAllocTable"]
        for address in old[:2]:
            self.assertEqual(memory[table + (address - 0xEA00) // 32], 0)
        self.assertNotEqual(memory[table + (old[2] - 0xEA00) // 32], 0)

    def test_cached_split_front_redraws_existing_back(self):
        self.check_blit("cached")

    def test_fresh_front_fallback_after_back_allocation_failure(self):
        self.check_blit("fallback")

    def test_cached_front_failure_balances_guard_without_publishing(self):
        self.check_blit("back_failure")

    def test_front_allocation_failure_balances_guard_without_publishing(self):
        self.check_blit("front_failure")

    def test_direct_cel_wrapper_preserves_fastcall_slot_count_and_irq_state(self):
        for slots in (1, 2):
            for disabled in (False, True):
                with self.subTest(slots=slots, caller_irq_disabled=disabled):
                    memory = self.load()
                    self.priority(memory)
                    width, height = (18, 20) if slots == 1 else (34, 38)
                    pixels = [[(x + 3 * y) % 16 for x in range(width)] for y in range(height)]
                    for name, value, size in (
                            ("_offsetOfCelWidth", width, 1), ("_offsetOfCelHeight", height, 1),
                            ("_offsetOfCelTrans", 1, 1), ("_offsetOfBmp", 0xA100, 2),
                            ("_offsetOfBmpBank", 0x42, 1)):
                        self.field(memory, CEL, name, value, size)
                    stream = encode_rows(pixels, 1)
                    memory.bank(0x42)[0x100:0x100 + len(stream)] = stream
                    if slots > 1:
                        memory[0xBE] = 0x43  # SPLIT_CEL_BANK
                        word(memory, 0xC1, 0xA000)  # SPLIT_CEL_SEGMENTS
                        cursor = 0xA100
                        memory[0] = 0x43
                        for piece in range(slots):
                            word(memory, 0xA000 + piece * 2, cursor)
                            stream = encode_rows([row[piece * 32:(piece + 1) * 32] for row in pixels], 1)
                            for value in stream:
                                memory[cursor] = value
                                cursor += 1
                    opcode = self.labels["celToVeraLowRam_skipBasedOnPriority"]
                    original_opcode = memory[opcode]
                    total = dict(interrupts=0, rendering=0, attempts=0)
                    expected_vram = bytearray(memory.vram)
                    for piece in range(slots):
                        address = 0x10000 + piece * 2048
                        memory[0xB5], memory[0xC0] = width, piece + 1  # CEL_WIDTH, SPLIT_COUNTER
                        args = bytes([15, 48, 20, 32, 15]) + address.to_bytes(4, "little") + \
                            bytes([0]) + CEL.to_bytes(2, "little")
                        memory.ram[STACK - len(args):STACK] = args
                        word(memory, self.labels["sp"], STACK - len(args))
                        cpu, counts = self.run_code(memory, "_b9CelToVera", bank=9, a=slots,
                                                    p=0x24 if disabled else 0x20, interrupted=True)
                        for key in total:
                            total[key] += counts[key]
                        self.assertEqual(memory[0xBF], slots)  # NO_SPLIT_SEGMENTS was A on entry.
                        self.assertEqual(memory[0], 9)
                        self.assertEqual(word(memory, self.labels["sp"]), STACK)
                        self.assertEqual(word(memory, self.labels["_pictureIrqDepth"]), 0)
                        self.assertEqual(cpu.p & 4, 4 if disabled else 0)
                        self.assertEqual(memory[opcode], original_opcode)
                        expected = bytearray(2048)
                        for y, row in enumerate(pixels):
                            for x, color in enumerate(row[piece * 32:(piece + 1) * 32]):
                                expected[y * 32 + x] = 0 if color == 1 else (1 if color == 0 else color) * 17
                        self.assertEqual(memory.vram[address:address + 2048], expected)
                        expected_vram[address:address + 2048] = expected
                        self.assert_vram_equal(memory.vram, expected_vram)
                    self.assert_sound(memory, total, disabled, True)


if __name__ == "__main__":
    unittest.main()

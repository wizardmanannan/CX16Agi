"""Exercise AGI display commands and the linked text IRQ on a 65C02."""

import unittest

from py65.devices.mpu65c02 import MPU
import test_full_sprite_irq as full
from test_picture_irq import interrupt, word


MAP = 0xDA00
ROW_BYTES = 64 * 2


class TextDisplayTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        full.FullSpriteIrqTests.setUpClass()
        cls.engine = full.FullSpriteIrqTests()
        cls.labels = cls.engine.labels

    @classmethod
    def tearDownClass(cls):
        full.FullSpriteIrqTests.tearDownClass()

    def setUp(self):
        self.m = self.engine.load()
        self.engine.run_code(self.m, "_bFInitPaletteManager", bank=15)
        # Supply LOGIC 0 with one message in a separate bank. The actual
        # message lookup, formatter, colour selection and IRQ run unchanged.
        self.m[0] = 5
        self.m[self.labels["_currentLog"]] = 0
        logic = self.labels["_logicFiles"]
        word(self.m, self.labels["_logics"] + 5, logic)
        self.m[logic + 4] = 1
        word(self.m, logic + 5, 0xA000)
        self.m[logic + 8] = 0x31
        self.m.bank(0x31)[:2] = bytes([2, 0xA0])
        self.m.vram[MAP:MAP + 32 * ROW_BYTES] = bytes([0x80, 0x10]) * (32 * 64)

    def command(self, name, args, bank=3):
        m, labels = self.m, self.labels
        m[0] = bank
        word(m, labels["cwCurrentCode"], 0)
        start = labels["codeWindow"]
        m.ram[start:start + len(args)] = bytes(args)
        cpu = MPU(memory=m, pc=labels[name])
        cpu.p = 0x20
        cpu.stPushWord(full.RETURN - 1)
        for _ in range(500_000):
            if cpu.pc == full.RETURN:
                self.assertEqual(word(m, labels["sp"]), full.STACK)
                return
            cpu.step()
            if cpu.waiting:  # VSYNC wakes the engine's WAI.
                cpu.waiting = False
                self.assertGreater(interrupt(cpu, m), 0)
        self.fail(f"{name} did not return at {cpu.pc:04X} in bank {m[0]}")

    def display(self, message, row, col, variable=False):
        self.m.bank(0x31)[2:3 + len(message)] = message + b"\0"
        if variable:
            variables = word(self.m, self.labels["_var"])
            self.m.ram[variables + 1:variables + 4] = bytes([row, col, 1])
            self.command("_b3Display_v", [1, 2, 3])
        else:
            self.command("_b3Display", [row, col, 1])

    def test_multiline_display_after_clear_lines(self):
        # Christmas card adverts clear AGI rows 22-24, then issue a single
        # unwrapped display at (22, 1) containing explicit line breaks.
        self.command("_b4Set_text_attribute", [0, 15], bank=4)
        self.command("_b3Clear_lines", [22, 24, 15])
        lines = [b"A" * 29, b"B" * 36, b"C" * 27]
        self.display(b"\n".join(lines), 22, 1)
        start = MAP + 25 * ROW_BYTES + 2
        palette = 0x40  # The first managed palette slot after initialisation.
        for i, line in enumerate(lines):
            pos = start + i * ROW_BYTES
            self.assertEqual(self.m.vram[pos:pos + 2 * len(line):2], line)
            self.assertEqual(self.m.vram[pos + 1:pos + 2 * len(line):2], bytes([palette]) * len(line))

    def test_short_display_v_four_rows_leaves_next_row_alone(self):
        self.command("_b4Set_text_attribute", [15, 0], bank=4)
        self.display(b"A\nB\nC\nD", 5, 3, variable=True)
        start = MAP + 8 * ROW_BYTES + 6
        for i, char in enumerate(b"ABCD"):
            pos = start + i * ROW_BYTES
            self.assertEqual(self.m.vram[pos:pos + 2], bytes([char, 0x40]))
        self.assertEqual(self.m.vram[start + 4 * ROW_BYTES + 1], 0x10)

    def test_line_break_at_end_of_map_stops_before_sprite_data(self):
        self.command("_b4Set_text_attribute", [15, 0], bank=4)
        end = MAP + 32 * ROW_BYTES
        self.m.vram[end:end + ROW_BYTES] = bytes([0xA5]) * ROW_BYTES
        self.display(b"A\nB\nC\nD\nE\nF\nG\nH", 22, 1)
        self.assertEqual(self.m.vram[end - ROW_BYTES + 2:end - ROW_BYTES + 4], b"G\x40")
        self.assertEqual(self.m.vram[end:end + ROW_BYTES], bytes([0xA5]) * ROW_BYTES)

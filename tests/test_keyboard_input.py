"""Deliver buffered keyboard events through the fully linked input routine.

Only the external KERNAL GETIN boundary is supplied by a persistent queue.
Production polling, controller dispatch, direction handling and command-line
editing run from the linked engine. No game resources are required.

Run with CC65_BIN set to the cc65 bin directory (or cl65 on PATH):
    python tests/test_keyboard_input.py
An optional CX16AGI_BUILD selects an existing matching full debug build.
"""

from collections import deque
import hashlib
import json
import unittest

from py65.devices.mpu65c02 import MPU

import test_full_sprite_irq as full
from test_picture_irq import word


class KeyboardInputTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        # Composition avoids rediscovering the sprite fixture's own tests.
        full.FullSpriteIrqTests.setUpClass()
        cls.engine = full.FullSpriteIrqTests()
        cls.labels = cls.engine.labels
        report = cls.engine.build / 'build_report.json'
        if report.exists():
            recorded = json.loads(report.read_text())['source_sha256']
            for name in ('parser.c', 'controllers.c', 'keyboard.h'):
                actual = hashlib.sha256((full.ROOT / 'src' / name).read_bytes()).hexdigest()
                if actual != recorded.get(name, recorded.get('src/' + name)):
                    raise AssertionError(f'Stale linked build: src/{name}')

    @classmethod
    def tearDownClass(cls):
        full.FullSpriteIrqTests.tearDownClass()

    def scene(self, incoming=(), *, input_line=False, player_control=False):
        memory = self.engine.load()
        self.engine.run_code(memory, '_b1InitControllers', bank=1)
        memory[0] = 7
        self.variables = word(memory, self.labels['_var'])
        self.flags = word(memory, self.labels['_flag'])
        memory[self.labels['_inputLineDisplayed']] = int(input_line)
        word(memory, self.labels['_controlMode'], 0 if player_control else 1)
        return memory, deque(incoming)

    def poll(self, memory, queue, *, disabled=False):
        memory[0] = 7
        cpu = MPU(memory=memory, pc=self.labels['_b7PollKeyboard'])
        cpu.p = 0x24 if disabled else 0x20
        cpu.stPushWord(full.RETURN - 1)
        reads = []
        for _ in range(1_000_000):
            if cpu.pc == full.RETURN:
                break
            if cpu.pc == 0xFFE4:  # KERNAL GETIN: next queued PETSCII byte or zero.
                value = queue.popleft() if queue else 0
                reads.append(value)
                cpu.a = value
                cpu.p = (cpu.p & ~0x82) | (0x02 if value == 0 else 0) | (value & 0x80)
                cpu.pc = (cpu.stPopWord() + 1) & 0xFFFF
                continue
            self.assertNotEqual(memory[cpu.pc], 0,
                                f'Unexpected BRK in bank{memory[0]:02X} at{cpu.pc:04X}')
            cpu.step()
        else:
            self.fail(f'Keyboard poll did not return: bank{memory[0]:02X}, PC{cpu.pc:04X}')
        self.assertEqual((cpu.sp, memory[0], cpu.p & 4), (255, 7, 4 if disabled else 0))
        self.assertEqual(word(memory, self.labels['sp']), full.STACK)
        self.assertEqual(word(memory, self.labels['_pictureIrqDepth']), 0)
        self.assertEqual(len(reads), 1, 'A logic cycle must consume at most one queued event')
        return memory[self.variables + 19], reads[0]

    def input_text(self, memory):
        start = self.labels['_b7CurrentInputStr'] - 0xA000
        data = bytes(memory.bank(7)[start:start + 41])
        return data.split(b'\0', 1)[0]

    def controller_bits(self, memory):
        start = self.labels['_b1ControllerBits'] - 0xA000
        return bytes(memory.bank(1)[start:start + 32])

    def associate_controller(self, memory, ascii_code, scan_code, controller):
        self.engine.run_code(memory, 'pusha', bank=1, a=ascii_code)
        self.engine.run_code(memory, 'pusha', bank=1, a=scan_code)
        self.engine.run_code(memory, '_b1AssociateController', bank=1, a=controller)
        self.assertEqual(word(memory, self.labels['sp']), full.STACK)

    def test_queued_christmas_reaches_nine_successive_logic_cycles(self):
        for disabled in (False, True):
            with self.subTest(caller_irq_disabled=disabled):
                memory, queue = self.scene(b'CHRISTMAS')
                delivered = []
                for index, raw in enumerate(b'CHRISTMAS'):
                    character, consumed = self.poll(memory, queue, disabled=disabled)
                    delivered.append(character)
                    self.assertEqual(consumed, raw)
                    self.assertEqual(list(queue), list(b'CHRISTMAS'[index + 1:]))
                    self.assertEqual(len(queue), 8 - index)
                    self.assertEqual(word(memory, self.labels['_lastKey']), raw)
                    # LOGIC13 consumes and clears variable19 between polls.
                    memory[self.variables + 19] = 0
                self.assertEqual(bytes(delivered), b'christmas')
                self.assertEqual(self.input_text(memory), b'')

    def test_idle_poll_resets_per_cycle_input_and_controller_state(self):
        memory, queue = self.scene([0xC3])
        self.associate_controller(memory, ord('C'), 0, 11)
        self.assertEqual(self.poll(memory, queue), (ord('C'), 0xC3))
        self.assertNotEqual(self.controller_bits(memory), bytes(32))
        memory[self.flags + 2] = memory[self.flags + 4] = 1
        memory[self.variables + 9] = 87
        self.assertEqual(self.poll(memory, queue), (0, 0))
        self.assertEqual(memory[self.flags + 2], 0)
        self.assertEqual(memory[self.flags + 4], 0)
        self.assertEqual(memory[self.variables + 9], 0)
        self.assertEqual(self.controller_bits(memory), bytes(32))
        self.assertEqual(queue, deque())

    def test_ordinary_input_accumulates_and_backspace_keeps_its_raw_behavior(self):
        memory, queue = self.scene(b'CHRISTMAS', input_line=True)
        for length in range(1, 10):
            character, raw = self.poll(memory, queue)
            self.assertEqual(character, raw + 0x20)
            self.assertEqual(self.input_text(memory), b'christmas'[:length])
        self.assertEqual(self.poll(memory, queue), (0, 0))
        self.assertEqual(self.input_text(memory), b'christmas')

        # PETSCII delete is ASCII backspace for scripts, but remains the raw
        # KEY_BACKSPACE event for the existing command-line edit switch.
        queue.extend([0x14, 0xD3])
        self.assertEqual(self.poll(memory, queue), (8, 0x14))
        self.assertEqual(self.input_text(memory), b'christma')
        self.assertEqual(list(queue), [0xD3])
        self.assertEqual(self.poll(memory, queue), (ord('S'), 0xD3))
        self.assertEqual(self.input_text(memory), b'christmas')
        self.assertEqual(word(memory, self.labels['_lastKey']), 0xD3)

    def test_every_letter_case_maps_to_agi_ascii(self):
        for raw_start, ascii_start in ((0x41, ord('a')), (0xC1, ord('A'))):
            with self.subTest(petscii_start=raw_start):
                memory, queue = self.scene(range(raw_start, raw_start + 26))
                for index in range(26):
                    self.assertEqual(self.poll(memory, queue),
                                     (ascii_start + index, raw_start + index))
                    self.assertEqual(word(memory, self.labels['_lastKey']), raw_start + index)
                    self.assertEqual(len(queue), 25 - index)
                self.assertEqual(self.input_text(memory), b'')

    def test_shifted_c_dispatches_its_raw_controller_without_inserting_text(self):
        memory, queue = self.scene([0xC3, 0x43], input_line=True)
        self.associate_controller(memory, ord('C'), 0, 11)
        expected = bytearray(32)
        expected[1] = 1 << 3
        self.assertEqual(self.poll(memory, queue), (ord('C'), 0xC3))
        self.assertEqual(self.controller_bits(memory), expected)
        self.assertEqual(word(memory, self.labels['_lastKey']), 0xC3)
        self.assertEqual(self.input_text(memory), b'')
        self.assertEqual(list(queue), [0x43])

        # The unshifted PETSCII byte has a different controller association.
        # It must remain available for ordinary text on the following cycle.
        self.assertEqual(self.poll(memory, queue), (ord('c'), 0x43))
        self.assertEqual(self.controller_bits(memory), bytes(32))
        self.assertEqual(self.input_text(memory), b'c')

    def test_direction_keys_keep_player_control_and_toggle_behavior(self):
        memory, queue = self.scene([0x91, 0x91, 0x1D], player_control=True)
        memory[0] = 9
        tab = self.labels['_viewtab']
        self.engine.field(memory, tab, '_offsetOfFlags', 0x80, 2)  # MOTION
        direction = tab - 0xA000 + memory[self.labels['_offsetOfDirection']]
        for remaining, expected in ((2, 1), (1, 0), (0, 3)):
            self.poll(memory, queue)
            self.assertEqual(len(queue), remaining)
            self.assertEqual(memory[self.variables + 6], expected)
            self.assertEqual(word(memory, self.labels['_dirnOfEgo']), expected)
            self.assertEqual(memory.bank(9)[direction], expected)
        self.assertEqual(self.input_text(memory), b'')

        # Program control keeps the same raw key available to controllers
        # and leaves the actor's direction alone.
        word(memory, self.labels['_controlMode'], 1)
        self.associate_controller(memory, 0, 72, 12)  # AGI up-arrow scan code.
        queue.extend([0x91])
        self.poll(memory, queue)
        self.assertEqual(memory[self.variables + 6], 3)
        self.assertEqual(memory.bank(9)[direction], 3)
        self.assertEqual(self.controller_bits(memory)[1], 1 << 4)


if __name__ == '__main__':
    unittest.main()

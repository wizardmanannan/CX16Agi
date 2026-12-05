"""Exercise sprite image reuse through the fully linked production renderer.

This composes the full IRQ fixture without inheriting or rediscovering its
tests. Sprite conversion, allocation, cache helpers and guarded IRQs are real
engine code. The small synthetic view is split into two pieces and includes
transparent pixels, black pixels, occluders and control-line priorities.
"""

import unittest

import test_full_sprite_irq as full
from test_picture_irq import word


class SpriteImageCacheTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        full.FullSpriteIrqTests.setUpClass()
        cls.renderer = full.FullSpriteIrqTests()
        cls.labels = cls.renderer.labels

    @classmethod
    def tearDownClass(cls):
        full.FullSpriteIrqTests.tearDownClass()

    def scene(self, *, flipped=False, occupied=4, existing_back=True, fresh=True,
              stale=0, priority=5):
        r = self.renderer
        memory = r.load()
        allocated = r.allocate(memory, occupied)
        pixels = [[1 if y < 2 or y >= 36 or x == 0 else
                   0 if y == 18 else 2 if 5 <= x < 29 and 8 <= y < 30 else 6
                   for x in range(34)] for y in range(38)]
        r.setup(memory, pixels, flipped, allocated, fresh, existing_back)
        priorities = r.priority(memory)
        self.tab = self.labels["_viewtab"] + full.ENTRY * memory[self.labels["_sizeOfViewTab"]]
        self.metadata = self.labels["_viewTableMetadata"] + full.ENTRY * 10
        # staleCounter immediately follows the one-byte repositioned field.
        self.stale_offset = memory[self.labels["_offsetOfRepositioned"]] + 1
        self.pixels, self.priorities, self.flipped = pixels, priorities, flipped
        self.set_tab(memory, "_offsetOfFlags", 0x2C1, 2)  # DRAWN, ANIMATED; UPDATE/CYCLING off.
        self.set_tab(memory, "_offsetOfDirection", 0)
        self.set_tab(memory, "_offsetOfPriority", priority)
        memory.bank(9)[self.tab - 0xA000 + self.stale_offset] = stale

        # Add a second valid loop with a separate address array. It shares the
        # decoded cel data, but the real cache must still distinguish the loop.
        loop_size = memory[self.labels["_sizeOfLoop"]]
        memory.bank(0x31)[:loop_size] = memory.bank(0x31)[loop_size:loop_size * 2]
        memory.bank(0x30)[:2] = (0xA200).to_bytes(2, "little")
        return memory

    def set_tab(self, memory, offset, value, size=1):
        previous = memory[0]
        memory[0] = 9
        self.renderer.field(memory, self.tab, offset, value, size)
        memory[0] = previous

    def get_tab(self, memory, offset, size=1):
        start = self.tab - 0xA000 + memory[self.labels[offset]]
        return int.from_bytes(memory.bank(9)[start:start + size], "little")

    def stale(self, memory, value=None):
        index = self.tab - 0xA000 + self.stale_offset
        if value is not None:
            memory.bank(9)[index] = value
        return memory.bank(9)[index]

    def state(self, memory, entry=full.ENTRY):
        start = self.labels["_bESpriteRenderedStates"] - 0xA000 + entry * 9
        return bytes(memory.bank(14)[start:start + 9])

    def expected_state(self, memory):
        return (self.get_tab(memory, "_offsetOfXPos", 2).to_bytes(2, "little") +
                self.get_tab(memory, "_offsetOfYPos", 2).to_bytes(2, "little") +
                bytes([self.get_tab(memory, name) for name in (
                    "_offsetOfCurrentView", "_offsetOfCurrentLoop", "_offsetOfCurrentCel",
                    "_offsetOfPriority")]) + b"\x01")

    def on_back(self, memory):
        return memory.bank(14)[self.metadata - 0xA000 + memory[self.labels["_offsetOfIsOnBackBuffer"]]]

    def blit(self, memory, *, disabled=False, success=True):
        r = self.renderer
        memory[0] = 14
        start = self.labels["_bESpritesUpdatedBuffer"]
        word(memory, self.labels["_bESpritesUpdatedBufferPointer"], start)
        before_vram = bytes(memory.vram)
        r.run_code(memory, "pusha", bank=9, a=full.ENTRY)
        cpu, counts = r.run_code(memory, "_agiBlit", bank=9, a=1,
                                 p=0x24 if disabled else 0x20, interrupted=True)
        self.last_blit_cycles = cpu.processorCycles
        self.assertEqual((cpu.a, cpu.p & 4, cpu.sp, memory[0]),
                         (int(success), 4 if disabled else 0, 255, 9))
        self.assertEqual(word(memory, self.labels["sp"]), full.STACK)
        self.assertEqual(word(memory, self.labels["_pictureIrqDepth"]), 0)
        if disabled:
            self.assertEqual(counts["interrupts"], 0)
        elif counts["conversions"]:
            self.assertGreater(counts["rendering"], 0)
        memory[0] = 14
        end = word(memory, self.labels["_bESpritesUpdatedBufferPointer"])
        self.assertEqual(end - start, 14 if success else 0)
        records = [bytes(memory[a + i] for i in range(7)) for a in range(start, end, 7)]
        queued = [int.from_bytes(record[:2], "little") << 5 for record in records]
        expected_vram = bytearray(before_vram)
        if success:
            left = self.get_tab(memory, "_offsetOfXPos", 2)
            top = self.get_tab(memory, "_offsetOfYPos", 2) - 37
            priority = self.get_tab(memory, "_offsetOfPriority")
            for address, expected in zip(queued, r.expected_pieces(
                    self.pixels, self.priorities, self.flipped,
                    left=left, top=top, object_priority=priority)):
                self.assertEqual(memory.vram[address:address + 2048], expected)
                expected_vram[address:address + 2048] = expected
            self.assertEqual(self.state(memory), self.expected_state(memory))
        r.assert_vram_equal(memory.vram, expected_vram)
        return counts["conversions"], records, queued

    def settle_front(self, memory):
        if self.on_back(memory):
            self.assertEqual(self.blit(memory)[0], 2)
            self.assertFalse(self.on_back(memory))
        self.assertEqual(self.blit(memory)[0], 0)

    def test_stopped_rooftop_stale_count_drains_then_retains_front(self):
        memory = self.scene(stale=9, priority=12)
        redraw_cycles = []
        for remaining in range(8, -1, -1):
            self.assertEqual(self.blit(memory)[0], 2)
            redraw_cycles.append(self.last_blit_cycles)
            self.assertEqual(self.stale(memory), remaining)
        self.assertFalse(self.on_back(memory))
        before_free = word(memory, self.labels["_spriteFreeBlocks"])
        previous = None
        for _ in range(3):
            converted, records, queued = self.blit(memory)
            self.assertEqual(converted, 0)
            self.assertLess(self.last_blit_cycles, min(redraw_cycles))
            self.assertEqual(self.stale(memory), 0)
            self.assertFalse(self.on_back(memory))
            if previous is not None:
                self.assertEqual((records, queued), previous)
            previous = records, queued
        self.assertEqual(word(memory, self.labels["_spriteFreeBlocks"]), before_free)

    def test_stopped_object_position_and_priority_changes_redraw_mask(self):
        for flipped in (False, True):
            with self.subTest(mirrored=flipped):
                memory = self.scene(flipped=flipped)
                self.assertEqual(self.blit(memory)[0], 2)
                self.settle_front(memory)
                for field, value, size in (("_offsetOfXPos", 21, 2),
                                           ("_offsetOfYPos", 86, 2),
                                           ("_offsetOfPriority", 10, 1),
                                           ("_offsetOfPriority", 15, 1),
                                           ("_offsetOfPriority", 5, 1)):
                    self.set_tab(memory, field, value, size)
                    self.assertEqual(self.get_tab(memory, "_offsetOfFlags", 2) & 0x30, 0)
                    self.assertEqual(self.get_tab(memory, "_offsetOfDirection"), 0)
                    self.assertEqual(self.blit(memory)[0], 2)
                    self.assertTrue(self.on_back(memory))
                    self.settle_front(memory)

    def test_explicit_cel_and_loop_changes_redraw_with_updates_disabled(self):
        memory = self.scene(flipped=True)
        self.assertEqual(self.blit(memory)[0], 2)
        self.settle_front(memory)
        for field, value in (("_offsetOfCurrentCel", 2),
                             ("_offsetOfCurrentCel", 3),
                             ("_offsetOfCurrentLoop", 0),
                             ("_offsetOfCurrentLoop", 1)):
            self.set_tab(memory, field, value)
            self.assertEqual(self.get_tab(memory, "_offsetOfFlags", 2) & 0x30, 0)
            self.assertEqual(self.blit(memory)[0], 2)
            self.settle_front(memory)

    def test_stationary_cycling_only_redraws_when_cel_changes(self):
        memory = self.scene(existing_back=False)
        self.set_tab(memory, "_offsetOfFlags", 0x2F1, 2)
        self.assertEqual(self.blit(memory)[0], 2)
        self.assertTrue(all(self.renderer.read_group(memory, 0xA180)))
        self.assertEqual(self.blit(memory)[0], 0)
        self.set_tab(memory, "_offsetOfCurrentCel", 2)
        self.assertEqual(self.blit(memory)[0], 2)
        self.assertEqual(self.blit(memory)[0], 0)
        # Cel 3 is already allocated. Its mask must be refreshed rather than
        # accepted just because it is a cache hit and the actor did not move.
        self.set_tab(memory, "_offsetOfCurrentCel", 3)
        self.assertEqual(self.blit(memory)[0], 2)
        self.assertTrue(self.on_back(memory))
        self.settle_front(memory)

    def test_fresh_static_front_defers_back_until_manual_movement(self):
        for constrained in (False, True):
            with self.subTest(constrained_memory=constrained):
                memory = self.scene(flipped=True, occupied=30 if constrained else 4,
                                    existing_back=False)
                before_free = word(memory, self.labels["_spriteFreeBlocks"])
                converted, _, front = self.blit(memory)
                self.assertEqual(converted, 2)
                self.assertEqual(self.renderer.read_group(memory, 0xA180), [0, 0])
                self.assertEqual(word(memory, self.labels["_spriteFreeBlocks"]), before_free - 128)
                self.assertFalse(self.on_back(memory))
                fresh_cycles = self.last_blit_cycles
                old_state = self.state(memory)
                converted, _, repeated = self.blit(memory)
                self.assertEqual((converted, repeated), (0, front))
                self.assertLess(self.last_blit_cycles, fresh_cycles)
                self.assertEqual(self.renderer.read_group(memory, 0xA180), [0, 0])
                self.assertEqual(word(memory, self.labels["_spriteFreeBlocks"]), before_free - 128)

                # Explicit movement still invalidates the mask when UPDATE,
                # CYCLING and direction are all inactive.
                self.set_tab(memory, "_offsetOfXPos", 21, 2)
                if constrained:
                    self.assertEqual(self.blit(memory, success=False)[0], 0)
                    self.assertEqual(self.state(memory), old_state)
                    self.assertEqual(self.stale(memory), 0)
                    self.assertFalse(self.on_back(memory))
                    self.assertEqual(self.renderer.read_group(memory, 0xA180), [0, 0])
                    self.assertEqual(word(memory, self.labels["_spriteFreeBlocks"]), before_free - 128)
                else:
                    converted, _, queued = self.blit(memory)
                    back = self.renderer.read_group(memory, 0xA180)
                    self.assertEqual(converted, 2)
                    self.assertTrue(all(back))
                    self.assertEqual(queued, back)
                    self.assertFalse(set(front).intersection(back))
                    self.assertTrue(self.on_back(memory))
                    self.assertEqual(word(memory, self.labels["_spriteFreeBlocks"]), before_free - 256)
                    self.settle_front(memory)

    def test_per_entry_and_all_invalidation_preserve_other_signature_fields(self):
        memory = self.scene()
        self.assertEqual(self.blit(memory)[0], 2)
        base = self.labels["_bESpriteRenderedStates"] - 0xA000
        for entry in range(20):
            if entry != full.ENTRY:
                memory.bank(14)[base + entry * 9:base + (entry + 1) * 9] = \
                    bytes([entry + 1] * 8 + [1])
        before = bytes(memory.bank(14)[base:base + 180])
        self.renderer.run_code(memory, "_bEInvalidateSpriteImage", bank=14, a=full.ENTRY, p=0x20)
        expected = bytearray(before)
        expected[full.ENTRY * 9 + 8] = 0
        self.assertEqual(memory.bank(14)[base:base + 180], expected)
        self.assertEqual(self.blit(memory)[0], 2)
        self.settle_front(memory)
        before = bytes(memory.bank(14)[base:base + 180])
        self.renderer.run_code(memory, "_bEInvalidateSpriteImages", bank=14, p=0x20)
        expected = bytearray(before)
        for entry in range(20):
            expected[entry * 9 + 8] = 0
        self.assertEqual(memory.bank(14)[base:base + 180], expected)
        self.assertEqual(self.blit(memory)[0], 2)
        self.settle_front(memory)

    def test_back_allocation_failure_retains_signature_and_stale_count(self):
        memory = self.scene(occupied=30, existing_back=False)
        # There is room for a complete fresh front, but not a complete back.
        self.assertEqual(self.blit(memory)[0], 2)
        self.assertEqual(self.renderer.read_group(memory, 0xA180), [0, 0])
        old_state = self.state(memory)
        old_free = word(memory, self.labels["_spriteFreeBlocks"])
        self.set_tab(memory, "_offsetOfXPos", 21, 2)
        self.stale(memory, 9)
        self.assertEqual(self.blit(memory, success=False)[0], 0)
        self.assertEqual(self.state(memory), old_state)
        self.assertEqual(self.stale(memory), 9)
        self.assertEqual(word(memory, self.labels["_spriteFreeBlocks"]), old_free)

    def test_front_allocation_failure_retains_signature_and_stale_count(self):
        memory = self.scene(occupied=30, existing_back=False)
        _, _, front = self.blit(memory)
        # Protect the complete last displayed front against same-object reuse.
        for piece, address in enumerate(front):
            attr = 0x1FC00 + piece * 8
            memory.vram[attr:attr + 2] = (address >> 5).to_bytes(2, "little")
            memory.vram[attr + 6] = 4
        self.renderer.allocate(memory, 1)
        old_state = self.state(memory)
        old_free = word(memory, self.labels["_spriteFreeBlocks"])
        self.set_tab(memory, "_offsetOfCurrentCel", 2)
        self.stale(memory, 9)
        self.assertEqual(self.blit(memory, disabled=True, success=False)[0], 0)
        self.assertEqual(self.state(memory), old_state)
        self.assertEqual(self.stale(memory), 9)
        self.assertEqual(word(memory, self.labels["_spriteFreeBlocks"]), old_free)


if __name__ == "__main__":
    unittest.main()

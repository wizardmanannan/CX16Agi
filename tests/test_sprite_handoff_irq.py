"""A slow guarded sprite batch must be displayed before the next is produced.

Compile the publication/wait block directly from meka.c and use the production
batch, terminator, IRQ, sound and timer fixture. Eight synthetic objects make
58-byte batches: without the ordinary-IRQ handoff, the fifth batch overwrites
the 256-byte queue's own pointer, as in the native slow-render crash.
"""

from pathlib import Path
import tempfile
import unittest

from py65.devices.mpu65c02 import MPU
from test_sprite_batch_irq import build_batch
from test_picture_irq import SRC, interrupt, load, setup_sound, word


def build_handoff(directory):
    main = (SRC / "meka.c").read_text()
    start = main.index("            b6Interpret();", main.index("void main()"))
    stop = main.index("\n        }\n", start)
    cycle = directory / "cycle.c"
    cycle.write_text(
        '#include "irq.h"\n'
        'extern byte mainLoopCounter;\n'
        'extern void b6Interpret(void);\n'
        'void fixtureCycle(void) {\n' + main[start:stop] + '\n}\n'
    )
    assembly = r'''
.segment "CODE"
fixtureInterpretStarts: .byte 0
fixturePrematureStarts: .byte 0

; Run the production guarded batch as this synthetic interpreter cycle.
_b6Interpret:
    lda RAM_BANK
    pha
    lda #SPRITE_UPDATES_BANK
    sta RAM_BANK
    lda _bESpritesUpdatedBufferPointer
    cmp #<_bESpritesUpdatedBuffer
    bne @premature
    lda _bESpritesUpdatedBufferPointer + 1
    cmp #>_bESpritesUpdatedBuffer
    beq @start
@premature:
    inc fixturePrematureStarts
@start:
    inc fixtureInterpretStarts
    lda #VIEW_TAB_BANK
    sta RAM_BANK
    jsr b9UpdateObjects
    pla
    sta RAM_BANK
fixtureInterpretReturned:
    rts
'''
    return build_batch(directory, extra_asm=assembly, c_sources=(cycle,),
                       extra_exports=("_b6Interpret", "fixtureInterpretStarts",
                                      "fixturePrematureStarts", "fixtureInterpretReturned"))


class SpriteHandoffIrqTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.temp = tempfile.TemporaryDirectory()
        cls.directory = Path(cls.temp.name)
        cls.labels = build_handoff(cls.directory)

    @classmethod
    def tearDownClass(cls):
        cls.temp.cleanup()

    def check_cycles(self, initial_counter, cycles):
        labels = self.labels
        memory = load(self.directory, labels)
        setup_sound(memory, labels)
        for offset in (0, 0x10):
            memory.bank(0x40)[offset:offset + 2] = (60000).to_bytes(2, "little")
        word(memory, labels["c_sp"], 0x9800)
        memory[labels["_mainLoopCounter"]] = initial_counter
        memory[labels["_lastMainLoopCounter"]] = initial_counter
        self.assertEqual(labels["_lastMainLoopCounter"], labels["lastMainLoopCounter"])
        for index in range(8):
            address = labels["_viewtab"] + index * 8
            memory.ram[address:address + 8] = bytes([1, 10, 40 + index * 8, 84, 0, 0, 0, index])
        memory[0], memory[1] = 6, 5
        queue, pointer = labels["_bESpritesUpdatedBuffer"], labels["_bESpritesUpdatedBufferPointer"]
        total_irqs = 0

        def queue_pointer():
            offset = pointer - 0xA000
            return int.from_bytes(memory.bank(14)[offset:offset + 2], "little")

        for cycle in range(cycles):
            previous = (initial_counter + cycle) & 255
            published = (previous + 1) & 255
            cpu = MPU(memory=memory, pc=labels["_fixtureCycle"])
            cpu.p, cpu.sp = 0x20, 0xD7
            cpu.stPushWord(0x1FFE)
            far_return = None
            partial_points = guarded_ticks = 0
            prepublication_irq = False

            for _ in range(100000):
                if far_return is not None and cpu.pc == far_return:
                    memory[0] = 9
                    far_return = None
                self.assertNotEqual(cpu.pc, 0x1FFF, "Cycle returned without display acknowledgment")
                if memory[labels["_mainLoopCounter"]] == published:
                    break
                if cpu.pc == 0xFF6E:
                    operands = cpu.stPopWord() + 1
                    target, bank = word(memory, operands), memory[operands + 2]
                    self.assertEqual((target, bank), (labels["_bETerminateSpriteBuffer"], 14))
                    far_return = operands + 3
                    cpu.stPushWord(far_return - 1)
                    memory[0], cpu.pc = bank, target
                    inject = True
                else:
                    inject = cpu.pc == labels["fixturePartialQueue"]
                if inject:
                    partial_points += 1
                    self.assertEqual(word(memory, labels["_pictureIrqDepth"]), 1)
                    before_pointer = queue_pointer()
                    self.assertGreater(interrupt(cpu, memory), 0)
                    guarded_ticks += 1
                    total_irqs += 1
                    self.assertEqual(queue_pointer(), before_pointer)
                    self.assertEqual(memory[labels["_lastMainLoopCounter"]], previous)
                    self.assertEqual(memory[labels["fixtureKernelCalls"]], cycle * 2)
                if cpu.pc == labels["fixtureInterpretReturned"]:
                    # An ordinary IRQ before main publishes the new counter
                    # must not count as acknowledgment of this pending batch.
                    self.assertEqual(queue_pointer(), queue + 58)
                    self.assertEqual(word(memory, labels["_pictureIrqDepth"]), 0)
                    self.assertGreater(interrupt(cpu, memory), 0)
                    total_irqs += 1
                    self.assertEqual(queue_pointer(), queue + 58)
                    self.assertEqual(memory[labels["_lastMainLoopCounter"]], previous)
                    prepublication_irq = True
                cpu.step()
            else:
                self.fail("Cycle never published its completed sprite batch")

            self.assertEqual((partial_points, guarded_ticks), (9, 9))
            self.assertTrue(prepublication_irq)
            self.assertEqual(queue_pointer(), queue + 58)
            self.assertEqual(word(memory, labels["_pictureIrqDepth"]), 0)
            self.assertEqual(memory[labels["_lastMainLoopCounter"]], previous)
            # Let the actual volatile C polling loop execute without a VSYNC.
            # It must stay IRQ-enabled and must not return to produce another
            # batch merely because nine sound-only ticks already elapsed.
            for _ in range(1000):
                self.assertNotEqual(cpu.pc, 0x1FFF)
                self.assertEqual(cpu.p & 4, 0)
                cpu.step()
            self.assertEqual(memory[labels["fixtureInterpretStarts"]], cycle + 1)
            self.assertEqual(memory[labels["fixturePrematureStarts"]], 0)
            self.assertEqual(queue_pointer(), queue + 58)

            # The next ordinary IRQ consumes the complete records, resets the
            # queue, and acknowledges precisely this published counter.
            self.assertGreater(interrupt(cpu, memory), 0)
            total_irqs += 1
            self.assertEqual(memory[labels["_lastMainLoopCounter"]], published)
            self.assertEqual(queue_pointer(), queue)
            for _ in range(10000):
                if cpu.pc == 0x1FFF:
                    break
                cpu.step()
            else:
                self.fail("Acknowledged cycle did not leave the polling loop")
            self.assertEqual((cpu.sp, cpu.p & 4), (0xD7, 0))
            self.assertEqual(word(memory, labels["c_sp"]), 0x9800)
            self.assertEqual((memory[0], memory[1]), (6, 5))
            self.assertEqual(memory[labels["fixtureKernelCalls"]], (cycle + 1) * 2)
            for index in range(8):
                start = 0x1FC08 + index * 8
                expected_x = 40 if index == 0 else 80
                self.assertEqual(memory.vram[start:start + 8],
                                 bytes([0x50 + index * 16, 7, expected_x, 0, 84, 0, 8, 0xF0]))

        self.assertEqual(memory[labels["fixturePrematureStarts"]], 0)
        self.assertEqual(word(memory, labels["_vSyncCounter"]), total_irqs)
        for channel in (2, 3):
            offset = labels["_bBCh1Ticks"] - 0xA000 + channel * 2
            ticks = int.from_bytes(memory.bank(11)[offset:offset + 2], "little")
            self.assertEqual(ticks, 60000 - total_irqs + 1)

    def test_successive_slow_batches_wait_for_consumption_without_overflow(self):
        self.check_cycles(7, 7)

    def test_publication_and_acknowledgment_work_across_255_to_zero(self):
        self.check_cycles(254, 3)


if __name__ == "__main__":
    unittest.main()

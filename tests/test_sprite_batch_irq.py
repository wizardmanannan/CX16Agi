"""Keep graphics IRQ work deferred until a complete sprite batch is queued.

The list builder, sort, blit loop and guard are production viewAsm.s code;
the queue terminator is compiled from view.c. A small blit stand-in exposes
an interrupt point halfway through each queue record. Sprite rendering is
covered separately by test_full_sprite_irq.py. The ROM far-call boundary
is modelled without changing the production JSRFAR instruction sequence.
"""
from pathlib import Path
import tempfile
import unittest

from py65.devices.mpu65c02 import MPU

from test_picture_irq import SRC, build, call, interrupt, load, setup_sound, word


def build_batch(directory, extra_asm="", c_sources=(), extra_exports=()):
    view = (SRC / "viewAsm.s").read_text()
    registers = view[view.index('.segment "ZEROPAGE"'):view.index('.segment "CODE"\n.ifdef SPRITE_DEBUG')]
    batch = view[view.index("b9ObjectList: .res"):view.index("; _b9AnimateObjects")]
    iterator = view[view.index("b9LoopThroughAnimatedObjects:"):view.index("_b9UpdateObjectDirections:")]
    source = r'''
.import pusha, popa
.import _bETerminateSpriteBuffer
.macro SPRITE_DEBUG_NEXT_RUN
.endmacro
'''
    source += registers + '\n.segment "BANKRAM09"\n' + batch + iterator
    source += r'''
b9UpdateLoopAndCelAsm:
    rts ; The production iterator patches this call before using it.

.segment "CODE"
; Compact fixture object layout; production code reads these offset constants.
_offsetOfFlags: .byte 0
_offsetOfPriority: .byte 1
_offsetOfXPos: .byte 2
_offsetOfYPos: .byte 3
_offsetOfPrevX: .byte 4
_offsetOfPrevY: .byte 5
_offsetOfStopped: .byte 6
_offsetOfEntryNum: .byte 7
_sizeOfViewTab: .byte 8
_viewtab: .res VIEW_TABLE_SIZE * 8
_b9PreComputedPriority: .res 256
fixtureBlitCalls: .byte 0
fixtureUnexpectedGuardArgument: .byte 0
fixtureObjectIndex: .byte 0

; Consume the ordinary cc65 (entryNum, disableInterrupts=0) arguments and
; leave a seven-byte production-format sprite update. The caller owns the
; guard, so this deliberately does not enter a second guard.
_agiBlit:
    ora fixtureUnexpectedGuardArgument
    sta fixtureUnexpectedGuardArgument
    jsr popa
    sta fixtureObjectIndex
    inc fixtureBlitCalls
    lda RAM_BANK
    pha
    lda #SPRITE_UPDATES_BANK
    sta RAM_BANK
    lda _bESpritesUpdatedBufferPointer
    sta sreg
    lda _bESpritesUpdatedBufferPointer + 1
    sta sreg + 1
    ldy #0
    lda fixtureObjectIndex
    asl
    asl
    asl
    asl
    clc
    adc #$50
    sta (sreg),y
    iny
    lda #7
    sta (sreg),y
fixturePartialQueue:
    iny
    lda fixtureObjectIndex
    beq @firstX
    lda #80
    bra @writeX
@firstX:
    lda #40
@writeX:
    sta (sreg),y
    iny
    lda #0
    sta (sreg),y
    iny
    lda #84
    sta (sreg),y
    iny
    lda #8
    sta (sreg),y
    iny
    lda #$F0
    sta (sreg),y
    clc
    lda _bESpritesUpdatedBufferPointer
    adc #7
    sta _bESpritesUpdatedBufferPointer
    bcc @restoreBank
    inc _bESpritesUpdatedBufferPointer + 1
@restoreBank:
    pla
    sta RAM_BANK
    lda #1
    rts
.export b9UpdateObjects, fixturePartialQueue, fixtureBlitCalls
.export fixtureUnexpectedGuardArgument, _viewtab
'''
    text = (SRC / "view.c").read_text()
    start = text.index("void bETerminateSpriteBuffer()")
    stop = text.index("\n}", start) + 2
    terminator = directory / "terminator.c"
    terminator.write_text(
        '#pragma code-name ("BANKRAM0E")\n'
        'extern unsigned char* bESpritesUpdatedBufferPointer;\n' + text[start:stop] + "\n"
    )
    return build(directory, extra_asm=source + extra_asm,
                 c_sources=(terminator, *c_sources), extra_exports=extra_exports)


class SpriteBatchIrqTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.temp = tempfile.TemporaryDirectory()
        cls.directory = Path(cls.temp.name)
        cls.labels = build_batch(cls.directory)

    @classmethod
    def tearDownClass(cls):
        cls.temp.cleanup()

    def run_batch(self, objects, disabled=False, nested=False):
        labels = self.labels
        memory = load(self.directory, labels)
        setup_sound(memory, labels)
        memory.bank(0x40)[0:2] = bytes([30, 0])
        memory.bank(0x40)[0x10:0x12] = bytes([30, 0])
        memory[0] = 6
        memory[labels["b6Hund"]] = 59
        memory[0x400 + 11] = 3
        memory[0], memory[1] = 9, 5
        word(memory, labels["c_sp"], 0x9800)
        memory[labels["_mainLoopCounter"]] = 7
        memory[labels["sendIrqCommand"]] = 1
        for index in range(objects):
            # DRAWN=1, priority10; equal Y keeps the original object order.
            fields = [1, 10, 40 + 40 * index, 84, 0, 0, 0, index]
            address = labels["_viewtab"] + index * 8
            memory.ram[address:address + 8] = bytes(fields)
        if nested:
            call(memory, labels, "_beginPictureUpdate")
        expected_depth = 2 if nested else 1
        cpu = MPU(memory=memory, pc=labels["b9UpdateObjects"])
        cpu.p, cpu.sp = 0x24 if disabled else 0x20, 0xD7
        cpu.stPushWord(0x1FFE)
        software_stack = word(memory, labels["c_sp"])
        points, accepted = 0, 0
        far_return = None
        visited_terminator = False

        for _ in range(100000):
            if far_return is not None and cpu.pc == far_return:
                memory[0] = 9
                far_return = None
            if cpu.pc == 0x1FFF:
                break
            if cpu.pc == 0xFF6E:
                # Model r49's RAM JSRFAR contract: its inline target/bank,
                # balanced return frame, caller bank and unchanged I flag.
                operands = cpu.stPopWord() + 1
                target, bank = word(memory, operands), memory[operands + 2]
                self.assertEqual((target, bank), (labels["_bETerminateSpriteBuffer"], 14))
                far_return = operands + 3
                cpu.stPushWord(far_return - 1)
                memory[0] = bank
                cpu.pc = target
                visited_terminator = True
                inject = True
            else:
                inject = cpu.pc == labels["fixturePartialQueue"]
            if inject:
                points += 1
                self.assertEqual(word(memory, labels["_pictureIrqDepth"]), expected_depth)
                self.assertEqual(cpu.p & 4, 4 if disabled else 0)
                saved = (cpu.a, cpu.x, cpu.y, cpu.sp, cpu.p & ~0x10,
                         memory[0], memory[1], bytes(memory.bank(14)),
                         bytes(memory.vram[0x1FC00:]))
                steps = interrupt(cpu, memory)
                accepted += bool(steps)
                self.assertEqual(bool(steps), not disabled)
                if accepted == 1:
                    self.assertEqual(memory.vram[0x1F9C8:0x1F9CA], bytes([0x34, 0x12]))
                    self.assertEqual(memory.vram[0x1F9CC:0x1F9CE], bytes([0x34, 0x12]))
                self.assertEqual((cpu.a, cpu.x, cpu.y, cpu.sp, cpu.p & ~0x10,
                                  memory[0], memory[1], bytes(memory.bank(14)),
                                  bytes(memory.vram[0x1FC00:])), saved)
                self.assertEqual(memory[labels["sendIrqCommand"]], 1)
                self.assertEqual(memory[labels["lastMainLoopCounter"]], 255)
                self.assertEqual(memory[labels["fixtureKernelCalls"]], 0)
            cpu.step()
        else:
            self.fail("Production sprite batch did not return")

        self.assertTrue(visited_terminator)
        self.assertEqual(points, objects + 1)
        self.assertEqual(accepted, 0 if disabled else points)
        self.assertEqual(cpu.sp, 0xD7)
        self.assertEqual(word(memory, labels["c_sp"]), software_stack)
        self.assertEqual(cpu.p & 4, 4 if disabled else 0)
        self.assertEqual((memory[0], memory[1]), (9, 5))
        self.assertEqual(word(memory, labels["_pictureIrqDepth"]), int(nested))
        self.assertEqual(memory[labels["fixtureBlitCalls"]], objects)
        self.assertEqual(memory[labels["fixtureUnexpectedGuardArgument"]], 0)
        self.assertEqual(word(memory, labels["_vSyncCounter"]), accepted)
        if accepted:
            self.assertEqual(memory[0x400 + 11], 4)
            for channel in (2, 3):
                tick_offset = labels["_bBCh1Ticks"] - 0xA000 + channel * 2
                ticks = int.from_bytes(memory.bank(11)[tick_offset:tick_offset + 2], "little")
                self.assertEqual(ticks, 30 - (accepted - 1))
        memory[0] = 14
        start = labels["_bESpritesUpdatedBuffer"]
        end = start + 7 * objects + 2
        self.assertEqual(word(memory, labels["_bESpritesUpdatedBufferPointer"]), end)
        self.assertEqual((memory[end - 2], memory[end - 1]), (0, 0))

        if nested:
            # Returning from the inner batch must not release its outer guard.
            interrupt(cpu, memory)
            self.assertEqual(word(memory, labels["_bESpritesUpdatedBufferPointer"]), end)
            call(memory, labels, "_endPictureUpdate", a=0)
        cpu.p &= ~4  # The disabled-entry caller explicitly resumes IRQs here.
        interrupt(cpu, memory)
        memory[0] = 14
        self.assertEqual(word(memory, labels["_bESpritesUpdatedBufferPointer"]), start)
        self.assertEqual(memory[labels["sendIrqCommand"]], 0)
        self.assertEqual(memory[labels["fixtureKernelCalls"]], 1)
        for index in range(objects):
            address = 0x1FC08 + index * 8
            self.assertEqual(memory.vram[address:address + 8],
                             bytes([0x50 + index * 16, 7, 40 + index * 40, 0, 84, 0, 8, 0xF0]))

    def test_partial_records_are_deferred_until_complete_batch(self):
        self.run_batch(2)

    def test_empty_batch_still_terminates_inside_guard(self):
        self.run_batch(0)

    def test_disabled_caller_retains_interrupt_state(self):
        self.run_batch(2, disabled=True)

    def test_outer_guard_remains_active_after_batch_returns(self):
        self.run_batch(2, nested=True)


if __name__ == "__main__":
    unittest.main()

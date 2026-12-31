"""Run the production IRQ, sound, timer and sprite-update handlers on a 65C02.

The model covers banked RAM and the VERA registers used by these routines.
Unrelated input/menu/status handlers are counted stubs. The IRQ dispatcher
models the r49 ROM's two return frames, including ROM-bank restoration.
"""
import os
from pathlib import Path
import re
import shutil
import subprocess
import tempfile
import unittest

from py65.devices.mpu65c02 import MPU
from test_sprite_reuse import Memory as BaseMemory

SRC = Path(__file__).resolve().parents[1] / "src"


def tool(name):
    return str(Path(os.environ["CC65_BIN"]) / name) if "CC65_BIN" in os.environ else shutil.which(name) or name


def without_dependencies(name):
    return re.sub(r"^\s*\.(?:include|import)\b[^\n]*", "", (SRC / name).read_text(), flags=re.M) + "\n"


def build(directory, extra_asm="", c_sources=(), extra_exports=(), extra_objects=()):
    source = '''.setcpu "W65C02"
.importzp sreg, sp, ptr4, tmp4
.import callptr4
.include "global.s"
.include "globalGraphics.s"
.include "globalViews.s"
.macro TRAMPOLINE bank, target
    ldy bank
    sty tmp4
    ldy #<target
    sty ptr4
    ldy #>target
    sty ptr4 + 1
    jsr _trampoline
.endmacro
'''
    source += without_dependencies("spriteIrqHandler.s")
    source += without_dependencies("irqAsm.s")
    source += without_dependencies("screenShake.s").split('.segment "BANKRAM04"')[0]
    source += without_dependencies("soundAsm.s")
    source += without_dependencies("timerAsm.s")
    source += '''
.segment "CODE"
_trampoline:
    sta savedA
    lda RAM_BANK
    pha
    lda tmp4
    sta RAM_BANK
    lda savedA
    jsr callptr4
    sta savedA
    pla
    sta RAM_BANK
    lda savedA
    rts
savedA: .byte 0

; Same stack layout as r49 kernal/drivers/x16/memory.s __irq/__irq_ret.
fixtureIrqDispatcher:
    pha
    lda $01
    pha
    stz $01
    lda #>fixtureRomReturn
    pha
    lda #<fixtureRomReturn
    pha
    php
    pha
    phx
    phy
    jmp custom_irq_handler
fixtureRomReturn:
    pla
    sta $01
    pla
    rti
fixtureDefaultIrq:
    inc fixtureKernelCalls
    ply
    plx
    pla
    rti

b7HandleInputLine:
    inc fixtureInputCalls
    rts
bADisplayMenu:
    inc fixtureMenuCalls
    rts
b10DisplayStatusBar:
    inc fixtureStatusCalls
    rts
_b6Clear:
_b6InitInput:
b11ShowObjIrqHandler:
b11ClearObjIrqHandler:
_b6SetBackgroundColor:
bDHighlightInventoryRow:
    inc fixtureCommandCalls
    rts

fixtureKernelCalls: .byte 0
fixtureInputCalls: .byte 0
fixtureMenuCalls: .byte 0
fixtureStatusCalls: .byte 0
fixtureCommandCalls: .byte 0
_mainLoopCounter: .byte 0
_menuDirty: .byte 0
_viewSeen: .byte 0
_sResetCounter: .byte 0
_bBLoadedSoundsPointer: .word 0
.export _trampoline
.export custom_irq_handler, fixtureIrqDispatcher, fixtureRomReturn, fixtureDefaultIrq
.export fixtureKernelCalls, fixtureInputCalls, fixtureMenuCalls, fixtureStatusCalls, fixtureCommandCalls
.export _mainLoopCounter, _menuDirty, default_irq_vector, sendIrqCommand, lastMainLoopCounter
.export _vSyncCounter, _bESpritesUpdatedBuffer, _bESpritesUpdatedBufferPointer
.export _b3InitLayer1Mapbase
.export _bBCh1Ticks, _bBIsPlaying, _bBChannelsPlaying, _bBEndSoundFlag, _bBSoundDataBank
.export _ZP_CURRENTLY_PLAYING_NOTE_1, _ZP_CURRENTLY_PLAYING_NOTE_2
.export _ZP_CURRENTLY_PLAYING_NOTE_3, _ZP_CURRENTLY_PLAYING_NOTE_NOISE
.export SOUND_SREG, IRQ_TMP_2, b6Hund
'''
    source += extra_asm
    if extra_exports:
        source += "\n.export " + ", ".join(extra_exports) + "\n"
    (directory / "fixture.s").write_text(source)
    banks = range(1, 19)
    config = '''MEMORY {
 ZP: start=$20, size=$80, type=rw;
 RAM: start=$2000, size=$7000, file=%O, fill=yes;
'''
    config += "".join(f' B{b:02X}: start=$A000, size=$2000, file="%O.{b:02x}", fill=yes;\n' for b in banks)
    config += '''}
SEGMENTS {
 ZEROPAGE: load=ZP, type=zp;
 CODE: load=RAM, type=rw;
 RODATA: load=RAM, type=ro, optional=yes;
 DATA: load=RAM, type=rw, optional=yes;
 BSS: load=RAM, type=bss, optional=yes;
'''
    config += "".join(f' BANKRAM{b:02X}: load=B{b:02X}, type=rw, optional=yes;\n' for b in banks) + "}\n"
    (directory / "fixture.cfg").write_text(config)
    objects = [directory / "fixture.o"]
    subprocess.run([tool("ca65"), str(directory / "fixture.s"), "-I", str(SRC), "-o", str(objects[0])], check=True)
    for i, path in enumerate(c_sources):
        assembly = directory / f"extra_{i}.s"
        obj = directory / f"extra_{i}.o"
        subprocess.run([tool("cc65"), "--cpu", "65c02", "-t", "cx16", "-O", "-I", str(SRC), str(path), "-o", str(assembly)], check=True)
        subprocess.run([tool("ca65"), str(assembly), "-o", str(obj)], check=True)
        objects.append(obj)
    compiler = Path(tool("cc65")).resolve()
    library = compiler.parent.parent / "lib/cx16.lib"
    subprocess.run([tool("ld65"), "-C", str(directory / "fixture.cfg"), "-o", str(directory / "fixture.bin"),
                    "-Ln", str(directory / "fixture.lbl"), *(str(p) for p in objects),
                    *(str(p) for p in extra_objects), str(library)], check=True)
    return {line.split()[2].lstrip("."): int(line.split()[1], 16)
            for line in (directory / "fixture.lbl").read_text().splitlines()}


class Memory(BaseMemory):
    def __init__(self):
        super().__init__()
        self.isr = 0
        self.composer = bytearray(256)
        self.cache = bytearray(4)
        self.cache_index = 0
        self.cache_nibble_index = 0
        self.mult_control = 0
        self.accumulator = 0
        self.data_accesses = []

    def __getitem__(self, address):
        if address == 0x9F27:
            return self.isr
        if 0x9F29 <= address <= 0x9F2C:
            dcsel = self.ctrl >> 1 & 63
            if dcsel == 2 and address == 0x9F29:
                return self.fx
            if dcsel == 6:
                if address == 0x9F29:
                    self.accumulator = 0
                elif address == 0x9F2A:
                    self.accumulator += int.from_bytes(self.cache[:2], "little", signed=True) * int.from_bytes(self.cache[2:], "little", signed=True)
                return 0  # These cache addresses are write-only on hardware.
            return self.composer[dcsel * 4 + address - 0x9F29]
        if address in (0x9F23, 0x9F24):
            port = address - 0x9F23
            self.data_accesses.append(("read", port, self.addr[port], self.fx))
        return super().__getitem__(address)

    def __setitem__(self, address, value):
        value &= 255
        if address == 0x9F27:
            self.isr &= ~value
            return
        if 0x9F29 <= address <= 0x9F2C:
            dcsel = self.ctrl >> 1 & 63
            if dcsel == 2 and address == 0x9F29:
                self.fx = value
            elif dcsel == 2 and address == 0x9F2C:
                self.mult_control = value
                self.cache_index = value >> 2 & 3
                self.cache_nibble_index = value >> 1 & 1
            elif dcsel == 6:
                self.cache[address - 0x9F29] = value
            else:
                self.composer[dcsel * 4 + address - 0x9F29] = value
            return
        if address in (0x9F23, 0x9F24):
            port = address - 0x9F23
            self.data_accesses.append(("write", port, self.addr[port], self.fx))
            if self.fx:
                raise AssertionError("IRQ PSG writes must disable FX")
        super().__setitem__(address, value)


def load(directory, labels, memory_class=Memory):
    memory = memory_class()
    data = (directory / "fixture.bin").read_bytes()
    memory.ram[0x2000:0x2000 + len(data)] = data
    for bank in range(1, 19):
        path = directory / f"fixture.bin.{bank:02x}"
        if path.exists():
            memory.bank(bank)[:] = path.read_bytes()
    word(memory, 0xFFFE, labels["fixtureIrqDispatcher"])
    word(memory, labels["default_irq_vector"], labels["fixtureDefaultIrq"])
    if "sp" in labels:
        word(memory, labels["sp"], 0x9800)
    return memory


def word(memory, address, value=None):
    if value is None:
        return memory[address] | memory[address + 1] << 8
    memory[address], memory[address + 1] = value & 255, value >> 8


def call(memory, labels, name, a=0, p=0x20):
    cpu = MPU(memory=memory, pc=labels[name])
    cpu.a, cpu.p = a, p
    cpu.stPushWord(0x1FFE)
    for _ in range(100000):
        if cpu.pc == 0x1FFF:
            return cpu
        cpu.step()
    raise AssertionError((name, cpu.pc))


def interrupt(cpu, memory, vsync=True):
    if vsync:
        memory.isr |= 1
    pc, stack = cpu.pc, cpu.sp
    cpu.irq()
    if cpu.pc == pc:
        return 0
    for steps in range(100000):
        cpu.step()
        if cpu.pc == pc and cpu.sp == stack:
            return steps + 1
    raise AssertionError(("IRQ did not return", cpu.pc, cpu.sp))


def setup_sound(memory, labels):
    memory[0] = 11
    memory[labels["_bBSoundDataBank"]] = 0x40
    memory[labels["_bBChannelsPlaying"]] = 2
    memory[labels["_bBEndSoundFlag"]] = 50
    for channel, pointer in ((2, 0xA000), (3, 0xA010)):
        memory[labels["_bBIsPlaying"] + channel] = 1
        word(memory, labels["_bBCh1Ticks"] + channel * 2, 0)
        word(memory, labels["_ZP_CURRENTLY_PLAYING_NOTE_1"] + channel * 2, pointer - 5)
    memory.bank(0x40)[0:10] = bytes([2, 0, 0x34, 0x12, 0x20, 255, 255, 0, 0, 0])
    memory.bank(0x40)[0x10:0x1A] = bytes([2, 0, 0, 3, 0x20, 255, 255, 0, 0, 0])


class PictureIrqTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.temp = tempfile.TemporaryDirectory()
        cls.directory = Path(cls.temp.name)
        cls.labels = build(cls.directory)

    @classmethod
    def tearDownClass(cls):
        cls.temp.cleanup()

    def setUp(self):
        self.m = load(self.directory, self.labels)

    def test_nested_guard_restores_each_callers_interrupt_state(self):
        outer = call(self.m, self.labels, "_beginPictureUpdate", p=0x20)
        inner = call(self.m, self.labels, "_beginPictureUpdate", p=0x24)
        self.assertEqual((outer.a, inner.a), (0, 4))
        self.assertEqual((outer.p & 4, inner.p & 4), (0, 4))
        self.assertEqual(word(self.m, self.labels["_pictureIrqDepth"]), 2)
        end = call(self.m, self.labels, "_endPictureUpdate", a=inner.a, p=0x24)
        self.assertEqual(end.p & 4, 4)
        self.assertEqual(word(self.m, self.labels["_pictureIrqDepth"]), 1)
        end = call(self.m, self.labels, "_endPictureUpdate", a=outer.a, p=0x24)
        self.assertEqual(end.p & 4, 0)
        self.assertEqual(word(self.m, self.labels["_pictureIrqDepth"]), 0)

    def test_sound_noise_timer_and_entire_picture_state_survive_irq(self):
        setup_sound(self.m, self.labels)
        self.m[0] = 6
        self.m[self.labels["b6Hund"]] = 59
        self.m[0x400 + 11] = 7
        call(self.m, self.labels, "_beginPictureUpdate")
        self.m[0], self.m[1] = 0x37, 5
        self.m.addr, self.m.mode, self.m.ctrl = [0x17FED, 0x9634], [0x56, 0x1A], 13
        self.m.fx = 0xF4
        self.m.cache[:] = bytes([0x13, 0x57, 0x9B, 0xDF])
        self.m.cache_index, self.m.cache_nibble_index = 3, 1
        self.m.mult_control, self.m.accumulator = 0x3F, 0x123456
        before = (list(self.m.addr), list(self.m.mode), self.m.ctrl, self.m.fx,
                  bytes(self.m.cache), self.m.cache_index, self.m.cache_nibble_index,
                  self.m.mult_control, self.m.accumulator)
        before_zp = bytes(self.m.ram[:256])
        before_vram = bytes(self.m.vram)
        cpu = MPU(memory=self.m, pc=0x1F00)
        cpu.a, cpu.x, cpu.y, cpu.p, cpu.sp = 0x93, 0x57, 0xCA, 0x21, 0xC3
        self.assertGreater(interrupt(cpu, self.m), 0)
        self.assertEqual((cpu.a, cpu.x, cpu.y, cpu.p & ~0x10, cpu.sp), (0x93, 0x57, 0xCA, 0x21, 0xC3))
        self.assertEqual((self.m[0], self.m[1]), (0x37, 5))
        self.assertEqual((self.m.addr, self.m.mode, self.m.ctrl, self.m.fx,
                          bytes(self.m.cache), self.m.cache_index, self.m.cache_nibble_index,
                          self.m.mult_control, self.m.accumulator), before)
        allowed = set(range(self.labels["_ZP_CURRENTLY_PLAYING_NOTE_1"], self.labels["_ZP_CURRENTLY_PLAYING_NOTE_1"] + 8))
        allowed.update(range(self.labels["SOUND_SREG"], self.labels["SOUND_SREG"] + 2))
        allowed.update(range(self.labels["IRQ_TMP_2"], self.labels["IRQ_TMP_2"] + 2))
        self.assertFalse([i for i in range(256) if self.m.ram[i] != before_zp[i] and i not in allowed])
        self.assertEqual(self.m.vram[:0x1F9C0], before_vram[:0x1F9C0])
        self.assertEqual(self.m.vram[0x1FA00:], before_vram[0x1FA00:])
        self.assertTrue(any(port == 1 for _, port, _, _ in self.m.data_accesses))
        self.assertTrue(all(fx == 0 for _, _, _, fx in self.m.data_accesses))
        self.assertEqual(self.m.vram[0x1F9C8:0x1F9CA], bytes([0x34, 0x12]))
        self.assertEqual(self.m.vram[0x1F9CC:0x1F9CE], bytes([0x34, 0x12]))
        self.assertEqual(self.m[0x400 + 11], 8)
        self.assertEqual(word(self.m, self.labels["_vSyncCounter"]), 1)
        for _ in range(3):
            interrupt(cpu, self.m)
        self.assertEqual(self.m[0x400 + 257 + 50], 1)
        self.assertEqual(word(self.m, self.labels["_vSyncCounter"]), 4)

    def test_queued_sprites_and_display_command_are_deferred_then_resumed(self):
        self.m[0] = 14
        start = self.labels["_bESpritesUpdatedBuffer"]
        payload = bytes([0x50, 7, 40, 0, 84, 8, 0xF0, 0, 0])
        for i, value in enumerate(payload):
            self.m[start + i] = value
        word(self.m, self.labels["_bESpritesUpdatedBufferPointer"], start + len(payload))
        self.m[self.labels["sendIrqCommand"]] = 1
        self.m[self.labels["_mainLoopCounter"]] = 7
        self.m[self.labels["_menuDirty"]] = 1
        token = call(self.m, self.labels, "_beginPictureUpdate").a
        cpu = MPU(memory=self.m, pc=0x1F00)
        cpu.p = 0x20
        interrupt(cpu, self.m)
        self.m[0] = 14
        self.assertEqual(word(self.m, self.labels["_bESpritesUpdatedBufferPointer"]), start + len(payload))
        self.assertEqual(self.m[self.labels["sendIrqCommand"]], 1)
        self.assertEqual(self.m[self.labels["lastMainLoopCounter"]], 255)
        for name in ("fixtureInputCalls", "fixtureMenuCalls", "fixtureStatusCalls", "fixtureKernelCalls"):
            self.assertEqual(self.m[self.labels[name]], 0)
        call(self.m, self.labels, "_endPictureUpdate", a=token)
        interrupt(cpu, self.m)
        self.m[0] = 14
        self.assertEqual(word(self.m, self.labels["_bESpritesUpdatedBufferPointer"]), start)
        self.assertEqual(self.m[self.labels["sendIrqCommand"]], 0)
        self.assertEqual(self.m[self.labels["lastMainLoopCounter"]], 7)
        self.assertEqual(self.m.vram[0x1FC08:0x1FC10], bytes([0x50, 7, 40, 0, 84, 0, 8, 0xF0]))
        for name in ("fixtureInputCalls", "fixtureMenuCalls", "fixtureStatusCalls", "fixtureKernelCalls"):
            self.assertEqual(self.m[self.labels[name]], 1)

    def test_disabled_caller_cannot_nest_an_irq(self):
        cpu = call(self.m, self.labels, "_beginPictureUpdate", p=0x24)
        self.assertEqual(interrupt(cpu, self.m), 0)
        cpu = call(self.m, self.labels, "_endPictureUpdate", a=cpu.a, p=cpu.p)
        self.assertEqual(cpu.p & 4, 4)

    def test_show_picture_map_clear_keeps_audio_running_without_corruption(self):
        setup_sound(self.m, self.labels)
        self.m[0] = 6
        self.m[self.labels["b6Hund"]] = 59
        self.m[0x400 + 11] = 9
        self.m.vram[:] = bytes(range(256)) * 512
        before = bytes(self.m.vram)
        self.m[0], self.m[1] = 3, 5
        token = call(self.m, self.labels, "_beginPictureUpdate", p=0x20).a
        cpu = MPU(memory=self.m, pc=self.labels["_b3InitLayer1Mapbase"])
        cpu.a, cpu.p, cpu.sp = 0x10, 0x20, 0xDF
        cpu.stPushWord(0x1FFE)
        injected = False
        for _ in range(100000):
            if not injected and self.m.vram_writes == 137:
                # Interrupt between the character byte and its tile attribute.
                saved = (cpu.a, cpu.x, cpu.y, cpu.p & ~0x10, cpu.sp,
                         self.m[0], self.m[1], list(self.m.addr), list(self.m.mode),
                         self.m.ctrl, self.m.fx)
                self.assertGreater(interrupt(cpu, self.m), 0)
                self.assertEqual((cpu.a, cpu.x, cpu.y, cpu.p & ~0x10, cpu.sp,
                                  self.m[0], self.m[1], self.m.addr, self.m.mode,
                                  self.m.ctrl, self.m.fx), saved)
                injected = True
            if cpu.pc == 0x1FFF:
                break
            cpu.step()
        else:
            self.fail("Production layer-map clear did not return")
        self.assertTrue(injected)
        self.assertEqual(cpu.sp, 0xDF)
        self.assertEqual(word(self.m, self.labels["_pictureIrqDepth"]), 1)
        end = call(self.m, self.labels, "_endPictureUpdate", a=token, p=cpu.p)
        self.assertEqual(end.p & 4, 0)
        self.assertEqual(word(self.m, self.labels["_pictureIrqDepth"]), 0)
        self.assertEqual((self.m[0], self.m[1]), (3, 5))
        # Clear all 64x32 tiles except the 40 menu characters; only PSG bytes
        # may differ elsewhere. This expected image does not use the renderer.
        expected = bytearray(before)
        expected[0xDA00 + 40 * 2:0xEA00] = bytes([0x80, 0x10]) * (64 * 32 - 40)
        self.assertEqual(self.m.vram[:0x1F9C0], expected[:0x1F9C0])
        self.assertEqual(self.m.vram[0x1FA00:], expected[0x1FA00:])
        self.assertEqual(word(self.m, self.labels["_vSyncCounter"]), 1)
        self.assertEqual(self.m[0x400 + 11], 10)
        self.assertEqual(self.m.vram[0x1F9C8:0x1F9CA], bytes([0x34, 0x12]))
        self.assertEqual(self.m.vram[0x1F9CC:0x1F9CE], bytes([0x34, 0x12]))
        self.assertEqual(self.m[self.labels["fixtureKernelCalls"]], 0)

    def test_non_vsync_guarded_entry_does_not_touch_graphics_or_time(self):
        call(self.m, self.labels, "_beginPictureUpdate")
        self.m[0], self.m[1] = 0x37, 5
        before = bytes(self.m.vram)
        cpu = MPU(memory=self.m, pc=0x1F00)
        cpu.p = 0x20
        interrupt(cpu, self.m, vsync=False)
        self.assertEqual(bytes(self.m.vram), before)
        self.assertEqual(word(self.m, self.labels["_vSyncCounter"]), 0)
        self.assertEqual(self.m[self.labels["fixtureKernelCalls"]], 0)
        self.assertEqual((self.m[0], self.m[1]), (0x37, 5))


if __name__ == "__main__":
    unittest.main()

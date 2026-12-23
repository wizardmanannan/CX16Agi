"""Execute the production sprite allocation/reuse routines on a 65C02.

Requires Python 3, py65, ca65 and ld65 (set CC65_BIN if not on PATH).
Run: python -m unittest discover -s tests -p 'test_sprite_reuse.py'

The fixture models the X16 bank window and the VERA registers used by the
reference check. Cel pixel rendering is replaced with a successful return;
these are allocation/ownership tests, not a full-game display test.
"""

import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest

from py65.devices.mpu65c02 import MPU


SRC = Path(__file__).resolve().parents[1] / "src"
FREE_BLOCKS = 2160
POOL_START = 0xEA00
METADATA_BANK = 0x30
CELS = 0xA100


class Memory:
    def __init__(self):
        self.ram = bytearray(65536)
        self.banks = {}
        self.vram = bytearray(131072)
        self.addr = [0, 0]
        self.mode = [0, 0]
        self.ctrl = 0
        self.fx = 0
        self.vram_writes = 0

    def bank(self, number):
        return self.banks.setdefault(number, bytearray(8192))

    def increment(self, port):
        steps = (0, 1, 2, 4, 8, 16, 32, 64, 128, 256, 512, 40, 80, 160, 320, 640)
        step = steps[self.mode[port] >> 4]
        if self.mode[port] & 8:
            step = -step
        self.addr[port] = (self.addr[port] + step) & 0x1FFFF

    def __getitem__(self, address):
        port = self.ctrl & 1
        if address == 0x9F20:
            return self.addr[port] & 255
        if address == 0x9F21:
            return (self.addr[port] >> 8) & 255
        if address == 0x9F22:
            return self.mode[port] & 0xFE | self.addr[port] >> 16
        if address == 0x9F25:
            return self.ctrl
        if address == 0x9F29 and (self.ctrl >> 1) & 63 == 2:
            return self.fx
        if address in (0x9F23, 0x9F24):
            port = address - 0x9F23
            if self.fx & 0x40:
                raise AssertionError("Reference scan must disable FX cache fill")
            value = self.vram[self.addr[port]]
            self.increment(port)
            return value
        if 0xA000 <= address < 0xC000:
            return self.bank(self.ram[0])[address - 0xA000]
        return self.ram[address]

    def __setitem__(self, address, value):
        value &= 255
        port = self.ctrl & 1
        if address == 0x9F20:
            self.addr[port] = self.addr[port] & ~255 | value
        elif address == 0x9F21:
            self.addr[port] = self.addr[port] & ~0xFF00 | value << 8
        elif address == 0x9F22:
            self.mode[port] = value & 0xFE
            self.addr[port] = self.addr[port] & 0xFFFF | (value & 1) << 16
        elif address == 0x9F25:
            self.ctrl = value
        elif address == 0x9F29 and (self.ctrl >> 1) & 63 == 2:
            self.fx = value
        elif address in (0x9F23, 0x9F24):
            port = address - 0x9F23
            self.vram[self.addr[port]] = value
            self.vram_writes += 1
            self.increment(port)
        elif 0xA000 <= address < 0xC000:
            self.bank(self.ram[0])[address - 0xA000] = value
        else:
            self.ram[address] = value


def build(directory):
    allocator = (SRC / "spriteAllocatorAsm.s").read_text().replace(
        ".importzp       sp", "; fixture defines sp"
    )
    view = (SRC / "viewAsm.s").read_text()
    wrapper = view[view.index("bEAllocateWidthToSpriteSize:"):view.index("bECopyToCelArray:")]
    copy = view[view.index("copyAddresses:"):view.index("celCopy:")]
    helper = (SRC / "spriteReuse.s").read_text()
    source = r'''.setcpu "65C02"
sreg = $02
sreg2 = $04
sp = $06
tmp4 = $08
ptr4 = $09
RAM_BANK = $00
VERA_addr_low = $9F20
VERA_addr_high = $9F21
VERA_addr_bank = $9F22
VERA_data0 = $9F23
VERA_data1 = $9F24
VERA_ctrl = $9F25
VERA_dc_video = $9F29
VERA_fx_ctrl = $9F29
SPRITE_ATTR_START = $1FC00
SPRITE_ATTR_SIZE = 8
SA_VERA_ADDRESS_LOW = 0
SA_VERA_ZORDER = 6
NO_SPRITES = 127
SPRITE_UPDATED_BUFFER_SIZE = 256
SPRITE_START = $EA00
SPRITE_ALLOCATOR_BANK = $0E
TRUE = 1
FALSE = 0
NOP_IMP = $EA
BRA_ABS = $80
ZP_TMP_24 = $70
ZP_TMP_25 = $72
MAX_VERA_SLOTS = $80
ALLOCATION_WIDTH = $81
ALLOCATION_HEIGHT = $82
NUMBER_OF_CELS = $83
VIEW_TABLE_CURRENT_CEL = $84
VIEW_TABLE_METADATA_BANK = $85
LOOP_VERA_ADDRESS = $86
ZP_TMP_40 = $88
ZP_TMP_41 = $8A
ZP_TMP_42 = $8C
REUSE_CEL_POINTER = ZP_TMP_40
REUSE_BLOCKS = ZP_TMP_41
REUSE_ADDRESS = ZP_TMP_42

; Same bank-switch calling convention as helpersAsm.s.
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
    source += allocator + "\n" + helper + '\n.segment "BANKRAM0E"\n' + wrapper
    source += '\n.segment "CODE"\n' + copy + r'''
celCopy:
    lda #SPRITE_ALLOCATOR_BANK
    sta RAM_BANK
    lda #TRUE
    rts
popa:
popax:
    rts
_trampoline:
    sta trampolineA
    lda RAM_BANK
    pha
    lda tmp4
    sta RAM_BANK
    lda trampolineA
    jsr callptr4
    sta trampolineA
    pla
    sta RAM_BANK
    lda trampolineA
    rts
callptr4:
    jmp (ptr4)
trampolineA: .byte 0
mul8x8to8:
    jsr mul8x8to16
    rts
; Match the production helper's A/Y -> A/X unsigned16-bit contract.
; The full linked vertical tests exercise its actual VERA multiplier path.
mul8x8to16:
    sta multiplyOperand
    lda #0
    ldx #0
    cpy #0
    beq multiplyDone
multiplyLoop:
    clc
    adc multiplyOperand
    bcc :+
    inx
:
    dey
    bne multiplyLoop
multiplyDone:
    rts
multiplyOperand: .byte 0
.segment "BANKRAM0E"
_bESpritesUpdatedBuffer: .res SPRITE_UPDATED_BUFFER_SIZE, 0
_bESpritesUpdatedBufferPointer: .word _bESpritesUpdatedBuffer
.export bEAllocateSpriteMemory, bETryReuseCel, bDFindFreeVramBlock
.export bDDeleteAllocationAsmCall, bEAllocateSpriteMemoryBulkAsm
.export _bESpritesUpdatedBuffer, _bESpritesUpdatedBufferPointer
.export _bDSpriteAllocTable, _bDBlocksBySizeFastLookup, _bEBulkAllocatedAddresses
.export _spriteFreeBlocks, _spriteMemoryLow, BLOCKS_TO_FIND
.export bEIsSpriteAllocationReferenced
.export _bDMarkForDeletionIndex, _bDRunSpriteGarbageCollector
.export bDMarkedForDeletionTableLow, bDMarkedForDeletionTableMiddle
.export bDMarkedForDeletionTableHigh, bDMarkedForDeletionAllocationWidth
.export bDMarkedForDeletionAllocationHeight
'''
    asm = directory / "fixture.s"
    asm.write_text(source)
    config = directory / "fixture.cfg"
    config.write_text('''MEMORY {
 ZP: start=$20, size=$40, type=rw;
 RAM: start=$4000, size=$5000, file=%O, fill=yes;
 D: start=$A000, size=$2000, file="%O.0d", fill=yes;
 E: start=$A000, size=$2000, file="%O.0e", fill=yes;
}
SEGMENTS {
 ZEROPAGE: load=ZP, type=zp;
 CODE: load=RAM, type=rw;
 DATA: load=RAM, type=rw;
 BANKRAM0D: load=D, type=rw;
 BANKRAM0E: load=E, type=rw;
}
''')
    def tool(name):
        return str(Path(os.environ["CC65_BIN"]) / name) if "CC65_BIN" in os.environ else shutil.which(name) or name
    subprocess.run([tool("ca65"), str(asm), "-I", str(SRC), "-o", str(directory / "fixture.o")], check=True)
    subprocess.run([tool("ld65"), "-C", str(config), "-o", str(directory / "fixture.bin"),
                    "-Ln", str(directory / "fixture.lbl"), str(directory / "fixture.o")], check=True)
    labels = {line.split()[2].lstrip("."): int(line.split()[1], 16)
              for line in (directory / "fixture.lbl").read_text().splitlines()}
    return labels


class SpriteReuseTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.temp = tempfile.TemporaryDirectory()
        cls.directory = Path(cls.temp.name)
        cls.labels = build(cls.directory)

    @classmethod
    def tearDownClass(cls):
        cls.temp.cleanup()

    def setUp(self):
        self.m = Memory()
        data = (self.directory / "fixture.bin").read_bytes()
        self.m.ram[0x4000:0x4000 + len(data)] = data
        for bank, suffix in ((13, "0d"), (14, "0e")):
            self.m.bank(bank)[:] = (self.directory / ("fixture.bin." + suffix)).read_bytes()
        self.m[0] = 13
        lut = self.labels["_bDBlocksBySizeFastLookup"]
        for width in (8, 16, 32, 64):
            for height in (8, 16, 32, 64):
                for carry in (0, 1):
                    self.m[lut + width + height + carry] = width * height // 64
        self.m[0] = 14
        self.m[0x80] = 2
        self.m[0x81] = self.m[0x82] = 3
        self.m[0x83] = 4
        self.m[0x84] = 3
        self.m[0x85] = METADATA_BANK
        self.word(0x86, CELS)

    def word(self, address, value=None):
        if value is None:
            return self.m[address] | self.m[address + 1] << 8
        self.m[address] = value
        self.m[address + 1] = value >> 8

    def free(self):
        return self.word(self.labels["_spriteFreeBlocks"])

    def call(self, name, a=0, x=0, p=0x24):
        # The real bESetLoop receives the loop-table base anew from its C
        # caller on every call. Its successful copy advances a private ZP
        # pointer to the chosen cel; keep the fixture's persistent base separate.
        loop_base = self.word(0x86) if name == "bEAllocateSpriteMemory" else None
        cpu = MPU(memory=self.m, pc=self.labels[name])
        cpu.a, cpu.x, cpu.p = a, x, p
        cpu.stPushWord(0x3FFE)
        for _ in range(1000000):
            if cpu.pc == 0x3FFF:
                if loop_base is not None:
                    self.word(0x86, loop_base)
                return cpu
            cpu.step()
        self.fail(f"{name} did not return (PC={cpu.pc:04x}, bank={self.m[0]})")

    def allocate(self, count, width=64, height=64):
        addresses = []
        self.m[0] = 13
        for _ in range(count):
            cpu = self.call("bDFindFreeVramBlock", width, height)
            address = cpu.a | cpu.x << 8 | self.m[2] << 16
            self.assertNotEqual(address, 0)
            addresses.append(address)
        self.m[0] = 14
        return addresses

    def cel(self, number, addresses=None):
        start = self.word(0x86) - 0xA000 + number * self.m[0x80] * 4
        data = self.m.bank(METADATA_BANK)
        if addresses is not None:
            for i, address in enumerate(addresses):
                data[start + i * 4:start + (i + 1) * 4] = address.to_bytes(4, "little")
        return [int.from_bytes(data[start + i * 4:start + (i + 1) * 4], "little")
                for i in range(self.m[0x80])]

    def displayed(self, slot, address, active=True):
        start = 0x1FC00 + slot * 8
        self.m.vram[start:start + 2] = (address >> 5).to_bytes(2, "little")
        self.m.vram[start + 6] = 0x0C if active else 0

    def queued(self, addresses, terminate=False):
        self.m[0] = 14
        pointer = self.labels["_bESpritesUpdatedBuffer"]
        for address in addresses:
            for value in (address >> 5 & 255, address >> 13, 0, 0, 0, 0x0C, 0xF0):
                self.m[pointer] = value
                pointer += 1
        if terminate:
            self.m[pointer] = self.m[pointer + 1] = 0
            pointer += 2
        self.word(self.labels["_bESpritesUpdatedBufferPointer"], pointer)

    def discarded(self, entries=None):
        old_bank = self.m[0]
        self.m[0] = 13
        fields = ("bDMarkedForDeletionTableLow", "bDMarkedForDeletionTableMiddle",
                  "bDMarkedForDeletionTableHigh", "bDMarkedForDeletionAllocationWidth",
                  "bDMarkedForDeletionAllocationHeight")
        if entries is not None:
            for i, (address, width, height) in enumerate(entries):
                for name, value in zip(fields, (address, address >> 8, address >> 16, width, height)):
                    self.m[self.labels[name] + i] = value
            self.m[self.labels["_bDMarkForDeletionIndex"]] = len(entries)
        result = []
        for i in range(self.m[self.labels["_bDMarkForDeletionIndex"]]):
            values = [self.m[self.labels[name] + i] for name in fields]
            result.append((values[0] | values[1] << 8 | values[2] << 16, values[3], values[4]))
        self.m[0] = old_bank
        return result

    def test_early_collection_frees_only_discarded_unreferenced_images(self):
        addresses = self.allocate(32)
        self.assertEqual(self.free(), 112)
        entries = [(address, 64, 64) for address in addresses[:6]]
        self.discarded(entries)
        self.displayed(127, addresses[1])
        self.queued([addresses[4]], terminate=True)
        self.call("_collectUnreferencedSpriteGarbage")
        self.assertEqual(self.discarded(), [entries[1], entries[4]])
        self.assertEqual(self.free(), 368)
        # The new split front and back now fit while both references survive.
        self.assertEqual(self.call("bEAllocateSpriteMemory").a, 1)
        self.allocate(2)
        self.assertEqual(self.free(), 112)
        self.assertTrue(all(address not in self.cel(3) for address in (addresses[1], addresses[4])))
        self.assertEqual(self.m.vram_writes, 0)

    def test_early_collection_retains_dimensions_for_later_gc(self):
        large = self.allocate(2)
        small = self.allocate(1, 8, 64)[0]
        entries = [(large[0], 64, 64), (small, 8, 64), (large[1], 64, 64)]
        self.discarded(entries)
        self.queued([small], terminate=True)
        self.call("_collectUnreferencedSpriteGarbage")
        self.assertEqual(self.discarded(), [entries[1]])
        self.assertEqual(self.free(), FREE_BLOCKS - 8)
        self.queued([])  # The pending sprite was retired by a later update.
        self.m[0] = 13
        self.call("_bDRunSpriteGarbageCollector")
        self.assertEqual(self.discarded(), [])
        self.assertEqual(self.free(), FREE_BLOCKS)

    def test_early_collection_preserves_caller_bank_zp_vera_and_irq(self):
        address = self.allocate(1)[0]
        self.discarded([(address, 64, 64)])
        self.m.ram[2:0x20] = bytes(range(2, 0x20))
        self.m[0] = 9
        self.m.addr = [0x1FFFF, 0x12345]
        self.m.mode = [0x18, 0x20]
        self.m.ctrl = 0x0B
        self.m.fx = 0xF7
        before_zp = bytes(self.m.ram[:256])
        before_vera = (list(self.m.addr), list(self.m.mode), self.m.ctrl, self.m.fx)
        cpu = self.call("_collectUnreferencedSpriteGarbage", a=0x93, x=0x57, p=0x29)
        self.assertEqual(bytes(self.m.ram[:256]), before_zp)
        self.assertEqual((self.m.addr, self.m.mode, self.m.ctrl, self.m.fx), before_vera)
        # PHP sets the stacked B bit; it is not a physical processor flag.
        self.assertEqual((cpu.a, cpu.x, cpu.y, cpu.p & ~0x10, cpu.sp), (0x93, 0x57, 0, 0x29, 255))
        self.assertEqual(self.free(), FREE_BLOCKS)

    def test_early_collection_rejects_invalid_queue_count(self):
        address = self.allocate(1)[0]
        self.discarded([(address, 64, 64)])
        self.m[0] = 13
        self.m[self.labels["_bDMarkForDeletionIndex"]] = 101
        before = bytes(self.m.bank(13))
        free = self.free()
        self.m[0] = 9
        self.call("_collectUnreferencedSpriteGarbage")
        self.assertEqual(bytes(self.m.bank(13)), before)
        self.assertEqual(self.free(), free)
        self.assertEqual(self.m[0], 9)

    def test_early_collection_retains_all_images_for_invalid_update_queue(self):
        addresses = self.allocate(2)
        entries = [(address, 64, 64) for address in addresses]
        self.discarded(entries)
        self.word(self.labels["_bESpritesUpdatedBufferPointer"], self.labels["_bESpritesUpdatedBuffer"] + 1)
        before = self.free()
        self.call("_collectUnreferencedSpriteGarbage")
        self.assertEqual(self.discarded(), entries)
        self.assertEqual(self.free(), before)

    def test_normal_allocation_preserves_other_cached_cels(self):
        donor = self.allocate(2)
        self.cel(0, donor)
        before = self.free()
        cpu = self.call("bEAllocateSpriteMemory")
        self.assertEqual(cpu.a, 1)
        self.assertEqual(self.cel(0), donor)
        self.assertEqual(self.cel(3), [POOL_START + 4096, POOL_START + 6144])
        self.assertEqual(self.free(), before - 128)

    def test_projected_warning_reuses_complete_cel_without_counter_change(self):
        addresses = self.allocate(25)  # 560 blocks free; a cel would leave432.
        self.cel(0, addresses[:2])
        self.assertEqual(self.m[self.labels["_spriteMemoryLow"]], 0)
        before = self.free()
        cpu = self.call("bEAllocateSpriteMemory", p=0x20)
        self.assertEqual(cpu.a, 1)
        self.assertEqual(cpu.p & 4, 0)
        self.assertEqual(self.m[0], 14)
        self.assertEqual(self.cel(0), [0, 0])
        self.assertEqual(self.cel(3), addresses[:2])
        self.assertEqual(self.free(), before)
        self.assertEqual(self.m.vram_writes, 0)

    def test_displayed_and_queued_pieces_are_protected(self):
        addresses = self.allocate(29)
        for i in range(3):
            self.cel(i, addresses[i * 2:i * 2 + 2])
        self.displayed(127, addresses[1])  # Check every piece, including slot127.
        self.queued([addresses[2]])
        self.assertEqual(self.call("bEAllocateSpriteMemory").a, 1)
        self.assertEqual(self.cel(0), addresses[:2])
        self.assertEqual(self.cel(1), addresses[2:4])
        self.assertEqual(self.cel(2), [0, 0])
        self.assertEqual(self.cel(3), addresses[4:6])

    def test_incomplete_donor_is_left_untouched(self):
        addresses = self.allocate(29)
        self.cel(0, [addresses[0], 0])
        self.cel(1, addresses[1:3])
        self.assertEqual(self.call("bEAllocateSpriteMemory").a, 1)
        self.assertEqual(self.cel(0), [addresses[0], 0])
        self.assertEqual(self.cel(1), [0, 0])
        self.assertEqual(self.cel(3), addresses[1:3])

    def test_no_safe_donor_falls_back_to_available_memory(self):
        addresses = self.allocate(29)
        self.cel(0, addresses[:2])
        self.displayed(1, addresses[0])
        before = self.free()
        self.assertEqual(self.call("bEAllocateSpriteMemory").a, 1)
        self.assertEqual(self.cel(0), addresses[:2])
        self.assertTrue(all(self.cel(3)))
        self.assertEqual(self.free(), before - 128)
        self.assertEqual(self.m[self.labels["_spriteMemoryLow"]], 1)

    def test_failed_bulk_rolls_back_and_returns_false(self):
        addresses = self.allocate(32)  # Only one large piece remains.
        self.cel(0, addresses[:2])
        self.displayed(1, addresses[0])
        before = self.free()
        self.assertEqual(self.call("bEAllocateSpriteMemory").a, 0)
        self.assertEqual(self.cel(0), addresses[:2])
        self.assertEqual(self.cel(3), [0, 0])
        self.assertEqual(self.free(), before)

    def test_other_object_metadata_is_not_a_donor(self):
        addresses = self.allocate(33)
        self.m.bank(METADATA_BANK + 1)[0x100:0x108] = b"".join(a.to_bytes(4, "little") for a in addresses[:2])
        before = bytes(self.m.bank(METADATA_BANK + 1))
        self.assertEqual(self.call("bEAllocateSpriteMemory").a, 0)
        self.assertEqual(bytes(self.m.bank(METADATA_BANK + 1)), before)

    def test_repeated_cycling_reuses_allocations_without_growth(self):
        addresses = self.allocate(29)
        self.cel(0, addresses[:2])
        self.cel(1, addresses[2:4])
        before = self.free()
        current = 0
        for step in range(32):
            for i, address in enumerate(self.cel(current)):
                self.displayed(i + 1, address)
            target = (current + 1) % 4
            self.m[0x84] = target
            if not all(self.cel(target)):
                self.assertEqual(self.call("bEAllocateSpriteMemory").a, 1)
            self.queued(self.cel(target), terminate=True)
            # Model the next IRQ commit before beginning another update batch.
            for i, address in enumerate(self.cel(target)):
                self.displayed(i + 1, address)
            self.queued([])
            current = target
        self.assertEqual(self.free(), before)

    def test_exact_reserve_boundary_prefers_reuse(self):
        addresses = self.allocate(23)
        self.allocate(1, 64, 32)
        self.allocate(1, 32, 32)
        self.assertEqual(self.free(), 640)
        self.cel(0, addresses[:2])
        self.assertEqual(self.call("bEAllocateSpriteMemory").a, 1)
        self.assertEqual(self.cel(0), [0, 0])
        self.assertEqual(self.free(), 640)  # Fresh128blocks would leave512.

    def test_one_block_above_projected_reserve_allocates_without_reuse(self):
        addresses = self.allocate(23)
        self.allocate(1, 64, 32)
        for height in (64, 32, 16, 8):
            self.allocate(1, 8, height)
        self.assertEqual(self.free(), 641)
        self.cel(0, addresses[:2])
        self.assertEqual(self.call("bEAllocateSpriteMemory").a, 1)
        self.assertEqual(self.cel(0), addresses[:2])
        self.assertTrue(all(self.cel(3)))
        self.assertEqual(self.free(), 513)
        self.assertEqual(self.m[self.labels["_spriteMemoryLow"]], 0)

    def test_delete_every_block_count_preserves_neighbors(self):
        # Check small deletes and every unrolled entry point.
        for width, height in ((8, 8), (8, 16), (8, 32), (8, 64),
                              (16, 64), (32, 64), (64, 64)):
            with self.subTest(width=width, height=height):
                blocks = width * height // 64
                before = self.free()
                addresses = self.allocate(3, width, height)
                address = addresses[1]
                self.m[0] = 13
                self.m[self.labels["BLOCKS_TO_FIND"]] = blocks
                table = self.labels["_bDSpriteAllocTable"]
                first = table + (address - POOL_START) // 32
                self.assertEqual(self.free(), before - blocks * 3)
                self.m[2] = address >> 16
                self.call("bDDeleteAllocationAsmCall", address & 255, address >> 8 & 255)
                self.assertEqual(self.free(), before - blocks * 2)
                self.assertTrue(all(self.m[first + i] == 0 for i in range(blocks)))
                self.assertTrue(self.m[first - 1] and self.m[first + blocks])
                # An already-cleared allocation must not count twice.
                self.m[2] = address >> 16
                self.call("bDDeleteAllocationAsmCall", address & 255, address >> 8 & 255)
                self.assertEqual(self.free(), before - blocks * 2)
                allocated = sum(bool(self.m[table + i]) for i in range(FREE_BLOCKS))
                self.assertEqual(self.free(), FREE_BLOCKS - allocated)
                self.m[0] = 14

    def test_warning_edges_follow_allocation_and_actual_free(self):
        self.allocate(25)
        self.allocate(1, 64, 32)
        for height in (64, 32, 16, 8):
            self.allocate(1, 8, height)
        self.assertEqual(self.free(), 513)
        self.assertEqual(self.m[self.labels["_spriteMemoryLow"]], 0)

        address = self.allocate(1, 8, 8)[0]
        self.assertEqual(self.free(), 512)
        self.assertEqual(self.m[self.labels["_spriteMemoryLow"]], 1)

        self.m[0] = 13
        self.m[self.labels["BLOCKS_TO_FIND"]] = 1
        self.m[2] = address >> 16
        self.call("bDDeleteAllocationAsmCall", address & 255, address >> 8 & 255)
        self.assertEqual(self.free(), 513)
        self.assertEqual(self.m[self.labels["_spriteMemoryLow"]], 0)

    def test_fragmentation_above_warning_uses_fallback_donor(self):
        donor = self.allocate(2)
        small = self.allocate(254, 8, 64)
        self.assertEqual(self.free(), 0)
        self.m[0] = 13
        for address in small[::2]:
            self.m[self.labels["BLOCKS_TO_FIND"]] = 8
            self.m[2] = address >> 16
            self.call("bDDeleteAllocationAsmCall", address & 255, address >> 8 & 255)
        self.m[0] = 14
        self.assertEqual(self.free(), 1016)  # Many small gaps, no64-blockspan.
        self.cel(0, donor)
        self.assertEqual(self.call("bEAllocateSpriteMemory").a, 1)
        self.assertEqual(self.cel(0), [0, 0])
        self.assertEqual(self.cel(3), donor)
        self.assertEqual(self.free(), 1016)

    def test_four_large_objects_keep_cycling_with_back_buffers_reserved(self):
        # The Christmas flight's allocation sizes: four objects, four cels
        # each, two64x64 pieces percel, plus two back-buffer pieces perobject.
        # Exercise allocation and IRQ reference lifetimes, without scripts
        # or pixel rendering. Full caching would require80KiB.
        fronts = []
        for obj in range(4):
            self.word(0x86, CELS + obj * 0x100)
            self.allocate(2)  # Back buffers are never donation candidates.
            self.m[0x84] = 0
            self.assertEqual(self.call("bEAllocateSpriteMemory").a, 1)
            fronts.extend(self.cel(0))
        for slot, address in enumerate(fronts, 1):
            self.displayed(slot, address)

        for frame in range(40):
            pending = []
            for obj in range(4):
                self.word(0x86, CELS + obj * 0x100)
                target = (frame + 1) % 4
                self.m[0x84] = target
                if not all(self.cel(target)):
                    self.assertEqual(self.call("bEAllocateSpriteMemory").a, 1)
                pending.extend(self.cel(target))
                self.queued(pending)
            for slot, address in enumerate(pending, 1):
                self.displayed(slot, address)
            self.queued([])
        self.assertGreaterEqual(self.free(), 512)
        self.assertLessEqual((FREE_BLOCKS - self.free()) * 32, 69120)

    def test_reference_scan_preserves_vera_state_and_ignores_inactive_slots(self):
        address = self.allocate(1)[0]
        self.displayed(0, address, active=False)
        self.m.addr = [0x1FFFF, 0x12345]
        self.m.mode = [0x18, 0x20]
        self.m.ctrl = 0x0B
        self.m.fx = 0xF7
        before = (list(self.m.addr), list(self.m.mode), self.m.ctrl, self.m.fx)
        self.m[2] = address >> 16
        cpu = self.call("bEIsSpriteAllocationReferenced", address & 255, address >> 8 & 255, p=0x28)
        self.assertEqual(cpu.a, 0)
        self.assertEqual(cpu.p & 0x0C, 8)  # Decimal and IRQ state restored.
        self.assertEqual((self.m.addr, self.m.mode, self.m.ctrl, self.m.fx), before)
        self.assertEqual(self.m.vram_writes, 0)

    def test_malformed_pending_queue_prevents_donation(self):
        addresses = self.allocate(33)
        self.cel(0, addresses[:2])
        self.word(self.labels["_bESpritesUpdatedBufferPointer"], self.labels["_bESpritesUpdatedBuffer"] + 1)
        self.assertEqual(self.call("bEAllocateSpriteMemory").a, 0)
        self.assertEqual(self.cel(0), addresses[:2])
        self.assertEqual(self.cel(3), [0, 0])


if __name__ == "__main__":
    unittest.main()

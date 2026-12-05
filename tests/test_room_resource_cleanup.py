"""Execute production room resource cleanup with the real banked allocator.

The full linked engine supplies b6DiscardResources, b9DiscardView, the bank
trampoline, picture cleanup and allocation/deallocation. The fixture installs
synthetic loaded-view records, including a dynamically selected glyph absent
from dependency tables. No game assets or renderer stubs are required.
"""

import hashlib
import json
import unittest

import test_full_sprite_irq as full
from test_picture_irq import word


BANK_RESULT = 0x6500
POOL_COUNTS = (80, 50, 60, 24, 18)
POOL_SIZES = (100, 160, 1600, 4000, 8000)
POOL_FIRST_BANKS = (0x13, 0x14, 0x15, 0x21, 0x2D)


class RoomResourceCleanupTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        full.FullSpriteIrqTests.setUpClass()
        cls.engine = full.FullSpriteIrqTests()
        cls.labels = cls.engine.labels
        report = cls.engine.build / "build_report.json"
        if report.exists():
            recorded = json.loads(report.read_text())["source_sha256"]
            for name in ("meka.c", "memoryManager.c", "picture.c"):
                actual = hashlib.sha256((full.ROOT / "src" / name).read_bytes()).hexdigest()
                if actual != recorded.get(name, recorded.get("src/" + name)):
                    raise AssertionError(f"Stale linked build: src/{name}")

    @classmethod
    def tearDownClass(cls):
        full.FullSpriteIrqTests.tearDownClass()

    def allocation_bytes(self, memory):
        start = self.labels["_allocationArray"] - 0xA000
        return bytes(memory.bank(16)[start:start + sum(POOL_COUNTS)])

    def allocation_index(self, bank, address):
        for group in range(len(POOL_FIRST_BANKS) - 1, -1, -1):
            if bank >= POOL_FIRST_BANKS[group]:
                offset = (bank - POOL_FIRST_BANKS[group]) * 8000 + address - 0xA000
                self.assertEqual(offset % POOL_SIZES[group], 0)
                segment = offset // POOL_SIZES[group]
                self.assertLess(segment, POOL_COUNTS[group])
                return sum(POOL_COUNTS[:group]) + segment
        self.fail(f"Unexpected allocation bank {bank:02X}")

    def allocate(self, memory, size):
        self.engine.run_code(memory, "pushax", bank=16, a=size & 255, x=size >> 8)
        cpu, _ = self.engine.run_code(memory, "_b10BankedAlloc", bank=16,
                                      a=BANK_RESULT & 255, x=BANK_RESULT >> 8)
        address, bank = cpu.a | cpu.x << 8, memory[BANK_RESULT]
        self.assertNotEqual(address, 0)
        self.assertEqual(word(memory, self.labels["sp"]), full.STACK)
        self.assertEqual(self.allocation_bytes(memory)[self.allocation_index(bank, address)], 1)
        return bank, address

    def install_view(self, memory, number, cels_per_loop, *, split=False, loaded=True,
                     raw_size=60):
        r = self.engine
        view_size = memory[self.labels["_sizeOfView"]]
        loop_size = memory[self.labels["_sizeOfLoop"]]
        cel_size = memory[self.labels["_sizeOfCel"]]
        allocations = []

        def allocate(size):
            result = self.allocate(memory, size)
            allocations.append(result)
            return result

        raw_bank, raw = allocate(raw_size)
        loop_bank, loops = allocate(len(cels_per_loop) * loop_size)
        for loop_index, count in enumerate(cels_per_loop):
            cel_bank, cels = allocate(count * cel_size)
            memory[0] = loop_bank
            loop = loops + loop_index * loop_size
            for field, value, size in (("_offsetOfNumberOfCels", count, 1),
                                       ("_offsetOfCels", cels, 2),
                                       ("_offsetOfCelsBank", cel_bank, 1)):
                r.field(memory, loop, field, value, size)
            for cel_index in range(count):
                split_bank, split_pointer = allocate(500) if split and cel_index == 0 else (0, 0)
                memory[0] = cel_bank
                cel = cels + cel_index * cel_size
                for field, value, size in (("_offsetOfCelWidth", 34 if split_pointer else 8, 1),
                                           ("_offsetOfCelHeight", 38 if split_pointer else 10, 1),
                                           ("_offsetOfBmp", raw + 12, 2),
                                           ("_offsetOfBmpBank", raw_bank, 1),
                                           ("_offsetOfSplitCelPointers", split_pointer, 2),
                                           ("_offsetOfSplitCelBank", split_bank, 1)):
                    r.field(memory, cel, field, value, size)
        memory.ram[full.VIEW:full.VIEW + view_size] = bytes(view_size)
        memory[full.VIEW] = int(loaded)  # View.loaded is the first byte.
        for field, value, size in (("_offsetOfNumberOfLoops", len(cels_per_loop), 1),
                                   ("_offsetOfLoops", loops, 2),
                                   ("_offsetOfLoopsBank", loop_bank, 1)):
            r.field(memory, full.VIEW, field, value, size)
        # The raw-resource pointer/bank immediately precede maxCels in View.
        raw_offset = memory[self.labels["_offsetOfMaxCels"]] - 3
        word(memory, full.VIEW + raw_offset, raw)
        memory[full.VIEW + raw_offset + 2] = raw_bank
        r.copy_to_bank(memory, full.VIEW, 17,
                       self.labels["_loadedViews"] + number * view_size, view_size)
        return allocations

    def test_dynamic_views_and_split_data_are_freed_once_without_touching_other_allocations(self):
        memory = self.engine.load()
        self.engine.run_code(memory, "_b10InitDynamicMemory", bank=16)
        self.assertEqual(self.allocation_bytes(memory), bytes(sum(POOL_COUNTS)))
        view_index = self.labels["_b4ViewIndex"] - 0xA000
        self.assertEqual(memory.bank(4)[view_index:view_index + 768], bytes(768))

        glyph = self.install_view(memory, 50, (1,))
        # View255 checks the upper end of the room's256-entry cleanup loop.
        split_view = self.install_view(memory, 255, (2, 1), split=True, raw_size=1800)
        # Stale fields in an unloaded record must never cause a deallocation.
        inactive = self.install_view(memory, 200, (1,), loaded=False)
        sentinel_bank, sentinel = self.allocate(memory, 2200)
        memory.bank(sentinel_bank)[sentinel - 0xA000:sentinel - 0xA000 + 32] = bytes([0xA5]) * 32
        before_vram = bytes(memory.vram)
        before = self.allocation_bytes(memory)
        expected = bytearray(before)
        for bank, address in glyph + split_view:
            expected[self.allocation_index(bank, address)] = 0

        for _ in range(2):
            cpu, _ = self.engine.run_code(memory, "_b6DiscardResources", bank=6, p=0x20)
            self.assertEqual((memory[0], cpu.p & 4, cpu.sp), (6, 0, 255))
            self.assertEqual(word(memory, self.labels["sp"]), full.STACK)
            self.assertEqual(self.allocation_bytes(memory), expected)
            self.assertEqual(bytes(memory.vram), before_vram)
            view_size = memory[self.labels["_sizeOfView"]]
            loaded_views = self.labels["_loadedViews"] - 0xA000
            for number in (50, 255):
                self.assertEqual(memory.bank(17)[loaded_views + number * view_size], 0)
            for bank, address in inactive + [(sentinel_bank, sentinel)]:
                self.assertEqual(self.allocation_bytes(memory)[self.allocation_index(bank, address)], 1)
            self.assertEqual(memory.bank(sentinel_bank)[sentinel - 0xA000:sentinel - 0xA000 + 32],
                             bytes([0xA5]) * 32)


if __name__ == "__main__":
    unittest.main()

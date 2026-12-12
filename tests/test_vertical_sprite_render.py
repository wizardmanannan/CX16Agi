"""Load and display two-dimensional split sprites through the linked engine.

Only the disk-resource boundary is supplied by the fixture. The production
VIEW loader, banked allocator, splitter, sprite allocation/reuse, renderer and
IRQ attribute writer execute unchanged. Synthetic resources make the 64-row
boundaries and mirrored priority masks independently checkable without game
assets. The VERA model also implements the production multiplier's cache write.
"""

import hashlib
import json
import re
import unittest

from py65.devices.mpu65c02 import MPU

import test_full_sprite_irq as full
from test_add_to_pic import encode_rows
from test_picture_graphics_irq import GraphicsMemory
from test_picture_irq import interrupt, word


BANK_RESULT = 0x6500


class VerticalMemory(GraphicsMemory):
    def __setitem__(self, address, value):
        if address in (0x9F23, 0x9F24) and self.fx == 0x40 and self.mult_control & 0x10:
            # r49 video.c: FX cache writes use accumulator +/- signed product
            # when multiplier mode is enabled, without changing the cache.
            cached, control = bytes(self.cache), self.mult_control
            product = int.from_bytes(cached[:2], 'little', signed=True) * \
                int.from_bytes(cached[2:], 'little', signed=True)
            result = self.accumulator - product if control & 0x20 else self.accumulator + product
            self.cache[:] = (result & 0xFFFFFFFF).to_bytes(4, 'little')
            self.mult_control &= ~0x10
            try:
                super().__setitem__(address, value)
            finally:
                self.cache[:], self.mult_control = cached, control
        else:
            super().__setitem__(address, value)


def view_resource(pixels, cel_count=1, mirrored=False):
    """One loop, or two loops sharing a source cel with mirror-loop=0."""
    loop_count = 2 if mirrored else 1
    loop_start = 5 + loop_count * 2
    cel_start = 1 + cel_count * 2
    result = bytearray([0, 0, loop_count, 0, 0])
    result.extend(loop_start.to_bytes(2, 'little') * loop_count)
    result.append(cel_count)
    result.extend(cel_start.to_bytes(2, 'little') * cel_count)
    result.extend((len(pixels[0]), len(pixels), 0x81 if mirrored else 1))
    result.extend(encode_rows(pixels, 1))
    return bytes(result)


class VerticalSpriteRenderTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        full.FullSpriteIrqTests.setUpClass()
        cls.engine = full.FullSpriteIrqTests()
        cls.labels = cls.engine.labels
        wanted = {'b11ShowObjIrqHandler', 'b11ClearObjIrqHandler',
                  'bEHandleSpriteUpdates', 'sendIrqCommand'}
        for line in (cls.engine.build / 'agi.dbg').read_text().splitlines():
            if not line.startswith('sym\t'):
                continue
            name = re.search(r'\bname="([^"]+)"', line)
            value = re.search(r'\bval=(0x[0-9A-Fa-f]+|[0-9]+)', line)
            if name and value and name[1] in wanted:
                cls.labels[name[1]] = int(value[1], 0)
        report = cls.engine.build / 'build_report.json'
        if report.exists():
            recorded = json.loads(report.read_text())['source_sha256']
            for name in ('splitView.s', 'showObj.c', 'showObjAsm.s'):
                actual = hashlib.sha256((full.ROOT / 'src' / name).read_bytes()).hexdigest()
                if actual != recorded.get(name, recorded.get('src/' + name)):
                    raise AssertionError(f'Stale linked build: src/{name}')

    @classmethod
    def tearDownClass(cls):
        full.FullSpriteIrqTests.tearDownClass()

    def allocate_ram(self, memory, size):
        self.engine.run_code(memory, 'pushax', bank=16, a=size & 255, x=size >> 8)
        cpu, _ = self.engine.run_code(memory, '_b10BankedAlloc', bank=16,
                                      a=BANK_RESULT & 255, x=BANK_RESULT >> 8)
        self.assertEqual(word(memory, self.labels['sp']), full.STACK)
        return memory[BANK_RESULT], cpu.a | cpu.x << 8

    def load_view(self, pixels, *, mirrored=False, cel_count=1):
        base = self.engine.load()
        memory = VerticalMemory()
        memory.__dict__.update(base.__dict__)
        self.engine.run_code(memory, '_b10InitDynamicMemory', bank=16)
        self.engine.run_code(memory, '_bFInitPaletteManager', bank=15)
        raw = view_resource(pixels, cel_count, mirrored)
        self.assertLessEqual(len(raw), 8000)
        raw_bank, raw_pointer = self.allocate_ram(memory, len(raw))
        memory.bank(raw_bank)[raw_pointer - 0xA000:raw_pointer - 0xA000 + len(raw)] = raw
        memory[0] = 9
        cpu = MPU(memory=memory, pc=self.labels['_b9LoadViewFile'])
        cpu.a, cpu.p = full.VIEW_NUMBER, 0x20
        cpu.stPushWord(full.RETURN - 1)
        loads = 0
        for _ in range(8_000_000):
            if cpu.pc == full.RETURN:
                break
            if cpu.pc == self.labels['_b6LoadAGIFile'] and memory[0] == 6:
                # Model the external resource read only. The caller and all
                # parsing/allocation that follows remain production code.
                loads += 1
                destination = cpu.a | cpu.x << 8
                stack = word(memory, self.labels['sp'])
                self.assertEqual(word(memory, stack + 2), 2)  # VIEW resource type
                memory.ram[destination:destination + 14] = bytes(14)
                word(memory, destination, len(raw))
                word(memory, destination + 2, len(raw))
                word(memory, destination + 4, raw_pointer)
                memory[destination + 6] = raw_bank
                word(memory, self.labels['sp'], stack + 4)
                cpu.pc = (cpu.stPopWord() + 1) & 65535
                continue
            self.assertNotEqual(memory[cpu.pc], 0, f'Loader BRK bank={memory[0]:02X} PC={cpu.pc:04X}')
            cpu.step()
        else:
            self.fail(f'VIEW loader did not return: bank={memory[0]:02X} PC={cpu.pc:04X}')
        self.assertEqual(loads, 1)
        self.assertEqual((cpu.sp, memory[0], word(memory, self.labels['sp'])), (255, 9, full.STACK))
        self.assertEqual(word(memory, self.labels['_pictureIrqDepth']), 0)
        self.pixels, self.flipped = pixels, mirrored
        self.width, self.height = len(pixels[0]), len(pixels)
        self.columns, self.rows = (self.width + 31) // 32, (self.height + 63) // 64
        self.pieces = self.columns * self.rows
        self.cel_count = cel_count
        self.loop = int(mirrored)
        self.tab = self.labels['_viewtab'] + full.ENTRY * memory[self.labels['_sizeOfViewTab']]
        self.metadata = self.labels['_viewTableMetadata'] + full.ENTRY * 10
        return memory

    def field(self, memory, base, name, value, size=1, bank=9):
        old = memory[0]
        memory[0] = bank
        self.engine.field(memory, base, name, value, size)
        memory[0] = old

    def get(self, memory, base, name, size=1, bank=9):
        old = memory[0]
        memory[0] = bank
        address = base + memory[self.labels[name]]
        value = sum(memory[address + i] << (8 * i) for i in range(size))
        memory[0] = old
        return value

    def install_actor(self, memory, *, left=11, top=8, cel=0, moving=False):
        self.left, self.top, self.cel, self.priority = left, top, cel, 5
        for name, value, size in (
                ('_offsetOfCurrentView', full.VIEW_NUMBER, 1),
                ('_offsetOfCurrentLoop', self.loop, 1), ('_offsetOfCurrentCel', cel, 1),
                ('_offsetOfEntryNum', full.ENTRY, 1), ('_offsetOfPriority', 5, 1),
                ('_offsetOfXPos', left, 2), ('_offsetOfYPos', top + self.height - 1, 2),
                ('_offsetOfFlags', 0x2F1 if moving else 0x41, 2),
                ('_offsetOfDirection', 3 if moving else 0, 1)):
            self.field(memory, self.tab, name, value, size)
        self.priorities = [[4] * 160 for _ in range(168)]
        for y in range(top, min(168, top + self.height)):
            for x in range(left, min(160, left + self.width)):
                if (x - left) % 32 in (1, 2, 29, 30) and (y - top) % 64 in (0, 1, 61, 62, 63):
                    self.priorities[y][x] = 12
                if (x - left) % 32 == 15 and (y - top) % 64 in (61, 62, 63):
                    self.priorities[y][x] = 2
        for y, row in enumerate(self.priorities):
            for x in range(0, 160, 2):
                memory.vram[0x9600 + y * 80 + x // 2] = row[x] << 4 | row[x + 1]

    def expected(self):
        result = [bytearray(2048) for _ in range(self.pieces)]
        for y, row in enumerate(self.pixels):
            for x, color in enumerate(row):
                sx, sy = self.left + (self.width - 1 - x if self.flipped else x), self.top + y
                p = self.priorities[sy][sx]
                while p <= 2 and sy + 1 < 168:
                    sy += 1
                    p = self.priorities[sy][sx]
                if color != 1 and (p <= 2 or p <= self.priority):
                    piece = (y // 64) * self.columns + x // 32
                    result[piece][(y % 64) * 32 + x % 32] = (1 if color == 0 else color) * 17
        return result

    def groups(self, memory):
        bank = self.get(memory, self.metadata, '_offsetOfViewMetadataBank', bank=14)
        pointer = self.get(memory, self.metadata, '_offsetoOfLoopsVeraAddressesPointers', 2, bank=14)
        back = self.get(memory, self.metadata, '_offsetOfBackBuffers', 2, bank=14)
        old, memory[0] = memory[0], bank
        front = word(memory, pointer + self.loop * 2) + self.cel * self.pieces * 4
        def group(address):
            return [sum(memory[address + j * 4 + i] << (i * 8) for i in range(4))
                    for j in range(self.pieces)]
        result = group(front), group(back)
        memory[0] = old
        return result

    def queue(self, memory):
        old, memory[0] = memory[0], 14
        start = self.labels['_bESpritesUpdatedBuffer']
        end = word(memory, self.labels['_bESpritesUpdatedBufferPointer'])
        result = [bytes(memory[a + i] for i in range(7)) for a in range(start, end, 7)]
        memory[0] = old
        return result

    def blit(self, memory, *, disabled=False, success=True):
        before = bytes(memory.vram)
        self.engine.run_code(memory, 'pusha', bank=9, a=full.ENTRY)
        cpu, counts = self.engine.run_code(memory, '_agiBlit', bank=9, a=1,
                                          p=0x24 if disabled else 0x20,
                                          interrupted=True, limit=5_000_000)
        self.assertEqual((cpu.a, cpu.sp, memory[0], cpu.p & 4),
                         (int(success), 255, 9, 4 if disabled else 0))
        self.assertEqual(word(memory, self.labels['sp']), full.STACK)
        self.assertEqual(word(memory, self.labels['_pictureIrqDepth']), 0)
        records = self.queue(memory)
        self.assertEqual(len(records), self.pieces if success else 0)
        expected_vram = bytearray(before)
        for index, (record, expected) in enumerate(zip(records, self.expected())):
            address = int.from_bytes(record[:2], 'little') << 5
            self.assertEqual(memory.vram[address:address + 2048], expected,
                             f'Wrong pixel data in row {index // self.columns}, column {index % self.columns}')
            expected_vram[address:address + 2048] = expected
            col, row = index % self.columns, index // self.columns
            expected_x = 2 * (self.left + self.width - col * 32) - 64 if self.flipped else \
                2 * self.left + col * 64
            self.assertEqual(int.from_bytes(record[2:4], 'little'), expected_x & 65535)
            self.assertEqual(record[4], self.top + row * 64 + 36)
            self.assertEqual(record[5] & 1, int(self.flipped))
        # Multiplications may use the reserved four-byte VERA result area.
        expected_vram[0xCA80:0xCA84] = memory.vram[0xCA80:0xCA84]
        self.engine.assert_vram_equal(memory.vram, expected_vram)
        if disabled:
            self.assertEqual(counts['interrupts'], 0)
        elif counts['conversions']:
            self.assertGreater(counts['rendering'], 0)
        return records, counts

    def publish(self, memory, records):
        self.engine.run_code(memory, '_bETerminateSpriteBuffer', bank=14, p=0x20)
        memory[self.labels['_mainLoopCounter']] = (memory[self.labels['_mainLoopCounter']] + 1) & 255
        cpu = MPU(memory=memory, pc=full.RETURN)
        cpu.p = 0x20
        self.assertGreater(interrupt(cpu, memory), 0)
        memory[0] = 14
        self.assertEqual(word(memory, self.labels['_bESpritesUpdatedBufferPointer']),
                         self.labels['_bESpritesUpdatedBuffer'])
        for index, record in enumerate(records):
            attr = bytes(memory.vram[0x1FC08 + index * 8:0x1FC10 + index * 8])
            self.assertEqual(attr, record[:5] + bytes([0]) + record[5:])
        self.assertEqual(memory.vram[0x1FC0E + len(records) * 8] & 12, 0)

    @staticmethod
    def make_pixels(width, height):
        # Both sides of each horizontal/vertical boundary carry visible
        # pixels; trailing transparency and black also cross those boundaries.
        return [[1 if y % 17 == 0 or (x == width - 1 and y % 3 == 0) else
                 0 if y % 23 == 0 else 2 + ((x // 8 + y // 7) % 12)
                 for x in range(width)] for y in range(height)]

    def test_64_and_65_rows_use_one_or_two_segments(self):
        for height in (64, 65):
            for flipped in (False, True):
                with self.subTest(height=height, mirrored=flipped):
                    memory = self.load_view(self.make_pixels(19, height), mirrored=flipped)
                    self.install_actor(memory, top=10)
                    before = word(memory, self.labels['_spriteFreeBlocks'])
                    records, counts = self.blit(memory, disabled=flipped)
                    self.assertEqual(counts['conversions'], self.pieces)
                    self.assertEqual(self.groups(memory)[1], [0] * self.pieces)
                    self.assertEqual(word(memory, self.labels['_spriteFreeBlocks']), before - self.pieces * 64)
                    self.publish(memory, records)

    def test_present_sized_grid_front_back_and_mirrored_priority(self):
        for flipped in (False, True):
            with self.subTest(mirrored=flipped):
                memory = self.load_view(self.make_pixels(51, 68), mirrored=flipped)
                self.install_actor(memory, left=11, top=98, moving=True)
                for frame in range(3):
                    self.left = 11 + frame
                    self.field(memory, self.tab, '_offsetOfXPos', self.left, 2)
                    records, counts = self.blit(memory)
                    front, back = self.groups(memory)
                    self.assertEqual(counts['conversions'], 4)
                    self.assertTrue(all(front) and all(back))
                    queued = [int.from_bytes(record[:2], 'little') << 5 for record in records]
                    self.assertEqual(queued, back if frame == 1 else front)
                    self.publish(memory, records)

    def test_full_width_third_row_and_late_cel_cross_metadata_page(self):
        memory = self.load_view(self.make_pixels(160, 129), cel_count=6)
        self.install_actor(memory, left=0, top=0, cel=5)
        records, counts = self.blit(memory)
        self.assertEqual(counts['conversions'], 15)
        self.assertEqual(self.groups(memory)[1], [0] * 15)
        self.publish(memory, records)
        self.assertEqual(word(memory, self.labels['_spriteFreeBlocks']), 2160 - 15 * 64)

    def test_sparse_large_metadata_cleanup_marks_every_piece(self):
        # 27 cels x 10 slots exceeds255 addresses; only cel26 is rendered.
        # This simultaneously crosses the Cel-header table's byte boundary.
        memory = self.load_view(self.make_pixels(160, 65), cel_count=27)
        self.install_actor(memory, left=0, top=0, cel=26)
        records, counts = self.blit(memory)
        self.assertEqual(counts['conversions'], 10)
        front, _ = self.groups(memory)
        self.publish(memory, records)
        self.engine.run_code(memory, '_bEClearMetadata', bank=14, a=full.ENTRY, p=0x20)
        memory[0] = 13
        self.assertEqual(memory[self.labels['_bDMarkForDeletionIndex']], 10)
        marked = []
        for index in range(10):
            marked.append(memory[self.labels['bDMarkedForDeletionTableLow'] + index] |
                          memory[self.labels['bDMarkedForDeletionTableMiddle'] + index] << 8 |
                          memory[self.labels['bDMarkedForDeletionTableHigh'] + index] << 16)
        self.assertEqual(set(marked), set(front))
        self.assertEqual(self.get(memory, self.metadata, '_offsetoOfLoopsVeraAddressesPointers', 2, bank=14), 0)
        # Once hardware no longer displays the retired group, collection
        # releases all pieces and restores the exact free-block count.
        memory.vram[0x1FC08:0x20000] = bytes(0x3F8)
        self.engine.run_code(memory, '_bDRunSpriteGarbageCollector', bank=13, p=0x20)
        self.assertEqual(word(memory, self.labels['_spriteFreeBlocks']), 2160)

    def test_pressure_reuse_protects_and_transfers_the_entire_four_piece_grid(self):
        memory = self.load_view(self.make_pixels(51, 68), cel_count=3, mirrored=True)
        self.install_actor(memory, left=11, top=98)
        records, _ = self.blit(memory)
        first, _ = self.groups(memory)
        self.publish(memory, records)
        self.cel = 1
        self.field(memory, self.tab, '_offsetOfCurrentCel', self.cel)
        records, _ = self.blit(memory)
        second, _ = self.groups(memory)
        self.publish(memory, records)
        self.engine.allocate(memory, 24)  # Only112 blocks remain, less than one4-piece cel.
        free = word(memory, self.labels['_spriteFreeBlocks'])
        self.assertEqual(free, 112)

        # A hardware reference to the donor's LAST piece must protect the
        # whole group, even though its first three pieces are unreferenced.
        extra_slot = 0x1FC00 + 5 * 8
        memory.vram[extra_slot:extra_slot + 2] = (first[-1] >> 5).to_bytes(2, 'little')
        memory.vram[extra_slot + 6] = 8
        self.cel = 2
        self.field(memory, self.tab, '_offsetOfCurrentCel', self.cel)
        _, counts = self.blit(memory, success=False)
        self.assertEqual(counts['conversions'], 0)
        self.assertEqual(word(memory, self.labels['_spriteFreeBlocks']), free)
        self.assertEqual(self.groups(memory)[0], [0] * 4)
        self.cel = 0
        self.assertEqual(self.groups(memory)[0], first)
        self.cel = 1
        self.assertEqual(self.groups(memory)[0], second)

        # Releasing that last reference admits one atomic ownership transfer;
        # no bitmap allocation/free is needed and the displayed cel1 is intact.
        memory.vram[extra_slot + 6] = 0
        self.cel = 2
        records, counts = self.blit(memory)
        self.assertEqual(counts['conversions'], 4)
        self.assertEqual(self.groups(memory)[0], first)
        self.assertEqual(word(memory, self.labels['_spriteFreeBlocks']), free)
        self.cel = 0
        self.assertEqual(self.groups(memory)[0], [0] * 4)
        self.cel = 1
        self.assertEqual(self.groups(memory)[0], second)
        self.cel = 2
        self.publish(memory, records)

    def test_queue_capacity_admits_a_whole_grid_or_changes_nothing(self):
        for queued_count in (32, 33):
            with self.subTest(existing_records=queued_count):
                memory = self.load_view(self.make_pixels(51, 68))
                self.install_actor(memory, top=8)
                memory[0] = 14
                start = self.labels['_bESpritesUpdatedBuffer']
                prefix = bytes([0x50, 7, 20, 0, 40, 8, 0xF0]) * queued_count
                for index, value in enumerate(prefix):
                    memory[start + index] = value
                word(memory, self.labels['_bESpritesUpdatedBufferPointer'], start + len(prefix))
                before = bytes(memory.vram)
                free = word(memory, self.labels['_spriteFreeBlocks'])
                self.engine.run_code(memory, 'pusha', bank=9, a=full.ENTRY)
                cpu, counts = self.engine.run_code(memory, '_agiBlit', bank=9, a=1,
                                                  p=0x20, interrupted=True)
                admitted = queued_count == 32
                self.assertEqual((cpu.a, cpu.sp, memory[0], cpu.p & 4), (int(admitted), 255, 9, 0))
                self.assertEqual(word(memory, self.labels['sp']), full.STACK)
                self.assertEqual(word(memory, self.labels['_pictureIrqDepth']), 0)
                memory[0] = 14
                self.assertEqual(bytes(memory[start + i] for i in range(len(prefix))), prefix)
                end = word(memory, self.labels['_bESpritesUpdatedBufferPointer'])
                self.assertEqual(end, start + len(prefix) + (28 if admitted else 0))
                if admitted:
                    self.assertEqual(counts['conversions'], 4)
                    records = self.queue(memory)
                    for record, expected in zip(records[-4:], self.expected()):
                        address = int.from_bytes(record[:2], 'little') << 5
                        self.assertEqual(memory.vram[address:address + 2048], expected)
                    self.publish(memory, records)
                else:
                    self.assertEqual(counts['conversions'], 0)
                    self.assertEqual(word(memory, self.labels['_spriteFreeBlocks']), free)
                    self.assertEqual(self.get(memory, self.metadata, '_offsetoOfLoopsVeraAddressesPointers', 2, bank=14), 0)
                    self.engine.assert_vram_equal(memory.vram, before)

    def test_show_object_irq_places_rows_and_clears_only_reserved_slots(self):
        for columns, rows in ((2, 2), (5, 3)):
            for flipped in (False, True):
                with self.subTest(columns=columns, rows=rows, mirrored=flipped):
                    memory = self.engine.load()
                    memory[0] = 17
                    count = columns * rows
                    start_x = 2 if flipped else 250  # Exercise 16-bit borrow/carry.
                    start_y = 20
                    memory[self.labels['_b11VeraSlots']] = count
                    memory[self.labels['_b11ShowObjColumns']] = columns
                    memory[self.labels['_b11ShowObjFlip']] = int(flipped)
                    word(memory, self.labels['_b11ShowObjX'], start_x)
                    memory[self.labels['_b11ShowObjY']] = start_y
                    memory[self.labels['_b11ShowObjSprAttr7']] = 0xF2
                    addresses = [0xEA00 + i * 2048 for i in range(count)]
                    for index, address in enumerate(addresses):
                        word(memory, self.labels['_b11ShowObjSpriteAddressShifted'] + index * 2, address >> 5)
                    memory.vram[0x1FC00:0x20000] = bytes([0x55]) * 1024
                    before = bytes(memory.vram)
                    memory[self.labels['sendIrqCommand']] = 8  # SHOW_OBJ
                    cpu = MPU(memory=memory, pc=full.RETURN)
                    cpu.p = 0x20
                    self.assertGreater(interrupt(cpu, memory), 0)
                    expected = bytearray(before)
                    for index, address in enumerate(addresses):
                        col, row = index % columns, index // columns
                        x = start_x + (-64 if flipped else 64) * col
                        attr = ((address >> 5).to_bytes(2, 'little') +
                                (x & 65535).to_bytes(2, 'little') +
                                bytes([start_y + row * 64, 0, 12 | int(flipped), 0xF2]))
                        expected[0x1FF80 + index * 8:0x1FF88 + index * 8] = attr
                    self.engine.assert_vram_equal(memory.vram, expected)
                    memory[self.labels['sendIrqCommand']] = 9  # CLEAR_OBJ
                    self.assertGreater(interrupt(cpu, memory), 0)
                    for index in range(16):
                        expected[0x1FF86 + index * 8] = 0
                    self.engine.assert_vram_equal(memory.vram, expected)


if __name__ == '__main__':
    unittest.main()

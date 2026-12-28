"""Execute the linked production sound preprocessor on synthetic AGI resources.

The default builds this checkout using CC65_BIN or cl65 on PATH. An optional
CX16AGI_BUILD selects an existing matching build. The real buffer refresh,
banked memcpy, trampoline and cc65 arithmetic run on the 65C02; no sound or
buffer implementation is stubbed, and no game assets are required.
"""

import hashlib
import json
import os
from pathlib import Path
import tempfile
import unittest

from py65.devices.mpu65c02 import MPU
from build_engine import build_engine


class Memory:
    """Ordinary RAM and the X16's banked $A000-$BFFF window."""
    def __init__(self):
        self.ram = bytearray(65536)
        self.banks = {}

    def bank(self, number):
        return self.banks.setdefault(number, bytearray(8192))

    def __getitem__(self, address):
        if 0xA000 <= address < 0xC000:
            return self.bank(self.ram[0])[address - 0xA000]
        return self.ram[address]

    def __setitem__(self, address, value):
        if 0xA000 <= address < 0xC000:
            self.bank(self.ram[0])[address - 0xA000] = value & 255
        else:
            self.ram[address] = value & 255


def word(memory, address, value=None):
    if value is not None:
        memory[address], memory[address + 1] = value & 255, value >> 8
    return memory[address] | memory[address + 1] << 8


ROOT = Path(__file__).resolve().parents[1]
STACK, RETURN = 0x9000, 0x7FFF
DESCRIPTOR, OFFSETS = 0x6000, 0x6100
DATA_BANK, RESOURCE = 30, 0xA200
VOLUMES = [63 - index * 4 for index in range(15)] + [0]


def synthetic_sound(counts):
    """Independent input/output pair with varying notes and silent records."""
    original = bytearray(8)
    expected = bytearray(8)
    for channel, count in enumerate((*counts, 0)):
        offset = len(original)
        original[channel * 2:channel * 2 + 2] = offset.to_bytes(2, "little")
        expected[channel * 2:channel * 2 + 2] = offset.to_bytes(2, "little")
        for index in range(count):
            duration = 1 + (index * 7 + channel * 13) % 47
            divider = 16 + (index * 17 + channel * 31) % 900
            attenuation = (index + channel * 5) % 16
            if channel == 0 and index == 100:
                duration = 7
            if channel == 1 and index == 93:
                divider, attenuation = 15, 15
            original += duration.to_bytes(2, "little")
            original += bytes([divider >> 4, 0x80 | channel << 5 | (divider & 15),
                               0x90 | channel << 5 | attenuation])
            hz = ((111860 // divider) + 1) // 2
            frequency = hz * 176026 // 65536
            expected += duration.to_bytes(2, "little")
            expected += frequency.to_bytes(2, "little") + bytes([VOLUMES[attenuation]])
        original += b"\xff\xff"
        expected += b"\xff\xff"
    return bytes(original), bytes(expected)


class SoundPrecomputeTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.temp = tempfile.TemporaryDirectory()
        cls.build = Path(os.environ["CX16AGI_BUILD"]).resolve() if "CX16AGI_BUILD" in os.environ else \
            build_engine(ROOT, Path(cls.temp.name))
        cls.labels = {line.split()[2].lstrip("."): int(line.split()[1], 16)
                      for line in (cls.build / "agi.lbl").read_text().splitlines()}
        report = cls.build / "build_report.json"
        if report.exists():
            recorded = json.loads(report.read_text())["source_sha256"]
            for name in ("sound.c", "helpers.c", "helpers.h", "memoryManager.h"):
                actual = hashlib.sha256((ROOT / "src" / name).read_bytes()).hexdigest()
                if actual != recorded.get(name, recorded.get("src/" + name)):
                    raise AssertionError(f"Stale linked build: src/{name}")

    @classmethod
    def tearDownClass(cls):
        cls.temp.cleanup()

    def convert(self, resource):
        memory = Memory()
        image = (self.build / "agi.cx16").read_bytes()
        start = int.from_bytes(image[:2], "little")
        memory.ram[start:start + len(image) - 2] = image[2:]
        for bank in range(1, 19):
            suffix = f"{bank:02X}"
            data = (self.build / f"agi.cx16.{suffix}").read_bytes()
            size = self.labels[f"__BANKRAM{suffix}_SIZE__"]
            if size:
                memory.bank(bank)[:size] = data[-size:]
        self.assertLess(self.labels["__BSS_RUN__"] + self.labels["__BSS_SIZE__"], DESCRIPTOR)
        bank = memory.bank(DATA_BANK)
        bank[:] = bytes([0xA5]) * 8192
        offset = RESOURCE - 0xA000
        self.assertLess(offset + len(resource), 8192)
        bank[offset:offset + len(resource)] = resource
        initial = bytes(bank)
        for channel in range(4):
            resource_offset = int.from_bytes(resource[channel * 2:channel * 2 + 2], "little")
            word(memory, DESCRIPTOR + channel * 2, RESOURCE + resource_offset)
            word(memory, OFFSETS + channel * 2, resource_offset)
        memory[DESCRIPTOR + 8] = DATA_BANK
        word(memory, DESCRIPTOR + 9, RESOURCE)
        memory[DESCRIPTOR + 11] = 0
        # cc65 fastcall: validChannels in A; earlier two pointers on C stack.
        word(memory, self.labels["sp"], STACK - 4)
        word(memory, STACK - 4, OFFSETS)
        word(memory, STACK - 2, DESCRIPTOR)
        memory[0], memory[1] = 11, 5
        cpu = MPU(memory=memory, pc=self.labels["_bBPrecomputeValues"])
        cpu.a, cpu.p, cpu.sp = 4, 0x24, 0xD7
        cpu.stPushWord(RETURN - 1)
        for _ in range(20_000_000):
            if cpu.pc == RETURN:
                break
            cpu.step()
        else:
            self.fail(f"Sound preprocessing did not return: bank={memory[0]:02X}, PC={cpu.pc:04X}")
        self.assertEqual(cpu.sp, 0xD7)
        self.assertEqual(word(memory, self.labels["sp"]), STACK)
        self.assertEqual((memory[0], memory[1]), (11, 5))
        self.assertEqual(bank[:offset], initial[:offset])
        self.assertEqual(bank[offset + len(resource):], initial[offset + len(resource):])
        return bytes(bank[offset:offset + len(resource)])

    def test_short_resource_converts_without_crossing_a_window(self):
        original, expected = synthetic_sound((4, 3, 2))
        self.assertEqual(self.convert(original), expected)

    def test_later_frequency_boundary_cannot_overwrite_an_earlier_duration(self):
        # The third window ends in a frequency pair. Its converted high byte
        # must go to1508; writing it to508 changes the earlier duration7 to83.
        original, expected = synthetic_sound((206, 131, 249))
        self.assertEqual(original[508:510], b"\x07\x00")
        converted = self.convert(original)
        self.assertEqual(converted[508:510], b"\x07\x00")
        self.assertEqual(converted, expected)

    def test_end_marker_peek_uses_the_current_window(self):
        # The third tone's 0xFFFF marker straddles the second window boundary
        # at1007/1008. Earlier data at508 must not be mistaken for that marker.
        original, expected = synthetic_sound((66, 66, 67))
        self.assertEqual(original[1007:1009], b"\xff\xff")
        self.assertEqual(self.convert(original), expected)


if __name__ == "__main__":
    unittest.main()

"""Run the production LOGIC message loader on a 65C02 with synthetic resources.

File I/O and resource allocation are fixture boundaries. The compiled loader,
XOR routine, banked memcpy, trampoline and cc65 runtime execute unchanged, with
the loader and message data in different RAM banks. No game assets are needed.
"""

import os
from pathlib import Path
import re
import shutil
import subprocess
import tempfile
import unittest

from py65.devices.mpu65c02 import MPU


SRC = Path(__file__).resolve().parents[1] / "src"
MESSAGE_BANK, MESSAGE_BASE = 0x31, 0xA640


def tool(name):
    return str(Path(os.environ["CC65_BIN"]) / name) if "CC65_BIN" in os.environ else shutil.which(name) or name


def run(command):
    result = subprocess.run([str(value) for value in command], text=True, capture_output=True)
    if result.returncode:
        raise AssertionError(result.stdout + result.stderr)


def procedure(assembly, name):
    start = assembly.index(".proc\t" + name + ":")
    body = assembly[start:assembly.index(".endproc", start) + len(".endproc")]
    return re.search(r'\.segment\s+"[^"]+"', body).group(0) + "\n" + body


def build(directory, loader_source=None):
    source = loader_source if loader_source is not None else SRC / "agifiles.c"
    for path, output in ((source, "agifiles.s"), (SRC / "helpers.c", "helpers.s")):
        run([tool("cc65"), "--cpu", "65c02", "-t", "cx16", "-O", "-I", SRC,
             path, "-o", directory / output])
    loader = (directory / "agifiles.s").read_text()
    helpers = (directory / "helpers.s").read_text()
    trampoline = (SRC / "helpersAsm.s").read_text().split("_trampoline:\n", 1)[1].split("\n.endif", 1)[0]
    stubs = ("_sprintf", "_b6Cbm_openForSeeking", "_b6SeekAndCheckSignature",
             "_b6SeekAndReadLogicIntoMemory", "_cbm_read", "_b6ReadFileContentsIntoBankedRam",
             "_cbm_close", "_exit")
    assembly = '''.setcpu "W65C02"
.autoimport on
.macpack longbranch
.importzp c_sp, sreg, regsave, regbank
.importzp tmp1, tmp2, tmp3, tmp4, ptr1, ptr2, ptr3, ptr4
RAM_BANK = $00
.export _b6LoadAGIFile
.segment "DATA"
_avisDurgan: .byte $41,$76,$69,$73,$20,$44,$75,$72,$67,$61,$6E
_B6_VOL: .asciiz "vol.%d"
'''
    for index, name in enumerate(stubs):
        assembly += f"{name} = ${0xF000 + index:04X}\n.export {name}\n"
    assembly += "\n".join(procedure(loader, name) for name in
                          ("_b6LoadAGIFile", "_b6GetPositionOfFirstMessage", "_b6XOrAvisDurgan"))
    assembly += "\n" + procedure(helpers, "_memCpyBanked")
    assembly += '\n.segment "CODE"\n_trampoline:\n' + trampoline
    (directory / "fixture.s").write_text(assembly)
    (directory / "fixture.cfg").write_text('''MEMORY {
 ZP: start=$20, size=$60, type=rw;
 RAM: start=$6000, size=$4000, file=%O, fill=yes;
 BANK6: start=$A000, size=$2000, file="%O.06", fill=yes;
}
SEGMENTS {
 ZEROPAGE: load=ZP, type=zp;
 CODE: load=RAM, type=rw;
 RODATA: load=RAM, type=ro;
 DATA: load=RAM, type=rw, start=$9000;
 BANKRAM06: load=BANK6, type=rw;
}
''')
    run([tool("ca65"), directory / "fixture.s", "-o", directory / "fixture.o"])
    library = Path(tool("cc65")).resolve().parent.parent / "lib/cx16.lib"
    run([tool("ld65"), "-C", directory / "fixture.cfg", "-o", directory / "fixture.bin",
         "-Ln", directory / "fixture.lbl", directory / "fixture.o", library])
    return {line.split()[2].lstrip("."): int(line.split()[1], 16)
            for line in (directory / "fixture.lbl").read_text().splitlines()}


class Memory:
    def __init__(self, directory):
        self.ram = bytearray(65536)
        data = (directory / "fixture.bin").read_bytes()
        self.ram[0x6000:0x6000 + len(data)] = data
        self.banks = {6: bytearray((directory / "fixture.bin.06").read_bytes()),
                      MESSAGE_BANK: bytearray([0xA5]) * 8192}
        self.ram[0] = 6

    def __getitem__(self, address):
        return self.banks[self.ram[0]][address - 0xA000] if 0xA000 <= address < 0xC000 else self.ram[address]

    def __setitem__(self, address, value):
        if 0xA000 <= address < 0xC000:
            self.banks[self.ram[0]][address - 0xA000] = value
        else:
            self.ram[address] = value


def word(memory, address, value=None):
    if value is not None:
        memory[address], memory[address + 1] = value & 255, value >> 8 & 255
    return memory[address] | memory[address + 1] << 8


def resource(offsets, payload):
    """Offsets are positions within plaintext; None denotes an absent ID."""
    count = len(offsets)
    table = b"".join((0 if offset is None else 2 + count * 2 + offset).to_bytes(2, "little")
                     for offset in offsets)
    encrypted = bytes(value ^ b"Avis Durgan"[index % 11] for index, value in enumerate(payload))
    # One return opcode, then message count, size, offset table and payload.
    return b"\x01\x00\x00" + bytes([count]) + (2 + len(table) + len(payload)).to_bytes(2, "little") + table + encrypted


def execute(directory, labels, raw):
    memory = Memory(directory)
    cpu = MPU(memory=memory)
    stack, info, location = 0x5000, 0x4000, 0x4100
    word(memory, labels["c_sp"], stack - 4)
    word(memory, stack - 4, location)
    word(memory, stack - 2, 0)  # LOGIC resource type.
    cpu.pc, cpu.a, cpu.x = labels["_b6LoadAGIFile"], info & 255, info >> 8
    cpu.p = 0x20
    cpu.stPushWord(0x5FFE)
    cursor = 0
    stubs = {address: name for name, address in labels.items() if 0xF000 <= address < 0xF008}
    for step in range(2_000_000):
        if cpu.pc == 0x5FFF:
            break
        stub = stubs.get(cpu.pc)
        if stub is None:
            cpu.step()
            continue
        sp, ax = word(memory, labels["c_sp"]), cpu.a | cpu.x << 8
        popped = returned = 0
        if stub == "_sprintf":
            destination = word(memory, sp + 4)
            for index, value in enumerate(b"vol.0\0"):
                memory[destination + index] = value
            popped, returned = cpu.y, 5
        elif stub == "_b6Cbm_openForSeeking":
            returned = 2
        elif stub == "_b6SeekAndCheckSignature":
            popped, returned = 2, 1
        elif stub == "_b6SeekAndReadLogicIntoMemory":
            assert ax == 0
            destination = word(memory, sp)
            code_size = int.from_bytes(raw[:2], "little")
            word(memory, destination, len(raw))
            word(memory, destination + 2, code_size)
            word(memory, destination + 4, 0xA000)
            cursor = 2 + code_size
            popped, returned = 2, 0x30
        elif stub == "_cbm_read":
            destination = word(memory, sp)
            data = raw[cursor:cursor + ax]
            assert len(data) == ax
            for index, value in enumerate(data):
                memory[destination + index] = value
            cursor += ax
            popped, returned = 3, ax
        elif stub == "_b6ReadFileContentsIntoBankedRam":
            size = word(memory, sp)
            data = raw[cursor:cursor + size]
            assert len(data) == size
            base = MESSAGE_BASE - 0xA000
            memory.banks[MESSAGE_BANK][base:base + size] = data
            cursor += size
            memory[ax] = MESSAGE_BANK
            popped, returned = 2, MESSAGE_BASE
        elif stub != "_cbm_close":
            raise AssertionError("Unexpected loader exit")
        word(memory, labels["c_sp"], sp + popped)
        cpu.a, cpu.x = returned & 255, returned >> 8
        cpu.pc = cpu.stPopWord() + 1
    else:
        raise AssertionError(f"Loader did not return: bank={memory[0]:02X}, PC={cpu.pc:04X}")
    assert cursor == len(raw)
    assert word(memory, labels["c_sp"]) == stack
    assert cpu.sp == 255 and cpu.p & 4 == 0 and memory[0] == 6
    return memory


class LogicMessageTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.temp = tempfile.TemporaryDirectory()
        cls.directory = Path(cls.temp.name)
        cls.labels = build(cls.directory)

    @classmethod
    def tearDownClass(cls):
        cls.temp.cleanup()

    def check_messages(self, offsets, payload):
        memory = execute(self.directory, self.labels, resource(offsets, payload))
        data = memory.banks[MESSAGE_BANK]
        base = MESSAGE_BASE - 0xA000
        text = base + 2 * len(offsets)
        expected = [0 if offset is None else 0xA000 + text + offset for offset in offsets]
        actual = [int.from_bytes(data[base + 2 * index:base + 2 * index + 2], "little")
                  for index in range(len(offsets))]
        self.assertEqual(actual, expected, "Message IDs must retain the resource's original offsets")
        self.assertEqual(data[text:text + len(payload)], payload)
        self.assertEqual(data[base - 1], 0xA5)
        self.assertEqual(data[text + len(payload)], 0xA5)
        return actual, data

    def test_sparse_game_id_is_not_replaced_by_next_message(self):
        offsets = [None] * 31
        offsets[11], offsets[19], offsets[20] = 0, 5, 10
        pointers, data = self.check_messages(offsets, b"XMAS\0File\0Save\0")
        start = pointers[11] - 0xA000
        self.assertEqual(data[start:start + 5], b"XMAS\0")

    def test_gaps_aliases_reversed_order_suffix_and_empty_string(self):
        self.check_messages([None, 10, 0, 6, 0, 2, 5, None], b"Alpha\0Beta\0Gamma\0")

    def test_no_messages(self):
        self.check_messages([], b"")

    def test_all_absent_at_maximum_message_count(self):
        self.check_messages([None] * 255, b"")

    def test_empty_string_has_a_pointer_and_absent_message_does_not(self):
        self.check_messages([None, 0, None, 0], b"\0")

    def test_offsets_and_xor_stream_survive_500_byte_refills(self):
        payload = b"A" * 499 + b"\0B\0" + b"C" * 500 + b"\0D\0"
        self.check_messages([None, 1003, 499, 0, 500, 501, 1002, 0, None], payload)


if __name__ == "__main__":
    unittest.main()

"""Execute AGI rassignv and its real code-window refill on a 65C02.

The fixture assembles the production opcode bodies, variable-access macros,
and codeWindow.s. Banked instruction data and banked opcode code remain in
different banks. No game assets or interpreter-opcode replacements are used.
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
CODE_BANK, CODE_ADDRESS = 0x31, 0xA0F0
VARS, RETURN = 0x0400, 0x1FFF


def tool(name):
    return str(Path(os.environ["CC65_BIN"]) / name) if "CC65_BIN" in os.environ else shutil.which(name) or name


def build(directory, commands=None):
    commands = commands if commands is not None else (SRC / "logicCommands.s").read_text()

    def macro(name):
        return re.search(r"^\.macro " + name + r"\b.*?^\.endmacro", commands,
                         re.M | re.S).group(0)

    def body(name, following):
        start = commands.index("\n" + name + ":")
        return commands[start:commands.index("\n" + following + ":", start)]

    assembly = '''.setcpu "W65C02"
.include "global.s"
.include "codeWindow.s"
.export b2Rindirect, b1Assignn, mainLoop, refreshCodeWindow
.export codeWindow, cwCurrentCode, codeWindowInvalid, _codeBank
.export _loadAndIncWinCode
'''
    for name in ("GET_VAR_OR_FLAG", "SET_VAR_OR_FLAG", "DEBUG_ASSIGN_N", "DEBUG_POST_CHECK_VAR"):
        assembly += macro(name) + "\n"
    assembly += '\n.segment "BANKRAM02"\n' + body("b2Rindirect", "b2Lindirectn")
    assembly += '\n.segment "BANKRAM01"\n' + body("b1Assignn", "b1Assignv")
    assembly += '\n.segment "CODE"\nmainLoop:\n    rts\n'
    (directory / "fixture.s").write_text(assembly)
    (directory / "fixture.cfg").write_text('''MEMORY {
 ZP: start=$20, size=$80, type=rw;
 RAM: start=$2000, size=$7000, file=%O, fill=yes;
 B1: start=$A000, size=$2000, file="%O.01", fill=yes;
 B2: start=$A000, size=$2000, file="%O.02", fill=yes;
}
SEGMENTS {
 ZEROPAGE: load=ZP, type=zp;
 CODE: load=RAM, type=rw;
 BANKRAM01: load=B1, type=rw;
 BANKRAM02: load=B2, type=rw;
}
''')
    for command in (
        [tool("ca65"), "-I", str(SRC), str(directory / "fixture.s"), "-o", str(directory / "fixture.o")],
        [tool("ld65"), "-C", str(directory / "fixture.cfg"), "-o", str(directory / "fixture.bin"),
         "-Ln", str(directory / "fixture.lbl"), str(directory / "fixture.o")],
    ):
        result = subprocess.run(command, text=True, capture_output=True)
        if result.returncode:
            raise AssertionError(result.stdout + result.stderr)
    return {line.split()[2].lstrip("."): int(line.split()[1], 16)
            for line in (directory / "fixture.lbl").read_text().splitlines()}


class Memory:
    def __init__(self, directory):
        self.ram = bytearray(65536)
        self.banks = {bank: bytearray((directory / f"fixture.bin.{bank:02X}").read_bytes())
                      for bank in (1, 2)}
        self.banks[CODE_BANK] = bytearray(8192)
        data = (directory / "fixture.bin").read_bytes()
        self.ram[0x2000:0x2000 + len(data)] = data
        self.ram[0] = 2

    def __getitem__(self, address):
        return self.banks[self.ram[0]][address - 0xA000] if 0xA000 <= address < 0xC000 else self.ram[address]

    def __setitem__(self, address, value):
        if 0xA000 <= address < 0xC000:
            self.banks[self.ram[0]][address - 0xA000] = value
        else:
            self.ram[address] = value


def word(memory, address, value=None):
    if value is not None:
        memory[address], memory[address + 1] = value & 255, value >> 8
    return memory[address] | memory[address + 1] << 8


class IndirectAssignmentTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.temp = tempfile.TemporaryDirectory()
        cls.directory = Path(cls.temp.name)
        cls.labels = build(cls.directory)

    @classmethod
    def tearDownClass(cls):
        cls.temp.cleanup()

    def execute(self, memory, name, p=0x20, command=False):
        cpu = MPU(memory=memory, pc=self.labels[name])
        cpu.p, cpu.sp = p, 0xD7
        if not command:
            cpu.stPushWord(RETURN - 1)
        stop = self.labels["mainLoop"] if command else RETURN
        for _ in range(10000):
            if cpu.pc == stop:
                break
            cpu.step()
        else:
            self.fail(f"{name} did not finish: bank={memory[0]:02X}, PC={cpu.pc:04X}")
        self.assertEqual(cpu.sp, 0xD7)
        self.assertEqual(cpu.p & 4, p & 4)
        return cpu

    def prepare(self, destination, index, initial, offset=0, following=b"\x00", p=0x20):
        memory = Memory(self.directory)
        memory.ram[VARS:VARS + 256] = initial
        # Offset is the first operand's position in the current 50-byte window.
        stream = bytes([0xCC]) * offset + bytes([destination, index]) + following
        start = CODE_ADDRESS - 0xA000
        memory.banks[CODE_BANK][start:start + len(stream)] = stream
        memory[self.labels["_codeBank"]] = CODE_BANK
        word(memory, 0xA9, CODE_ADDRESS)  # Production ZP_PTR_CODE.
        memory[self.labels["codeWindowInvalid"]] = 1
        self.execute(memory, "refreshCodeWindow", p=p)
        word(memory, self.labels["cwCurrentCode"], offset)
        return memory

    def check_assignment(self, destination, index, initial, offset=0, following=b"\x00", p=0x20):
        expected = bytearray(initial)
        expected[destination] = initial[initial[index]]
        memory = self.prepare(destination, index, initial, offset, following, p)
        original_code = bytes(memory.banks[CODE_BANK])
        self.execute(memory, "b2Rindirect", p=p, command=True)
        self.assertEqual(bytes(memory.ram[VARS:VARS + 256]), bytes(expected))
        pointer = word(memory, 0xA9) + word(memory, self.labels["cwCurrentCode"])
        self.assertEqual(pointer, CODE_ADDRESS + offset + 2, "rassignv must consume exactly two operands")
        self.assertEqual(memory[0], 2, "A code-window refill must restore the opcode bank")
        self.assertEqual(bytes(memory.banks[CODE_BANK]), original_code)
        self.assertEqual(memory[self.labels["codeWindow"] + word(memory, self.labels["cwCurrentCode"])], following[0])
        return memory

    def test_literal_destination_with_existing_nonzero_value(self):
        initial = bytearray((i * 17 + 9) & 255 for i in range(256))
        initial[51], initial[30], initial[100] = 77, 100, 50
        self.check_assignment(51, 30, initial)

    def test_high_variable_numbers_and_aliases(self):
        for destination, index, indirect, value in (
                (255, 254, 253, 81), (0, 255, 254, 82),
                (30, 30, 100, 83), (100, 30, 100, 84),
                (51, 30, 30, 30), (255, 255, 255, 255)):
            with self.subTest(destination=destination, index=index, indirect=indirect):
                initial = bytearray((i * 11 + 3) & 255 for i in range(256))
                initial[index], initial[indirect] = indirect, value
                self.check_assignment(destination, index, initial)

    def test_following_if_is_not_consumed(self):
        # A valid AGI if(equaln(v51, 0)) block, matching a glyph lookup's use.
        following = bytes([0xFF, 1, 51, 0, 0xFF, 3, 0, 3, 60, 77, 0])
        initial = bytearray(256)
        initial[0], initial[30], initial[51], initial[100] = 9, 100, 77, 50
        memory = self.check_assignment(51, 30, initial, following=following)
        self.assertEqual(memory[VARS], 9, "The following test must not become a room-changing instruction")
        position = word(memory, self.labels["cwCurrentCode"])
        self.assertEqual(bytes(memory.ram[self.labels["codeWindow"] + position:
                                          self.labels["codeWindow"] + position + len(following)]), following)

    def test_following_assignment_executes_with_its_original_operands(self):
        initial = bytearray(256)
        initial[30], initial[51], initial[100] = 100, 77, 50
        following = bytes([3, 60, 173, 0])  # assignn(v60, 173); return.
        memory = self.check_assignment(51, 30, initial, following=following)
        cpu = self.execute(memory, "_loadAndIncWinCode")
        self.assertEqual(cpu.a, 3)
        memory[0] = 1
        self.execute(memory, "b1Assignn", command=True)
        expected = bytearray(initial)
        expected[51], expected[60] = 50, 173
        self.assertEqual(memory.ram[VARS:VARS + 256], expected)
        self.assertEqual(word(memory, 0xA9) + word(memory, self.labels["cwCurrentCode"]), CODE_ADDRESS + 5)

    def test_real_refill_after_either_operand_and_interrupt_state(self):
        for offset in (46, 47, 48):
            for p in (0x20, 0x24):
                with self.subTest(offset=offset, p=p):
                    initial = bytearray((i * 13 + 5) & 255 for i in range(256))
                    initial[255], initial[254], initial[253] = 99, 253, 51
                    self.check_assignment(255, 254, initial, offset=offset,
                                          following=bytes([0xFF, 1, 255, 0, 0xFF, 0, 0]), p=p)


if __name__ == "__main__":
    unittest.main()

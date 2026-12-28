"""Neutral full-engine fixture for independent CPU integration tests.

Loads the actual linked engine and models the banked RAM window and the VERA
registers used by its arithmetic helpers. It does not install an IRQ handler,
initialize sprite allocation, inject interrupts, or replace engine routines.
Tests initialize the production subsystems they exercise explicitly.
"""

import hashlib
import json
import os
from pathlib import Path
import tempfile

from py65.devices.mpu65c02 import MPU

from build_engine import build_engine


ROOT = Path(__file__).resolve().parents[1]
STACK, RETURN, VIEW = 0x9000, 0x7FFF, 0x6200


def word(memory, address, value=None):
    if value is None:
        return memory[address] | memory[address + 1] << 8
    memory[address], memory[address + 1] = value & 255, value >> 8


class Memory:
    """Banked RAM and the VERA address/cache/multiplier operations used here."""

    def __init__(self):
        self.ram = bytearray(65536)
        self.banks = {}
        self.vram = bytearray(131072)
        self.addr = [0, 0]
        self.mode = [0, 0]
        self.prefetched = [0, 0]
        self.ctrl = 0
        self.fx = 0
        self.cache = bytearray(4)
        self.mult_control = 0
        self.accumulator = 0
        self.composer = bytearray(256)
        self.vram_writes = 0

    def bank(self, number):
        return self.banks.setdefault(number, bytearray(8192))

    def increment(self, port):
        steps = (0, 1, 2, 4, 8, 16, 32, 64, 128, 256, 512, 40, 80, 160, 320, 640)
        step = steps[self.mode[port] >> 4]
        if self.mode[port] & 8:
            step = -step
        self.addr[port] = (self.addr[port] + step) & 0x1FFFF

    def refresh(self, port):
        self.prefetched[port] = self.vram[self.addr[port]]

    def product(self):
        return int.from_bytes(self.cache[:2], "little", signed=True) * \
            int.from_bytes(self.cache[2:], "little", signed=True)

    def __getitem__(self, address):
        port = self.ctrl & 1
        if address == 0x9F20:
            return self.addr[port] & 255
        if address == 0x9F21:
            return self.addr[port] >> 8 & 255
        if address == 0x9F22:
            return self.mode[port] & 0xFE | self.addr[port] >> 16
        if address == 0x9F25:
            return self.ctrl
        if 0x9F29 <= address <= 0x9F2C:
            dcsel = self.ctrl >> 1 & 63
            if dcsel == 2 and address == 0x9F29:
                return self.fx
            if dcsel == 6:
                if address == 0x9F29:
                    self.accumulator = 0
                elif address == 0x9F2A:
                    self.accumulator += self.product()
                return 0  # Cache registers are write-only on hardware.
            return self.composer[dcsel * 4 + address - 0x9F29]
        if address in (0x9F23, 0x9F24):
            if self.fx & 0x3F:
                raise AssertionError("Unmodeled VERA FX data-read mode")
            port = address - 0x9F23
            result = self.prefetched[port]
            self.increment(port)
            self.refresh(port)
            return result
        if 0xA000 <= address < 0xC000:
            return self.bank(self.ram[0])[address - 0xA000]
        return self.ram[address]

    def __setitem__(self, address, value):
        value &= 255
        port = self.ctrl & 1
        if address == 0x9F20:
            self.addr[port] = self.addr[port] & ~255 | value
            self.refresh(port)
        elif address == 0x9F21:
            self.addr[port] = self.addr[port] & ~0xFF00 | value << 8
            self.refresh(port)
        elif address == 0x9F22:
            self.mode[port] = value & 0xFE
            self.addr[port] = self.addr[port] & 0xFFFF | (value & 1) << 16
            self.refresh(port)
        elif address == 0x9F25:
            self.ctrl = value
        elif 0x9F29 <= address <= 0x9F2C:
            dcsel = self.ctrl >> 1 & 63
            if dcsel == 2 and address == 0x9F29:
                self.fx = value
            elif dcsel == 2 and address == 0x9F2C:
                self.mult_control = value
            elif dcsel == 6:
                self.cache[address - 0x9F29] = value
            else:
                self.composer[dcsel * 4 + address - 0x9F29] = value
        elif address in (0x9F23, 0x9F24):
            port = address - 0x9F23
            target = self.addr[port]
            if self.fx:
                if self.fx != 0x40:
                    raise AssertionError("Unmodeled VERA FX data-write mode")
                cached = self.cache
                if self.mult_control & 0x10:
                    # Multiplier cache writes use accumulator +/- signed
                    # product while retaining the operand cache itself.
                    product = self.product()
                    result = self.accumulator - product if self.mult_control & 0x20 else \
                        self.accumulator + product
                    cached = (result & 0xFFFFFFFF).to_bytes(4, "little")
                target &= 0x1FFFC
                for index, byte in enumerate(cached):
                    mask = value >> (2 * index) & 3
                    old = self.vram[target + index]
                    if mask == 0:
                        self.vram[target + index] = byte
                    elif mask == 1:
                        self.vram[target + index] = old & 15 | byte & 0xF0
                    elif mask == 2:
                        self.vram[target + index] = old & 0xF0 | byte & 15
            else:
                self.vram[target] = value
            self.vram_writes += 1
            self.increment(port)
            self.refresh(port)
        elif 0xA000 <= address < 0xC000:
            self.bank(self.ram[0])[address - 0xA000] = value
        else:
            self.ram[address] = value


class LinkedEngineFixture:
    def __init__(self, build=None, root=ROOT):
        self.root = Path(root)
        self.temp = tempfile.TemporaryDirectory()
        selected = build or os.environ.get("CX16AGI_BUILD")
        self.build = Path(selected).resolve() if selected else \
            build_engine(self.root, Path(self.temp.name))
        self.labels = {line.split()[2].lstrip("."): int(line.split()[1], 16)
                       for line in (self.build / "agi.lbl").read_text().splitlines()}
        report = self.build / "build_report.json"
        if report.exists():
            recorded = json.loads(report.read_text())["source_sha256"]
            for path in (self.root / "src").iterdir():
                if path.is_file():
                    actual = hashlib.sha256(path.read_bytes()).hexdigest()
                    if actual != recorded.get(path.name, recorded.get("src/" + path.name)):
                        raise AssertionError(f"Stale linked build: src/{path.name}")

    def close(self):
        self.temp.cleanup()

    def load(self):
        memory = Memory()
        data = (self.build / "agi.cx16").read_bytes()
        start = int.from_bytes(data[:2], "little")
        memory.ram[start:start + len(data) - 2] = data[2:]
        for bank in range(1, 19):
            suffix = f"{bank:02X}"
            data = (self.build / f"agi.cx16.{suffix}").read_bytes()
            size = self.labels[f"__BANKRAM{suffix}_SIZE__"]
            if len(data) not in (size, size + 2):
                raise AssertionError(f"Unexpected bank {suffix} image size: {len(data)}")
            if size:
                memory.bank(bank)[:size] = data[-size:]
        end = self.labels["__BSS_RUN__"] + self.labels["__BSS_SIZE__"]
        if end >= 0x6000:
            raise AssertionError("Fixture scratch overlaps the linked program")
        word(memory, self.labels["sp"], STACK)
        return memory

    def run_code(self, memory, name, bank=None, a=0, x=0, p=0x24, limit=2_000_000):
        if bank is not None:
            memory[0] = bank
        cpu = MPU(memory=memory, pc=self.labels[name])
        cpu.a, cpu.x, cpu.p = a, x, p
        cpu.stPushWord(RETURN - 1)
        for _ in range(limit):
            if cpu.pc == RETURN:
                break
            if memory[cpu.pc] == 0:
                raise AssertionError(f"Unexpected BRK in {name}: bank={memory[0]:02X}, PC={cpu.pc:04X}")
            cpu.step()
        else:
            raise AssertionError(f"{name} did not return: bank={memory[0]:02X}, PC={cpu.pc:04X}")
        if cpu.sp != 255:
            raise AssertionError(f"{name} returned with hardware SP={cpu.sp}")
        return cpu, {}

    def field(self, memory, base, name, value, size=1):
        address = base + memory[self.labels[name]]
        for index in range(size):
            memory[address + index] = value >> (index * 8) & 255

    def copy_to_bank(self, memory, source, bank, destination, size):
        data = bytes(memory[source + index] for index in range(size))
        memory[0] = bank
        for index, value in enumerate(data):
            memory[destination + index] = value

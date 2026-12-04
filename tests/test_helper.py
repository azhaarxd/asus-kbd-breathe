"""Logic tests for the root helper against a simulated embedded controller.

Run with:  python3 -m unittest discover -s tests
No root and no hardware needed; nothing touches the real laptop.
"""
from importlib.machinery import SourceFileLoader
from importlib.util import module_from_spec, spec_from_loader
from pathlib import Path
import unittest

SOURCE = Path(__file__).resolve().parent.parent / "asus-kbd-breathe"
loader = SourceFileLoader("asus_kbd_breathe", str(SOURCE))
helper = module_from_spec(spec_from_loader(loader.name, loader))
loader.exec_module(helper)

MODEL = next(iter(helper.MODELS.values()))
FLAGS, PHASE, LEVEL, BIT = MODEL["flags"], MODEL["phase"], MODEL["level"], MODEL["pulse_bit"]


class FakeEC:
    """Behaves like the V3607VU firmware: the phase runs while bit 3 is set,
    and goes back to 0 once it is cleared."""

    def __init__(self, flags=0, phase=0, accept_writes=True, runs=True):
        self.mem = {FLAGS: flags, PHASE: phase, LEVEL: 1}
        self.accept_writes = accept_writes
        self.runs = runs
        self.writes = []

    def read(self, address):
        if address == PHASE:
            if self.mem[FLAGS] & BIT and self.runs:
                self.mem[PHASE] = (self.mem[PHASE] + 1) % 180
            elif not self.mem[FLAGS] & BIT and not self.mem[FLAGS]:
                self.mem[PHASE] = 0
        return self.mem[address]

    def write(self, address, value):
        self.writes.append((address, value))
        if self.accept_writes:
            self.mem[address] = value


class HelperTests(unittest.TestCase):
    def setUp(self):
        self.said = []
        helper.say = self.said.append
        helper.time.sleep = lambda seconds: None

    def test_start_then_stop(self):
        ec = FakeEC()
        helper.start(ec, MODEL)
        self.assertEqual(ec.mem[FLAGS], BIT)
        helper.stop(ec, MODEL)
        self.assertEqual(ec.mem[FLAGS], 0)
        self.assertEqual(self.said, ["Breathing on.", "Breathing off."])

    def test_start_twice_is_harmless(self):
        ec = FakeEC(flags=BIT)
        helper.start(ec, MODEL)
        self.assertEqual(ec.writes, [])

    def test_refuses_while_firmware_effect_runs(self):
        ec = FakeEC(flags=0x02)
        with self.assertRaises(helper.Failure):
            helper.start(ec, MODEL)
        self.assertEqual(ec.writes, [])

    def test_stop_keeps_other_firmware_bits(self):
        ec = FakeEC(flags=BIT | 0x02)
        helper.stop(ec, MODEL)
        self.assertEqual(ec.mem[FLAGS], 0x02)

    def test_stop_when_already_off_writes_nothing(self):
        ec = FakeEC()
        helper.stop(ec, MODEL)
        self.assertEqual(ec.writes, [])

    def test_rejected_write_is_reported(self):
        ec = FakeEC(accept_writes=False)
        with self.assertRaises(helper.Failure):
            helper.start(ec, MODEL)

    def test_effect_that_never_moves_is_rolled_back(self):
        ec = FakeEC(runs=False)
        with self.assertRaises(helper.Failure):
            helper.start(ec, MODEL)
        self.assertEqual(ec.mem[FLAGS], 0)

    def test_unknown_laptop_changes_nothing(self):
        real = helper.identity
        helper.identity = lambda: ("X515", "X515.1", "1.0")
        try:
            with self.assertRaises(helper.Failure):
                helper.supported_model()
        finally:
            helper.identity = real


if __name__ == "__main__":
    unittest.main()

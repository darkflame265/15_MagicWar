import contextlib
import io
import re
import unittest
from unittest.mock import patch

if __package__:
    from . import run_light_checks as runner
else:
    import run_light_checks as runner


class LightChecksTest(unittest.TestCase):
    def reject(self, args):
        with contextlib.redirect_stderr(io.StringIO()), self.assertRaises(SystemExit) as error:
            runner.selection(args)
        self.assertNotEqual(error.exception.code, 0)

    @patch.object(runner.run_quiet, "play_mode", return_value=False)
    def test_scope(self, _):
        for args in ([], ["--all", "owner"], ["--list", "raise"], ["../bad"],
                     ["owner", "engine6_default_route"]):
            self.reject(args)
        self.assertEqual(runner.selection(["--list"]), [])
        self.assertEqual(runner.selection(["--all"]), list(runner.LIGHT))
        self.assertEqual(runner.selection(["raise", "contact", "raise"]), ["raise", "contact"])
        self.assertEqual(runner.godot_args("owner", False)[-2:], ["--", "--require-native-owner"])

    @patch.object(runner.run_quiet, "play_mode", return_value=True)
    def test_concurrent_policy(self, _):
        self.reject(["--all"])
        self.reject(["raise", "owner"])
        self.assertEqual(runner.selection(["raise"]), ["raise"])
        self.assertEqual(runner.godot_args("raise", True), ["--script", "res://tests/engine6_local_raise_test.gd"])

    def test_strict_result(self):
        def reason(raw, code=0, isolated=True):
            match = re.search("^" + runner.CHECKS["owner"][2] + r"\s*$", raw, re.M)
            return runner.failure_reason("owner", raw, code, isolated, match)

        marker = "ENGINE6_DEFAULT_ROUTE checks=15 failures=0"
        gate = "NATIVE_OWNERSHIP_GATE maps=7 failures=0\n"
        self.assertFalse(reason(gate + marker))
        for invalid in (marker, gate, gate + marker.replace("15", "0"),
                        "SCRIPT ERROR: failed\n" + gate + marker, "FAIL unexpected\n" + gate + marker):
            self.assertTrue(reason(invalid))
        self.assertTrue(reason(gate + marker, code=1))
        self.assertTrue(reason(gate + marker, isolated=False))

    def test_registered_files(self):
        for name, _, marker in runner.CHECKS.values():
            source = runner.ROOT / "tests" / (name + ".gd")
            self.assertIn(marker.split(" ")[0], source.read_text(encoding="utf-8"))
            re.compile(marker)


if __name__ == "__main__":
    unittest.main()

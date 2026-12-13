import json
from pathlib import Path
import tempfile
import unittest

from run_engine6_gate import evidence_from_log, verify_native_ownership_log, verify_unit_fx_log, verify_compact_buffer_log


class GateEvidence(unittest.TestCase):
    def test_isolated_success(self):
        with tempfile.TemporaryDirectory() as tmp:
            root=Path(tmp)
            data=root/"performance_reports/test_user_data/run1/user"
            data.mkdir(parents=True)
            evidence=data/"engine6_depth_extension.json"
            evidence.write_text(json.dumps({"complete":True,"rendered_failed":False}))
            log=root/"test.log"
            log.write_text("ISOLATED_USER_DATA "+str(data)+"\n")
            self.assertEqual(evidence_from_log(log,root),evidence.resolve())

    def test_outside(self):
        with tempfile.TemporaryDirectory() as tmp:
            root=Path(tmp)
            log=root/"test.log"
            log.write_text("ISOLATED_USER_DATA "+str(root)+"\n")
            with self.assertRaises(ValueError):
                evidence_from_log(log,root)

    def test_incomplete(self):
        with tempfile.TemporaryDirectory() as tmp:
            root=Path(tmp)
            data=root/"performance_reports/test_user_data/run1/user"
            data.mkdir(parents=True)
            (data/"engine6_depth_extension.json").write_text('{"complete":false,"rendered_failed":false}')
            log=root/"test.log"
            log.write_text("ISOLATED_USER_DATA "+str(data)+"\n")
            with self.assertRaises(ValueError):
                evidence_from_log(log,root)

    def test_native_owner_complete(self):
        with tempfile.TemporaryDirectory() as tmp:
            log=Path(tmp)/"owner.log"
            log.write_text("NATIVE_OWNERSHIP_GATE maps=7 failures=0\n")
            verify_native_ownership_log(log)

    def test_native_owner_missing_or_incomplete(self):
        with tempfile.TemporaryDirectory() as tmp:
            log=Path(tmp)/"owner.log"
            for content in ("", "NATIVE_OWNERSHIP_GATE maps=6 failures=0", "NATIVE_OWNERSHIP_GATE maps=7 failures=1", "ENGINE6_DEFAULT_ROUTE checks=103 failures=0"):
                with self.subTest(content=content):
                    log.write_text(content+"\n")
                    with self.assertRaises(ValueError):
                        verify_native_ownership_log(log)

    def test_native_owner_error_or_duplicate(self):
        with tempfile.TemporaryDirectory() as tmp:
            log=Path(tmp)/"owner.log"
            good="NATIVE_OWNERSHIP_GATE maps=7 failures=0\n"
            for suffix in ("SCRIPT ERROR: failed\n", "FAIL hall\n", good):
                log.write_text(good+suffix)
                with self.assertRaises(ValueError):
                    verify_native_ownership_log(log)

    def test_unit_fx_rendered(self):
        with tempfile.TemporaryDirectory() as tmp:
            log=Path(tmp)/"fx.log"
            log.write_text("UNIT_FX checks=314 failures=0 rendered=true\n")
            verify_unit_fx_log(log)

    def test_unit_fx_rejects_missing_headless_incomplete_error(self):
        good="UNIT_FX checks=314 failures=0 rendered=true\n"
        with tempfile.TemporaryDirectory() as tmp:
            log=Path(tmp)/"fx.log"
            for content in ("", "UNIT_FX checks=27 failures=0 rendered=false", "UNIT_FX checks=313 failures=0 rendered=true", "UNIT_FX checks=314 failures=1 rendered=true", good+good, good+"SCRIPT ERROR: missing"):
                log.write_text(content)
                with self.assertRaises(ValueError):
                    verify_unit_fx_log(log)

    def test_compact_buffer_gate(self):
        with tempfile.TemporaryDirectory() as tmp:
            log=Path(tmp)/"buffer.log"
            good="COMPACT_BUFFER_TEST checks=437 failures=0 rendered=true"
            log.write_text(good)
            verify_compact_buffer_log(log)
            for value in ("",good.replace("437","436"),good.replace("true","false"),good.replace("failures=0","failures=1"),good+"\nFAIL pixel",good+"\n"+good):
                log.write_text(value)
                with self.assertRaises(ValueError):verify_compact_buffer_log(log)


if __name__ == "__main__":
    unittest.main()

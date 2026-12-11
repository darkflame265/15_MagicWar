import json
from pathlib import Path
import tempfile
import unittest

from run_engine6_gate import evidence_from_log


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


if __name__ == "__main__":
    unittest.main()

import tempfile
import unittest
from pathlib import Path

from audit_runtime_assets import classify


class RuntimeAssetAudit(unittest.TestCase):
    def test_literal_uid_dynamic_and_authoring(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            entries = {
                "art/a.webp": b"a",
                "art/b.webp": b"b",
                "art/b.webp.import": b'uid="uid://abc123"',
                "art/dynamic/c.webp": b"c",
                "art/old/d.webp": b"d",
                "art/unused.webp": b"e",
                "art/other/a.webp": b"f",
                "battlefield/scene.gd": b'const A="res://art/a.webp"\nconst ROOT="res://art/dynamic/"\nconst B="uid://abc123"',
                "art/bake.py": b'Image.open("d.webp")',
                "report/history.md": b'"res://art/unused.webp"',
            }
            for name, data in entries.items():
                path = root / name
                path.parent.mkdir(parents=True, exist_ok=True)
                path.write_bytes(data)
            rows = {r["path"]:r for r in classify(root, list(entries))}
            self.assertEqual(rows["art/a.webp"]["state"], "runtime_literal_or_uid")
            self.assertEqual(rows["art/b.webp"]["state"], "runtime_literal_or_uid")
            self.assertEqual(rows["art/dynamic/c.webp"]["state"], "dynamic_prefix_review")
            self.assertEqual(rows["art/old/d.webp"]["state"], "authoring_or_test_review")
            self.assertEqual(rows["art/unused.webp"]["state"], "no_static_evidence_review")
            self.assertEqual(rows["art/other/a.webp"]["state"], "no_static_evidence_review")
            self.assertEqual((root/"art/unused.webp").read_bytes(), b"e")


if __name__ == "__main__":
    unittest.main()

import hashlib
import json
import tempfile
import unittest
from pathlib import Path

import numpy as np
from PIL import Image

from cloth_audit import audit, silhouette, transition


class ClothAuditTest(unittest.TestCase):
    def setUp(self):
        self.a = np.zeros((192, 192, 4), dtype=np.uint8)
        self.a[30:60, 40:60] = [20, 25, 60, 255]
        self.mask = np.zeros((192, 192), dtype=bool)
        self.mask[40:70, 30:70] = True

    def test_transparent_rgb_is_not_motion(self):
        b = self.a.copy()
        b[0, 0, :3] = 255
        result = transition(self.a, b)
        self.assertEqual(result["visible_changed_192"], 0)
        self.assertEqual(result["dark_changed_54"], 0)
        self.assertEqual(silhouette(self.a, b, self.mask)["protected_rgba_changed"], 1)

    def test_shape_and_warm_proxy(self):
        b = self.a.copy()
        b[50:55, 30:40] = [200, 140, 40, 255]
        result = silhouette(self.a, b, self.mask)
        self.assertEqual(result["opaque_added"], 50)
        self.assertEqual(result["opaque_removed"], 0)
        self.assertEqual(result["max_outward_px"], 10)
        self.assertEqual(result["added_beyond_5px"], 25)
        self.assertEqual(result["editable_warm_pixels_delta"], 50)
        self.assertEqual(result["protected_rgba_changed"], 0)
        self.assertGreater(result["light_changed_54"], 0)

    def test_audit_provenance_and_mixed_mask_rejection(self):
        with tempfile.TemporaryDirectory() as temp:
            folders = [Path(temp) / name for name in ("one", "two")]
            for folder in folders:
                folder.mkdir()
                Image.fromarray(self.a).save(folder / "direction.png")
                Image.fromarray(self.a).save(folder / "aligned_candidate.png")
                Image.fromarray(self.mask.astype(np.uint8) * 255).resize((768, 768), Image.Resampling.NEAREST).save(folder / "edit_mask.png")
            review = {"visual_approved": True, "aligned_sha256": hashlib.sha256((folders[0] / "aligned_candidate.png").read_bytes()).hexdigest()}
            (folders[0] / "local_visual_review.json").write_text(json.dumps(review))
            review["aligned_sha256"] = "stale"
            (folders[1] / "local_visual_review.json").write_text(json.dumps(review))
            result = audit(folders)
            self.assertTrue(result["diagnostic_only"])
            self.assertEqual([r["historical_review"] for r in result["candidates"]], ["recorded_approved", "unreviewed"])
            self.assertEqual(result["pairwise"][0]["visible_changed_192"], 0)
            Image.new("L", (768, 768)).save(folders[1] / "edit_mask.png")
            with self.assertRaises(ValueError):
                audit(folders)


if __name__ == "__main__":
    unittest.main()

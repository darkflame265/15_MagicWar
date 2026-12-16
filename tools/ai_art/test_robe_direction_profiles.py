"""Verify the next six robe masks against the actual canonical atlas."""
import tempfile
import unittest
from pathlib import Path
import numpy as np
from PIL import Image

from masked_sprite import media, preserve, prepare_media, verify_media, clean_detached_fringe
from robe_direction_profiles import POLYGONS, direction_mask

ROOT = Path(__file__).resolve().parents[2]
ATLAS = ROOT / "art/units/player/archmage_gold_atlas.webp"
DIRECTIONS = ["east", "southeast", "south", "southwest", "west", "northwest", "north", "northeast"]


class RobeDirectionProfilesTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        with Image.open(ATLAS) as atlas:
            cls.atlas = atlas.convert("RGBA")

    def crop(self, direction):
        i = DIRECTIONS.index(direction)
        x, y = i % 4 * 192, i // 4 * 192
        return self.atlas.crop((x, y, x + 192, y + 192))

    def test_each_new_mask_is_bounded_and_has_real_cloth_and_expansion_room(self):
        self.assertEqual(set(POLYGONS), set(DIRECTIONS[2:]))
        for direction in POLYGONS:
            with self.subTest(direction=direction):
                original = self.crop(direction)
                guide, enlarged, mask = media(original, "robe_" + direction)
                arr = np.asarray(mask) > 0
                alpha = np.asarray(original)[:, :, 3]
                self.assertEqual(mask.tobytes(), direction_mask(direction).tobytes())
                self.assertEqual(guide.size, (768, 768))
                self.assertEqual(enlarged.size, (768, 768))
                self.assertFalse(arr[:100].any(), "upper body must stay fixed")
                self.assertFalse(arr[171:].any(), "lower foot area must stay fixed")
                self.assertFalse(arr[:, :8].any() or arr[:, 185:].any())
                self.assertTrue(1000 <= arr.sum() <= 6000)
                self.assertGreater(np.count_nonzero(arr & (alpha >= 128)), 400)
                self.assertGreater(np.count_nonzero(arr & (alpha == 0)), 100)
                self.assertEqual(set(np.unique(np.asarray(mask))), {0, 255})

    def test_exact_protected_pixels_and_media_verification(self):
        for direction in POLYGONS:
            with self.subTest(direction=direction), tempfile.TemporaryDirectory() as tmp:
                original = self.crop(direction)
                profile = "robe_" + direction
                candidate = Image.new("RGBA", original.size, (50, 70, 90, 255))
                final, stats = preserve(original, candidate, profile)
                final, _ = clean_detached_fringe(original, final, profile)
                outside = np.asarray(direction_mask(direction)) == 0
                self.assertTrue(np.array_equal(np.asarray(final)[outside], np.asarray(original)[outside]))
                self.assertEqual(stats["protected_changed"], 0)
                self.assertGreater(stats["editable_changed"], 0)
                job = Path(tmp)
                original.save(job / "direction.png")
                prepare_media(job, profile)
                verify_media(job, profile)
                Image.new("RGB", (768, 768)).save(job / "edit_mask.png")
                with self.assertRaises(ValueError):
                    verify_media(job, profile)

    def test_existing_profiles_unchanged(self):
        for direction, profile, protected in (("east", "robe", 32137), ("southeast", "robe_southeast", 33065)):
            original = self.crop(direction)
            _, _, mask = media(original, profile)
            self.assertEqual(np.count_nonzero(np.asarray(mask) == 0), protected)


if __name__ == "__main__":
    unittest.main()

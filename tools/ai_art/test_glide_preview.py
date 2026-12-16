import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch
from PIL import Image
from glide_preview import build


class GlidePreviewTest(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)
        self.jobs = []
        self.out = self.root / "preview"
        art = self.root / "art/units/player"
        art.mkdir(parents=True)
        self.original = Image.new("RGBA", (192,192))
        self.original.putpixel((90,90),(30,50,80,255))
        for i in range(1,4):
            job = self.root / f"job{i}"
            job.mkdir()
            self.jobs.append(job)
            self.original.save(job / "direction.png")
            mask = Image.new("L",(768,768))
            mask.paste(255,(400,400,480,480))
            mask.save(job / "edit_mask.png")
            still = self.original.copy()
            still.paste((20*i,70,90,255),(101,101,112,112))
            still.save(job / "refined.png")
            (job / "inspection.json").write_text('{"source":"refined.png"}')
            (job / "approval.json").write_text("{}")
            still.save(art / f"archmage_glide_east_{i:02}.webp",lossless=True,exact=True)
        self.verify = patch("glide_preview.verify_receipt")
        self.check = self.verify.start()
        self.addCleanup(self.verify.stop)

    def test_complete_lossless_preview_and_no_overwrite(self):
        result = build("east",self.jobs,self.out,self.root)
        self.assertEqual(result["duration_ms"],270)
        self.assertEqual(len(result["transitions"]),3)
        self.assertFalse(result["runtime_verified"])
        self.assertEqual(self.check.call_count,3)
        with self.assertRaises(FileExistsError):
            build("east",self.jobs,self.out,self.root)

    def test_incomplete_or_duplicate_jobs(self):
        for jobs in (self.jobs[:2], [self.jobs[0]]*3):
            with self.assertRaises(ValueError):
                build("east",jobs,self.out,self.root)
        self.assertFalse(self.out.exists())

    def test_import_mismatch(self):
        path = self.root / "art/units/player/archmage_glide_east_02.webp"
        self.original.save(path,lossless=True,exact=True)
        with self.assertRaisesRegex(ValueError,"differs"):
            build("east",self.jobs,self.out,self.root)
        self.assertFalse(self.out.exists())

    def test_game_scale_near_duplicate_rejected(self):
        # Distinct source bytes and visible 192px pixel, but below the
        # diagnostic threshold after composition/downsampling at 54px.
        still = Image.open(self.jobs[0]/"refined.png").convert("RGBA")
        still.putpixel((105,105),(21,70,90,255))
        still.save(self.jobs[2]/"refined.png")
        still.save(self.root/"art/units/player/archmage_glide_east_03.webp",lossless=True,exact=True)
        with self.assertRaisesRegex(ValueError,"Indistinguishable 54px"):
            build("east",self.jobs,self.out,self.root)
        self.assertFalse(self.out.exists())

    def test_protected_pixel_mismatch(self):
        still = Image.open(self.jobs[0]/"refined.png").convert("RGBA")
        still.putpixel((90,90),(255,0,0,255))
        still.save(self.jobs[0]/"refined.png")
        still.save(self.root/"art/units/player/archmage_glide_east_01.webp",lossless=True,exact=True)
        with self.assertRaisesRegex(ValueError,"Protected"):
            build("east",self.jobs,self.out,self.root)
        self.assertFalse(self.out.exists())


if __name__ == "__main__":
    unittest.main()

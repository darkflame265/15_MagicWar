import tempfile
import unittest
from pathlib import Path
from PIL import Image,ImageDraw
from art_job import ATLAS,CONCEPT,CHECKS,prepare,inspect,approve,verify_receipt,read_json
from import_asset import import_asset

class ArtJobTests(unittest.TestCase):
    def setUp(self):
        self.tmp=tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.root=Path(self.tmp.name)
        for rel in ("AGENTS.md","art/style_guide.md","art/units/player/animation_guide.md",
                    "art/unit_proportion_guide.md","art/environment_style_guide.md"):
            p=self.root/rel;p.parent.mkdir(parents=True,exist_ok=True);p.write_text("fixture")
        for rel,size in [(ATLAS,(768,768)),(CONCEPT,(64,64))]:
            p=self.root/rel;p.parent.mkdir(parents=True,exist_ok=True)
            im=Image.new("RGBA",size);im.putpixel((25,25),(20,40,60,255));im.save(p)
        self.target="art/units/player/motion_east.webp"

    def job(self,name="one"):
        return prepare(self.root,name,"player",self.target,"synthetic test",direction="east",frames=2)

    def candidate(self,name="test.png",mode="ok"):
        im=Image.new("RGBA",(384,192) if mode!="wrong" else (192,192))
        d=ImageDraw.Draw(im)
        d.rectangle((30,20,100,170),fill=(20,40,60,255))
        if mode!="wrong":
            d.rectangle((222,20,292 if mode=="duplicate" else 302,170),fill=(20,40,60,255))
        if mode=="edge":im.putpixel((0,20),(255,255,255,1))
        p=self.root/name;im.save(p);return p

    def test_reference_and_receipt(self):
        j=self.job()
        m=read_json(j/"manifest.json")
        self.assertEqual(len(m["references"]),4)
        with Image.open(j/"direction.png") as a, Image.open(self.root/ATLAS) as b:
            self.assertEqual(a.tobytes(),b.crop((0,0,192,192)).convert("RGBA").tobytes())
        c=self.candidate()
        self.assertTrue(inspect(self.root,j,c)["technical_pass"])
        self.assertTrue((j/"comparison.png").is_file())
        with self.assertRaises(ValueError):
            approve(self.root,j,"",{},"")
        # Synthetic attestations test plumbing only, never an artistic approval.
        receipt=approve(self.root,j,"test fixture delivery",{k:"test fixture" for k in CHECKS},"test")
        verify_receipt(self.root,receipt,c,self.target)
        import_asset(c,self.target,root=self.root)
        with self.assertRaises(ValueError):
            verify_receipt(self.root,receipt,c,"art/units/player/other.webp")
        c.write_bytes(b"changed")
        with self.assertRaises(ValueError):verify_receipt(self.root,receipt,c,self.target)

    def test_reject_technical_failures(self):
        for mode in ("wrong","duplicate","edge"):
            j=self.job(mode);c=self.candidate(mode+".png",mode)
            self.assertFalse(inspect(self.root,j,c)["technical_pass"])
            with self.assertRaises(ValueError):
                approve(self.root,j,"test",{k:"test" for k in CHECKS},"test")

    def test_changed_reference_and_guide(self):
        j=self.job()
        (j/"direction.png").write_bytes(b"changed")
        with self.assertRaises(ValueError):inspect(self.root,j,self.candidate())
        j=self.job("guide")
        (self.root/"AGENTS.md").write_text("changed")
        with self.assertRaises(ValueError):inspect(self.root,j,self.candidate())

    def test_preserve_baseline_and_require_reference(self):
        with self.assertRaises(ValueError):
            prepare(self.root,"overwrite","player",ATLAS,"test",direction="east")
        with self.assertRaises(ValueError):
            prepare(self.root,"no_ref","unit","art/units/troops/new.webp","test")
        with self.assertRaises(ValueError):
            prepare(self.root,"one_ref","environment","art/environment/new.webp","test",[ATLAS])

if __name__=="__main__":unittest.main()

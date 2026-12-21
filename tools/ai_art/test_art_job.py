import tempfile
import unittest
from pathlib import Path
from PIL import Image,ImageDraw
from art_job import ATLAS,CONCEPT,CHECKS,prepare,inspect,approve,verify_receipt,read_json,pack_references,verify_reference_sheet,export_handoff
from import_asset import import_asset
from troop_review import REFERENCES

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

    def test_troop_grid_motion_and_receipt(self):
        target='art/units/troops/fixture_atlas.webp'
        def job(name, frames=25):
            return prepare(self.root,name,'unit',target,'fixture',[CONCEPT],cell=128,frames=frames)
        for count in (12,15,21):
            with self.assertRaises(ValueError):job('bad',count)
        for rel in REFERENCES:
            path=self.root/rel
            path.parent.mkdir(parents=True,exist_ok=True)
            Image.new('RGBA',(640,640),'brown').save(path)
        source=self.root/'grid.png'
        grid=Image.new('RGBA',(640,640))
        draw=ImageDraw.Draw(grid)
        for row in range(5):
            for col in range(5):
                x,y=128*col,128*row
                draw.rectangle((x+30,y+20,x+75+col,y+85),fill='brown')
                draw.rectangle((x+42+row*3,y+85,x+66,y+110),fill='tan')
        grid.save(source)
        result=inspect(self.root,job('fixed'),source)
        self.assertTrue(any('movement' in e for e in result['errors']))
        for col in range(5):
            draw.rectangle((128*col+40,156,128*col+55,180),fill='white')
        grid.save(source)
        folder=job('walking')
        self.assertTrue(inspect(self.root,folder,source)['technical_pass'])
        visual={key:'fixture' for key in CHECKS}
        with self.assertRaises(ValueError):approve(self.root,folder,'fixture',visual,'test')
        visual['mixed_formation_and_gait']='fixture'
        receipt=approve(self.root,folder,'fixture',visual,'test')
        verify_receipt(self.root,receipt,source,target)
        (folder/'comparison.png').write_bytes(b'changed')
        with self.assertRaises(ValueError):verify_receipt(self.root,receipt,source,target)
        draw.rectangle((30,20,76,85),fill='green')
        grid.save(source)
        self.assertTrue(any('silhouette' in e for e in inspect(self.root,job('copies'),source)['errors']))
        grid.paste((0,0,0,0),(0,0,128,128))
        grid.save(source)
        self.assertFalse(inspect(self.root,job('empty'),source)['technical_pass'])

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

    def test_single_reference_sheet_exact_pixels(self):
        j=self.job("pack")
        sheet=pack_references(self.root,j)
        info=verify_reference_sheet(self.root,j)
        self.assertEqual(info["references"],4)
        self.assertTrue(info["exact_reference_pixels"])
        self.assertFalse(info["generator_acceptance_verified"])
        copy=self.root/"received.png"
        with Image.open(sheet) as im:
            im.save(copy,compress_level=0)
        self.assertTrue(verify_reference_sheet(self.root,j,copy)["exact_reference_pixels"])
        meta=read_json(j/"reference_sheet.json")
        rect=meta["entries"][0]["rect"]
        with Image.open(copy) as im:
            changed=im.convert("RGBA")
        changed.putpixel(tuple(rect[:2]),(111,222,33,255))
        changed.save(copy)
        with self.assertRaises(ValueError):verify_reference_sheet(self.root,j,copy)
        with self.assertRaises(FileExistsError):pack_references(self.root,j)

    def test_handoff_contains_only_exact_attachments(self):
        j=self.job("handoff")
        out=export_handoff(self.root,j)
        self.assertEqual(out,self.root/".design/ai_art/handoff/handoff")
        self.assertEqual([p.name for p in out.iterdir()],["reference_sheet.png"])
        self.assertEqual((out/"reference_sheet.png").read_bytes(),(j/"reference_sheet.png").read_bytes())
        self.assertEqual(export_handoff(self.root,j),out)
        focus=export_handoff(self.root,j,focus=True)
        self.assertEqual(focus.name,"handoff-focus")
        self.assertEqual([p.name for p in focus.iterdir()],["direction.png"])
        self.assertEqual((focus/"direction.png").read_bytes(),(j/"direction.png").read_bytes())

        (out/"notes.txt").write_text("user file")
        with self.assertRaises(ValueError):export_handoff(self.root,j)
        self.assertTrue((out/"notes.txt").exists())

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

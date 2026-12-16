import json
import tempfile
import unittest
from pathlib import Path
from types import SimpleNamespace
from PIL import Image, ImageDraw
import numpy as np
from art_job import prepare, ATLAS, CONCEPT, sha
from local_art import prepare_request, read_request, build_settings
from masked_sprite import media
from normalize_sprite import normalize
from robe_direction_profiles import POLYGONS


class DirectionalArtTest(unittest.TestCase):
    def setUp(self):
        temp=tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root=Path(temp.name)
        for name in ("AGENTS.md","art/style_guide.md","art/units/player/animation_guide.md"):
            p=self.root/name
            p.parent.mkdir(parents=True,exist_ok=True)
            p.write_text("fixture")
        for name,size in ((ATLAS,(768,768)),(CONCEPT,(64,64))):
            p=self.root/name
            p.parent.mkdir(parents=True,exist_ok=True)
            im=Image.new("RGBA",size)
            if name==ATLAS:
                draw=ImageDraw.Draw(im)
                for i in range(16):
                    x,y=i%4*192,i//4*192
                    draw.rectangle((x+34,y+12,x+157,y+175),fill=(35,44,81,255))
            im.save(p)

    def job(self,direction,suffix=""):
        return prepare(self.root,direction+suffix,"player",f"art/units/player/{direction}{suffix}.webp","cloth ripple",direction=direction)

    def test_six_requests_replay_and_normalize(self):
        for direction in POLYGONS:
            with self.subTest(direction=direction):
                j=self.job(direction)
                q=prepare_request(self.root,j,masked=True,cloth_strength=.75)
                self.assertEqual(q["schema"],8)
                self.assertEqual(read_request(self.root,j),q)
                self.assertIn(direction+"-facing",q["settings"]["prompt"])
                session=SimpleNamespace(get_model_schema=lambda _:{"metadata":{"main_output":["image"],"media_inputs":{"image":{"mask":True}},"capabilities":{"inpainting":True}}},get_model_availability=lambda _:{"available":True},get_default_settings=lambda _:{})
                self.assertEqual(build_settings(session,q)["denoising_strength"],.75)
                output=j/"local_output"
                output.mkdir()
                candidate=output/"raw.png"
                im=Image.new("RGBA",(768,768))
                ImageDraw.Draw(im).rectangle((136,48,631,703),fill=(50,70,99,255))
                im.save(candidate)
                (j/"local_result.json").write_text(json.dumps({"success":True,"job":q["job"],"request_sha256":sha(j/"local_request.json"),"outputs":[{"path":str(candidate),"sha256":sha(candidate)}]}))
                info=normalize(self.root,j)
                self.assertEqual(info["masked_preservation"]["profile"],"robe_"+direction)
                self.assertEqual(info["masked_preservation"]["protected_changed"],0)
                with Image.open(j/"direction.png") as original, Image.open(j/"aligned_candidate.png") as aligned:
                    mask=np.asarray(media(original,"robe_"+direction)[2])==0
                    self.assertTrue(np.array_equal(np.asarray(original)[mask],np.asarray(aligned)[mask]))

    def test_schema_downgrade_and_invalid_strength_rejected(self):
        j=self.job("north")
        q=prepare_request(self.root,j,masked=True)
        self.assertEqual(q["schema"],8)
        q["settings"]["denoising_strength"]=.5
        (j/"local_request.json").write_text(json.dumps(q))
        with self.assertRaises(ValueError):read_request(self.root,j)
        q["settings"]["denoising_strength"]=1.0
        q["schema"]=6
        (j/"local_request.json").write_text(json.dumps(q))
        with self.assertRaises(ValueError):read_request(self.root,j)
        with self.assertRaises(ValueError):prepare_request(self.root,self.job("north","bad"),upper=True)


if __name__=="__main__":unittest.main()

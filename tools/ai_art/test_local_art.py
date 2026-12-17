import tempfile
import unittest
from pathlib import Path
from types import SimpleNamespace
from art_job import prepare,ATLAS,CONCEPT
from local_art import MODEL,status,prepare_request,read_request,build_settings
from PIL import Image

class LocalArtTests(unittest.TestCase):
    def setUp(self):
        t=tempfile.TemporaryDirectory();self.addCleanup(t.cleanup);self.root=Path(t.name)
        for name in ("AGENTS.md","art/style_guide.md","art/units/player/animation_guide.md"):
            p=self.root/name;p.parent.mkdir(parents=True,exist_ok=True);p.write_text("fixture")
        for name,size in [(ATLAS,(768,768)),(CONCEPT,(64,64))]:
            p=self.root/name;p.parent.mkdir(parents=True,exist_ok=True);Image.new("RGBA",size).save(p)
        self.job=prepare(self.root,"local_test","player","art/units/player/test_motion.webp","test pose",direction="east")

    def test_exact_references_and_replay(self):
        request=prepare_request(self.root,self.job,123)
        self.assertEqual(read_request(self.root,self.job),request)
        self.assertEqual(request["settings"]["image_refs"],[str(self.job/"direction.png"),str(self.job/"reference_00.png")])
        self.assertEqual(request["settings"]["seed"],123)
        (self.job/"direction.png").write_bytes(b"changed")
        with self.assertRaises(ValueError):read_request(self.root,self.job)

    def test_focused_reference(self):
        q=prepare_request(self.root,self.job,1731,focus=True)
        self.assertEqual([r["file"] for r in q["inputs"]],["direction.png"])
        self.assertEqual(read_request(self.root,self.job),q)
        session=SimpleNamespace(get_model_schema=lambda _:{"metadata":{"main_output":["image"],"media_inputs":{"image":{"reference":True,"multiple_references":False}}}},
            get_model_availability=lambda _:{"available":True},get_default_settings=lambda _:{})
        self.assertEqual(build_settings(session,q)["image_refs"],[str(self.job/"direction.png")])

    def test_masked_request(self):
        q=prepare_request(self.root,self.job,masked=True)
        self.assertEqual(read_request(self.root,self.job),q)
        self.assertEqual(q["settings"]["image_mode"],2)
        self.assertNotIn("image_refs",q["settings"])
        session=SimpleNamespace(get_model_schema=lambda _:{"metadata":{"main_output":["image"],"media_inputs":{"image":{"mask":True}},"capabilities":{"inpainting":True}}},
            get_model_availability=lambda _:{"available":True},get_default_settings=lambda _:{})
        self.assertEqual(build_settings(session,q)["image_mask"],str(self.job/"edit_mask.png"))
        (self.job/"edit_mask.png").write_bytes(b"changed")
        with self.assertRaises(ValueError):read_request(self.root,self.job)

    def test_upper_pose_request(self):
        q=prepare_request(self.root,self.job,upper=True)
        self.assertEqual(q["schema"],3)
        self.assertEqual(read_request(self.root,self.job),q)
        from masked_sprite import media
        with Image.open(self.job/"direction.png") as original:
            _,_,mask=media(original,"upper")
        self.assertEqual(mask.getpixel((90,30)),255)
        self.assertEqual(mask.getpixel((90,170)),0)
        # Cannot substitute a different profile while retaining the same inputs.
        import json
        q["schema"]=2
        (self.job/"local_request.json").write_text(json.dumps(q))
        with self.assertRaises(ValueError):read_request(self.root,self.job)

    def test_layout_conditioning(self):
        q=prepare_request(self.root,self.job,layout=True)
        self.assertEqual(q["schema"],4)
        self.assertEqual(read_request(self.root,self.job),q)
        self.assertEqual([r["file"] for r in q["inputs"]],["direction.png","pose_layout.png"])
        (self.job/"pose_layout.png").write_bytes(b"changed")
        with self.assertRaises((ValueError,OSError)):read_request(self.root,self.job)

    def test_effort_profile_preserves_face(self):
        q=prepare_request(self.root,self.job,effort=True)
        self.assertEqual(q["schema"],5)
        self.assertEqual(q["settings"]["denoising_strength"],0.75)
        self.assertEqual(read_request(self.root,self.job),q)
        from masked_sprite import media
        with Image.open(self.job/"direction.png") as original:
            _,_,mask=media(original,"effort")
        self.assertEqual(mask.getpixel((125,65)),0)
        self.assertEqual(mask.getpixel((80,40)),255)
        self.assertEqual(mask.getpixel((95,175)),0)
        import json
        q["settings"]["denoising_strength"]=0.5
        (self.job/"local_request.json").write_text(json.dumps(q))
        with self.assertRaises(ValueError):read_request(self.root,self.job)

    def test_cast_reference_uses_original_same_direction(self):
        q=prepare_request(self.root,self.job,cast_reference=True)
        self.assertEqual([r["file"] for r in q["inputs"]],["direction.png","casting.png"])
        self.assertEqual(read_request(self.root,self.job),q)
        (self.job/"casting.png").write_bytes(b"changed")
        with self.assertRaises(ValueError):read_request(self.root,self.job)

    def test_southeast_robe_profile(self):
        j=prepare(self.root,"se_test","player","art/units/player/se.webp","cloth movement",direction="southeast")
        q=prepare_request(self.root,j,masked=True)
        self.assertEqual(q["schema"],6)
        self.assertEqual(read_request(self.root,j),q)
        from masked_sprite import media
        with Image.open(j/"direction.png") as im:
            _,_,m=media(im,"robe_southeast")
        for xy in ((90,40),(88,120),(120,140),(92,170)):
            self.assertEqual(m.getpixel(xy),0)
        self.assertEqual(m.getpixel((45,140)),255)
        import json
        q["schema"]=2
        (j/"local_request.json").write_text(json.dumps(q))
        with self.assertRaises(ValueError):read_request(self.root,j)

    def test_environment_reference_binding(self):
        import json
        (self.root/"art/environment_style_guide.md").write_text("fixture")
        refs=["art/environment/test/a.webp","art/environment/test/b.webp"]
        for n in refs:
            p=self.root/n;p.parent.mkdir(parents=True,exist_ok=True);Image.new("RGB",(64,64)).save(p)
        j=prepare(self.root,"env_test","environment","art/environment/test/floor.webp","opaque stone",refs,cell=1024,opaque=True)
        q=prepare_request(self.root,j,1817)
        self.assertEqual(q["schema"],9)
        self.assertEqual(read_request(self.root,j),q)
        self.assertEqual(q["settings"]["image_refs"],[str(j/"reference_02.png"),str(j/"reference_03.png")])
        self.assertEqual(q["settings"]["resolution"],"1024x1024")
        session=SimpleNamespace(get_model_schema=lambda _:{"metadata":{"main_output":["image"],"media_inputs":{"image":{"reference":True,"multiple_references":True}}}},get_model_availability=lambda _:{"available":True},get_default_settings=lambda _:{})
        self.assertEqual(build_settings(session,q)["image_refs"],q["settings"]["image_refs"])
        session.get_model_schema=lambda _:{"metadata":{"main_output":["image"],"media_inputs":{"image":{"reference":True,"multiple_references":False}}}}
        with self.assertRaises(ValueError):build_settings(session,q)
        with self.assertRaises(ValueError):prepare_request(self.root,j,masked=True)
        q["settings"]["image_refs"].reverse()
        (j/"local_request.json").write_text(json.dumps(q))
        with self.assertRaises(ValueError):read_request(self.root,j)
        q["settings"]["image_refs"].reverse()
        (j/"local_request.json").write_text(json.dumps(q))
        (j/"reference_02.png").write_bytes(b"changed")
        with self.assertRaises(ValueError):read_request(self.root,j)

    def test_environment_crop_binding(self):
        (self.root/"art/environment_style_guide.md").write_text("fixture")
        refs=["art/environment/test/a.webp","art/environment/test/b.webp"]
        for n in refs:
            p=self.root/n;p.parent.mkdir(parents=True,exist_ok=True);Image.new("RGB",(128,128),(32,45,55)).save(p)
        j=prepare(self.root,"env_crop","environment","art/environment/test/floor.webp","stone",refs,cell=1024,opaque=True)
        q=prepare_request(self.root,j,1817,environment_crops=[(10,20,64),(30,40,64)])
        self.assertEqual(read_request(self.root,j),q)
        self.assertEqual(q["settings"]["image_refs"],[str(j/"environment_crop_00.png"),str(j/"environment_crop_01.png")])
        Image.new("RGBA",(64,64)).save(j/"environment_crop_00.png")
        with self.assertRaises(ValueError):read_request(self.root,j)

    def test_missing_install_no_generation(self):
        self.assertFalse(status(self.root/"absent")["ready_for_runtime_probe"])

    def test_reduced_southeast_cloth_strength(self):
        import json
        j=prepare(self.root,"se_reduced","player","art/units/player/se.webp","cloth motion",direction="southeast")
        q=prepare_request(self.root,j,masked=True,cloth_strength=0.75)
        self.assertEqual(q["schema"],7)
        self.assertEqual(q["settings"]["denoising_strength"],0.75)
        self.assertEqual(read_request(self.root,j),q)
        q["settings"]["denoising_strength"]=1.0
        (j/"local_request.json").write_text(json.dumps(q))
        with self.assertRaises(ValueError):read_request(self.root,j)
        with self.assertRaises(ValueError):prepare_request(self.root,self.job,masked=True,cloth_strength=0.75)

    def test_api_settings_fail_closed(self):
        q=prepare_request(self.root,self.job)
        session=SimpleNamespace(get_model_schema=lambda _:{"metadata":{"main_output":["image"],"media_inputs":{"image":{"reference":True,"multiple_references":True}}}},
            get_model_availability=lambda _:{"available":True},get_default_settings=lambda _:{"model_type":MODEL,"other_default":7})
        self.assertEqual(build_settings(session,q)["other_default"],7)
        self.assertEqual(build_settings(session,q)["image_refs"],q["settings"]["image_refs"])
        session.get_model_availability=lambda _:{"available":False}
        with self.assertRaises(ValueError):build_settings(session,q)
        session.get_model_availability=lambda _:{"available":True}
        session.get_model_schema=lambda _:{"metadata":{"main_output":["video"]}}
        with self.assertRaises(ValueError):build_settings(session,q)
        session.get_model_schema=lambda _:{"metadata":{"main_output":["image"],"media_inputs":{"image":{"reference":True,"multiple_references":False}}}}
        with self.assertRaises(ValueError):build_settings(session,q)

if __name__=="__main__":unittest.main()

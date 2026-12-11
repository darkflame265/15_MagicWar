from pathlib import Path
import sys,struct,tempfile,unittest
sys.path.insert(0,"tools")
from audit_project_storage import pck_entries,pack_summary,cache_candidates,archive_generated
def make_pack(path,entries):
    content=b"abc"
    base=112
    directory=base+len(content)
    header=struct.pack("<4sIIIIIQQ",b"GDPC",4,4,7,2,2,base,directory)
    table=struct.pack("<I",len(entries))
    for name in entries:
        raw=name.encode("utf-8")+b"\0"
        raw+=b"\0"*((-len(raw))%4)
        table+=struct.pack("<I",len(raw))+raw+struct.pack("<QQ16sI",0,len(content),bytes(16),0)
    path.write_bytes(header.ljust(base,b"\0")+content+table)
class StorageAudit(unittest.TestCase):
    def test_pck(self):
        with tempfile.TemporaryDirectory() as t:
            p=Path(t)/"test.pck"
            make_pack(p,["project.binary","performance_reports/a.png.import",".godot/imported/a.png-"+"a"*32+".ctex"])
            self.assertEqual(len(pck_entries(p)),3)
            self.assertEqual(pack_summary(p)["excluded_entries"],2)
    def test_exact_exclusion_does_not_match_same_basename(self):
        with tempfile.TemporaryDirectory() as t:
            root=Path(t)
            old="art/environment/village_a/village_ground.webp"
            live="art/environment/base_camp/village_ground.webp"
            old_blob=".godot/imported/village_ground.webp-"+"a"*32+".ctex"
            live_blob=".godot/imported/village_ground.webp-"+"b"*32+".ctex"
            meta=root/(old+".import")
            meta.parent.mkdir(parents=True)
            meta.write_text(f'path="res://{old_blob}"')
            p=root/"test.pck"
            make_pack(p,[old+".import",old_blob,live+".import",live_blob])
            result=pack_summary(p,root)
            self.assertEqual(result["excluded_entries"],2)
            self.assertEqual(set(result["excluded_examples"]),{old+".import",old_blob})
            make_pack(p,[live+".import",live_blob])
            self.assertEqual(pack_summary(p,root)["excluded_entries"],0)
    def test_developer_resource_exclusion(self):
        with tempfile.TemporaryDirectory() as t:
            p=Path(t)/"test.pck"
            keep="battlefield/diagnostics/legacy_profile_catalog.gdc"
            denied=["tools/benchmarks/legion_render_benchmark.gdc",
                    "tools/benchmarks/legion_sprite_atlas.gdshader",
                    "art/units/troops/bake_miniature_atlas.gdc",
                    "art/units/troops/bake_miniature_atlas.gd.remap"]
            make_pack(p,[keep,*denied])
            result=pack_summary(p)
            self.assertEqual(result["excluded_entries"],4)
            self.assertEqual(set(result["excluded_examples"]),set(denied))
    def test_invalid_pck(self):
        with tempfile.TemporaryDirectory() as t:
            p=Path(t)/"test.pck"
            p.write_bytes(b"bad")
            with self.assertRaises((ValueError,struct.error)):
                pck_entries(p)
    def test_protected_cache(self):
        with tempfile.TemporaryDirectory() as t:
            root=Path(t)
            for folder in ["performance_reports","art",".godot/imported"]:
                (root/folder).mkdir(parents=True)
            (root/"performance_reports/.gdignore").touch()
            for name in ["a","b"]:
                (root/f".godot/imported/{name}.ctex").write_bytes(b"cache")
                (root/f".godot/imported/{name}.md5").write_bytes(b"hash")
                (root/f"performance_reports/{name}.png.import").write_text(f'path="res://.godot/imported/{name}.ctex"')
            (root/"art/b.png.import").write_text('path="res://.godot/imported/b.ctex"')
            self.assertEqual({p.name for p in cache_candidates(root)},{"a.ctex","a.md5"})
    def test_archive(self):
        with tempfile.TemporaryDirectory() as t:
            parent=Path(t);root=parent/"project";root.mkdir()
            p=root/"performance_reports/test_user_data";p.mkdir(parents=True)
            (p/"evidence.json").write_text("evidence")
            with self.assertRaises(ValueError):
                archive_generated(root,parent/"bad",{"performance_reports/test_user_data/evidence.json"})
            target=parent/"archive"
            rows=archive_generated(root,target,set())
            self.assertEqual(len(rows),1)
            self.assertFalse(p.exists())
            self.assertEqual((target/"performance_reports/test_user_data/evidence.json").read_text(),"evidence")
            self.assertTrue((target/"restore_manifest.json").exists())
if __name__=="__main__":unittest.main()

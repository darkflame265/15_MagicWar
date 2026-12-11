import tempfile
import unittest
from pathlib import Path

from audit_resource_dependencies import inventory, export_conflicts


class DependencyAudit(unittest.TestCase):
    def test_transitive_class_uid_prefix_and_tool(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            files = {
                "project.godot": 'run/main_scene="res://level.tscn"\n',
                "level.tscn": '[gd_scene]\n[ext_resource path="res://game/main.gd"]',
                "game/main.gd": 'extends Node\nvar x: Helper\nconst ART="res://art/dynamic/"\nconst TEX="uid://abc123"',
                "game/helper.gd": 'class_name Helper\nextends RefCounted\nconst S=preload("res://game/shared.gd")',
                "game/shared.gd": "extends RefCounted",
                "art/uid.webp": "texture",
                "art/uid.webp.import": 'uid="uid://abc123"',
                "art/dynamic/a.webp": "texture",
                "art/unused.webp": "texture",
                "tools/benchmarks/probe.gd": 'extends SceneTree\nconst S=preload("res://game/shared.gd")',
                "tests/test.gd": 'extends SceneTree\nconst A=preload("res://test_only.gd")',
                "test_only.gd": "extends RefCounted",
                "native/solver.gdextension": '[libraries]\nwindows="res://native/solver.dll"',
                "native/solver.dll": "binary",
                "report/history.json": '{"path":"res://art/unused.webp"}',
            }
            for name, data in files.items():
                p = root / name
                p.parent.mkdir(parents=True, exist_ok=True)
                p.write_text(data, encoding="utf-8")
            data = inventory(root, list(files))
            rows = {r["path"]:r for r in data["rows"]}
            for path in ["game/helper.gd","game/shared.gd","art/uid.webp","art/dynamic/a.webp","native/solver.dll"]:
                self.assertEqual(rows[path]["state"], "project_static_closure")
            self.assertEqual(rows["game/shared.gd"]["runtime_chain"],
                ["project.godot","level.tscn","game/main.gd","game/helper.gd","game/shared.gd"])
            self.assertEqual(rows["tools/benchmarks/probe.gd"]["state"], "test_or_tool_closure")
            self.assertEqual(rows["test_only.gd"]["state"], "test_or_tool_closure")
            self.assertEqual(rows["art/unused.webp"]["state"], "unresolved_review")
            self.assertEqual(export_conflicts(data,'exclude_filter="tools/benchmarks/*,game/shared.gd"'),["game/shared.gd"])
            self.assertEqual(export_conflicts(data,'exclude_filter="tools/benchmarks/*"'),[])
            with self.assertRaises(ValueError):
                export_conflicts(data,"no preset")


if __name__ == "__main__":
    unittest.main()

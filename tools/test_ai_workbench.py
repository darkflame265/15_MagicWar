import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch
from ai_workbench import plan,matched_accel,matched_render,check_accel,extract_tar_stream,diagnose,write_json,load_json
import tarfile
import io

def row(trace=None):
    trace=trace if trace is not None else [[1]]
    return {"label":"hall","ticks":len(trace),"trace":trace,"trace_sha256":"abc","start_state":[0],"shots":0,"elapsed_usec":100,"native_build":"a"}

class WorkbenchTests(unittest.TestCase):
    def test_native_impact(self):
        p=plan(["native/independent_battle_host.hpp"])
        self.assertTrue(p["native_build_required"] and p["full_gate_recommended"] and p["rendered_review_recommended"])
        self.assertIn("owner",p["quick_cases"])
    def test_tool_only_not_game_build(self):
        self.assertFalse(plan(["tools/ai_workbench.py"])["native_build_required"])
    def test_unknown_conservative(self):
        self.assertTrue(plan(["unknown.xyz"])["full_gate_recommended"])
    def test_exact_trace_required(self):
        a={"rows":[row()]};b={"rows":[row([[2]])]}
        p=matched_accel([("A",a),("B",b)])[0]
        self.assertFalse(p["matched"]);self.assertIsNone(p["simulation_change_percent"])
    def test_matched_trace(self):
        a={"rows":[row()]};b={"rows":[row()]}
        b["rows"][0]["elapsed_usec"]=80
        self.assertEqual(matched_accel([("A",a),("B",b)])[0]["simulation_change_percent"],-20)
    def test_incomplete_accel(self):
        d={"complete":True,"rendered":False,"tick_hz":60,"rows":[row()],"native_build":"a"}
        self.assertEqual(check_accel(d,"hall",1),d)
        with self.assertRaises(ValueError):check_accel(d,"all",1)
        with self.assertRaises(ValueError):check_accel(d,"hall",2)
    def test_archive_traversal(self):
        with tempfile.TemporaryDirectory() as t:
            p=Path(t);target=p/"isolated";target.mkdir()
            buf=io.BytesIO()
            with tarfile.open(fileobj=buf,mode="w") as f:
                member=tarfile.TarInfo("../outside");member.size=3
                f.addfile(member,io.BytesIO(b"bad"))
            buf.seek(0)
            with self.assertRaises(ValueError):extract_tar_stream(buf,target)
            self.assertFalse((p/"outside").exists())
    def test_archive_link_rejected(self):
        with tempfile.TemporaryDirectory() as t:
            buf=io.BytesIO()
            with tarfile.open(fileobj=buf,mode="w") as f:
                member=tarfile.TarInfo("link");member.type=tarfile.SYMTYPE;member.linkname="../outside";f.addfile(member)
            buf.seek(0)
            with self.assertRaises(ValueError):extract_tar_stream(buf,Path(t))
    def test_stream_archive(self):
        from ai_workbench import stream_archive,git,ROOT
        with tempfile.TemporaryDirectory(dir=ROOT/"performance_reports") as t:
            target=Path(t)
            result=stream_archive("HEAD",["project.godot","arena.tscn"],target)
            self.assertEqual(result["files"],2)
            self.assertFalse(result["archive_on_disk"])
            self.assertEqual((target/"project.godot").read_bytes(),git("show","HEAD:project.godot",binary=True))
    def test_json_write(self):
        with tempfile.TemporaryDirectory() as t:
            p=Path(t)/"result.json";write_json(p,{"success":True});self.assertEqual(load_json(p),{"success":True})
    def test_evidence_not_causal(self):
        from ai_workbench import ROOT
        with tempfile.TemporaryDirectory(dir=ROOT/"performance_reports") as t:
            p=Path(t)/"sample.json"
            write_json(p,{"rows":[{"label":"hall","metrics":{"frame_interval":{"mean_ms":2,"p99_ms":3},"physics_total":{"mean_ms":.2},"render_server_cpu":{"mean_ms":.8}}}]})
            d=diagnose(p)
            self.assertEqual(d["rows"][0]["largest_measured_scope"],"render_server_cpu")
            self.assertEqual(d["rows"][0]["mean_fps"],500)
    def test_live_with_empty_rows(self):
        from ai_workbench import ROOT
        with tempfile.TemporaryDirectory(dir=ROOT/"performance_reports") as t:
            p=Path(t)/"live.json"
            write_json(p,{"rows":[],"live":[{"label":"hall","frame":{"mean_ms":1.5,"p99_ms":3}}]})
            self.assertEqual(diagnose(p)["rows"][0]["stage"],"hall")
    def test_render_missing_telemetry(self):
        r={"label":"hall","frame":{"mean_ms":1,"p99_ms":2},"gpu_samples":[]}
        d={"rows":[r],"renderer":"gl","machine":"pc","cap":0,"vsync":0,"profile_schema":"v5","telemetry_error":None}
        with patch("run_engine6_fixed_trace.same_trace",return_value=True):
            out=matched_render([("A",d),("B",d)])[0]
        self.assertEqual(out["decision"],"inconclusive")
    def test_render_regression(self):
        a={"label":"hall","frame":{"mean_ms":1,"p99_ms":2},"gpu_samples":[{}]}
        b={"label":"hall","frame":{"mean_ms":1.08,"p99_ms":2},"gpu_samples":[{}]}
        d={"rows":[a],"renderer":"gl","machine":"pc","cap":0,"vsync":0,"profile_schema":"v5","telemetry_error":None}
        e={**d,"rows":[b]}
        with patch("run_engine6_fixed_trace.same_trace",return_value=True):
            out=matched_render([("A",d),("B",e)])[0]
        self.assertEqual(out["decision"],"regression")

if __name__=="__main__":unittest.main()

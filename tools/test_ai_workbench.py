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
    def test_resident_admission(self):
        from ai_workbench import resident_admitted
        self.assertTrue(resident_admitted(True,True,960,0,960,True))
        self.assertFalse(resident_admitted(True,True,960,1,960,True))
        self.assertFalse(resident_admitted(True,True,959,0,960,True))
        self.assertFalse(resident_admitted(True,False,960,0,960,True))
        self.assertFalse(resident_admitted(False,True,960,0,960,True))
        self.assertTrue(resident_admitted(False,False,0,0,960,False))
        self.assertFalse(resident_admitted(True,True,960,0,960,False))

    def test_concurrent_workbench_guard(self):
        from argparse import Namespace
        from ai_workbench import play_guard
        with patch("ai_workbench.play_mode",return_value=True):
            play_guard(Namespace(cmd="status"))
            play_guard(Namespace(cmd="engine7-check"))
            play_guard(Namespace(cmd="simulate",stage="hall",ticks=120,repeat=False))
            for opt in [Namespace(cmd="dense"),Namespace(cmd="engine7-gpu"),Namespace(cmd="build"),Namespace(cmd="finalize"),
                        Namespace(cmd="simulate",stage="all",ticks=60,repeat=False),
                        Namespace(cmd="simulate",stage="hall",ticks=121,repeat=False)]:
                with self.assertRaises(ValueError):play_guard(opt)
    def test_quiet_runner_policy(self):
        from run_quiet import concurrent_guard,godot_command
        a=["--script","res://tests/engine6_ai_accelerated.gd","--","--stage=hall","--ticks=60"]
        concurrent_guard("godot",a,False,True)
        concurrent_guard("godot",["--script","res://tests/engine7_packet_test.gd"],False,True)
        with self.assertRaises(ValueError):concurrent_guard("godot",["--script","res://tests/engine7_body_gpu_probe.gd"],False,True)
        for mode,args,gui,low in [("godot",a,True,False),("build",[],False,True),("godot",a[:-1]+["--ticks=600"],False,True),
                                  ("godot",["--script","res://tests/engine6_bounded_gpu_scale.gd"],False,True)]:
            with self.assertRaises(ValueError):concurrent_guard(mode,args,gui,low)
        for args in (["--check-only","--script","res://tests/../project.gd"],["--display-driver","windows",*a],["--script","res://tests/engine6_health_style_test.gd","--","--stress"]):
            with self.assertRaises(ValueError):concurrent_guard("godot",args,False,True)
        for gui in (False,True):
            cmd=godot_command("godot",[],gui)
            self.assertEqual(cmd[cmd.index("--audio-driver")+1],"Dummy")
            self.assertEqual("--headless" in cmd,not gui)
        with self.assertRaises(ValueError):godot_command("godot",["--audio-driver=wasapi"],True)
    def test_work_compare_replay_and_integrity(self):
        from ai_work_evidence import COUNTERS,SAMPLES,compare,package,unpack,reuse,state_at
        from copy import deepcopy
        row={"label":"hall","ticks":60,"native_build":"a","start_state":[0]*15,
             "trace":[[i]*15 for i in range(60)],"shots":1,"peak_bullets":1,
             "work":{"schema":1,"present_fraction":.5,"gpu_rendered":False,"gpu_info":False,"view":[0,0,100,100],
                     "counters":{k:(60 if k=="render_frames" else 1) for k in COUNTERS},
                     "samples":{k:1 for k in SAMPLES}}}
        data={"schema":1,"complete":True,"rendered":False,"tick_hz":60,"durable_hp":True,"native_build":"a","rows":[row],"checks":100}
        packed=package(data,{"id":"a"})
        self.assertEqual(unpack(packed),data)
        self.assertEqual(state_at(packed,4)["state"]["native_checksum"],3)
        with self.assertRaises(ValueError):state_at(packed,61)
        self.assertFalse(reuse(packed,{"id":"a"})["fresh_execution"])
        with self.assertRaises(ValueError):reuse(packed,{"id":"b"})
        new=deepcopy(data);new["rows"][0]["work"]["counters"]["render_draw_commands"]=0
        with self.assertRaises(ValueError):compare(data,new)
        new["rows"][0]["work"]["counters"]["render_draw_commands"]=2
        result=compare(data,new)
        self.assertTrue(result["matched"])
        self.assertFalse(result["work_equal"])
        self.assertEqual(result["metrics"]["render_draw_commands"]["delta"],1)
        new["rows"][0]["trace"][3][0]=99
        result=compare(data,new)
        self.assertEqual(result["first_difference"],4)
        self.assertEqual(result["metrics"],{})
        bad=deepcopy(packed);bad["data"]["rows"][0]["trace"][0][0]=9
        with self.assertRaises(ValueError):unpack(bad)
    def test_work_concurrent_limit(self):
        from argparse import Namespace
        from ai_workbench import play_guard
        with patch("ai_workbench.play_mode",return_value=True):
            play_guard(Namespace(cmd="work",ticks=60))
            play_guard(Namespace(cmd="work-replay"))
            with self.assertRaises(ValueError):play_guard(Namespace(cmd="work",ticks=121))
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
    def test_historical_dense_never_certifies_unmatched(self):
        from ai_workbench import historical_dense_summary
        from copy import deepcopy
        keys=("frame_interval","physics_total","battle_ai_total","engine6_present","process_cpu","render_server_cpu","render_server_gpu","world_draw_cpu")
        a={"units":1000,"active":True,"batch":True,"raised":True,"raise_complete":True,"min_presented":1000,"max_culled":0,"physics_ticks":420,"shots":24,"engine6":{"legacy_ai_ticks":0},"metadata":{"window":"(1920, 1080)"},"start_checksum":"old","metrics":{k:{"mean_ms":1.0} for k in keys}}
        b=deepcopy(a)
        b["metadata"]["window"]="(2560, 1440)"
        b["start_checksum"]="new"
        b["metrics"]["engine6_present"]["mean_ms"]=7.0
        d=historical_dense_summary({"scale":[a],"failed":False},[b])
        self.assertFalse(d["matched_ab"] or d["causal_regression_certified"])
        self.assertEqual(d["largest_scope_increase"],"engine6_present")
        self.assertEqual(d["scopes"]["engine6_present"]["ratio"],7.0)
        self.assertIn("window",d["settings_differences"])
        self.assertIn("start_checksum",d["workload_differences"])
        b["max_culled"]=1
        with self.assertRaises(ValueError):historical_dense_summary([a],[b])
    def dense_data(self):
        from copy import deepcopy
        stats={"samples":300,"mean_ms":12.0,"p99_ms":16.0}
        row={"label":"dense1000","switch":"control","native_build":"a","physics_ticks":420,
             "warmup_ticks":120,"frames_per_tick":1,"trace":[[1]]*420,"start_state":[0],
             "trace_sha256":"x","shots":24,"window":"2560","min_presented":1000,"max_culled":0,
             "revived":True,"legacy_ai_ticks":0,"start_unix":1,"end_unix":2,"gpu_samples":[{}]}
        row.update({k:stats.copy() for k in ("frame","physics","render_cpu","render_gpu","draw_calls")})
        return {"complete":True,"checks":24,"cap":0,"vsync":0,"profile_schema":"dense_fixed_v1",
                "rows":[dict(deepcopy(row),mode=m,**{"pass":i}) for i,m in enumerate("ABBA")]}
    def test_dense_trace_and_coverage(self):
        from ai_workbench import dense_matched_summary
        d=self.dense_data()
        self.assertEqual(dense_matched_summary(d,"control")["decision"],"within_limits")
        d["rows"][1]["trace"][1]=[2]
        self.assertEqual(dense_matched_summary(d,"control")["decision"],"inconclusive")
        d["rows"][1]["max_culled"]=1
        with self.assertRaises(ValueError):dense_matched_summary(d,"control")
    def test_gpu_info_real_path_coverage(self):
        from ai_workbench import dense_matched_summary
        d=self.dense_data()
        for r in d["rows"]:
            r["switch"]="gpu-info"
            r["native_sections"]={k:(421 if r["mode"]=="B" else 0) for k in ("gpu_info_frames","gpu_info_style_builds","gpu_info_texture_bytes","gpu_info_texture_uploads")}
        self.assertEqual(dense_matched_summary(d,"gpu-info")["decision"],"within_limits")
        d["rows"][1]["native_sections"]["gpu_info_frames"]=0
        with self.assertRaises(ValueError):dense_matched_summary(d,"gpu-info")
    def test_dense_timing_regression(self):
        from ai_workbench import dense_matched_summary
        d=self.dense_data()
        for r in d["rows"]:
            if r["mode"]=="B":r["frame"]["mean_ms"]=13
        self.assertEqual(dense_matched_summary(d,"control")["decision"],"regression")
    def test_dense_telemetry_missing(self):
        from ai_workbench import dense_matched_summary
        d=self.dense_data();d["rows"][0]["gpu_samples"]=[]
        self.assertEqual(dense_matched_summary(d,"control")["decision"],"inconclusive")
    def test_marginal_local_control(self):
        from ai_workbench import marginal_summary
        def row(cpu,gpu,calls):return {k:{"mean_ms":v} for k,v in (("cpu",cpu),("gpu",gpu),("calls",calls))}
        d={"rows":[{"label":"hall","units":82,"baseline":row(1,1,100),"restored":row(1,1,100),
            "hidden":{"info":row(.5,.8,70),"noise":row(.7,.8,90)},
            "brackets":{"info":[row(1,1,100),row(.98,1,100)],"noise":[row(.7,1,100),row(1.2,1,100)]}}]}
        r=marginal_summary(d)[0]["groups"]
        self.assertEqual(r[0]["cpu_evidence"],"stable_positive")
        self.assertEqual(r[1]["cpu_evidence"],"noisy_or_unresolved")
        d["rows"][0]["brackets"]["info"][1]["calls"]["mean_ms"]=99
        with self.assertRaises(ValueError):marginal_summary(d)
    def test_environment_summary(self):
        from ai_workbench import environment_summary
        d=[{"mode":"A","gpu_samples":[{"temperature.gpu":40},{"temperature.gpu":44}]},{"mode":"B","gpu_samples":[{"temperature.gpu":43}]}]
        r=environment_summary(d,lambda x:x["mode"])
        self.assertEqual(r["A"]["temperature.gpu"]["median"],42)
        self.assertEqual(r["B"]["samples"],1)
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

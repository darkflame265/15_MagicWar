"""Deterministic work-cost gate. Timing is evidence, never a count gate.

Run serial fixed maps with fixed route-operation budgets by default, with four native
presentations per tick. No user save, GPU, or real-time FPS dependency.
An optional bounded single-core contention experiment affects only these
test processes. Old FPS and operation baselines are never overwritten.
"""
import argparse
import contextlib
import ctypes
import json
import os
from pathlib import Path
import subprocess
import sys
import time

from run_engine6_operations import ROOT, run_fixture
from run_engine6_map_operations import validate as validate_map, compare as compare_map, SCENARIOS

RENDER = """frames clears creates property_sets transforms draw_commands lines
polylines polyline_points circles rects texture_rects polygons polygon_points
triangle_arrays triangle_vertices triangle_indices uploads upload_bytes""".split()
FX = """fx_arc_calls fx_arc_hits fx_arc_points fx_pose_builds fx_pose_reuses
fx_underlay_rebuilds fx_underlay_reuses command_updates transforms ring_uploads""".split()
PROJECTILE = """ticks bullet_visits grid_clears grid_inserts grid_touch_checks
grid_touch_records grid_cell_visits grid_mask_resets grid_mask_writes grid_row_queries
body_candidates body_bounds_passes body_tests directional_shield_tests wall_candidates
wall_filter_checks wall_filter_entries wall_filter_builds wall_list_queries
wall_bounds_passes wall_segment_tests boss_shield_candidates boss_shield_circle_tests
player_shield_candidates player_shield_circle_tests contacts_queued contact_sort_comparisons
contact_resolutions removal_visits removed""".split()
COUNTERS = ({"native.render_"+k for k in RENDER} | {"native."+k for k in FX}
            | {"projectile."+k for k in PROJECTILE}
            | {"boss.buffer_"+k for k in ("calls","live_rows","capacity_rows","bytes")})
TIME = {"samples","cpu_samples","cycle_samples","cpu_ns","cycles"}
SCOPES = {"main_physics","main_present_group","main_fixture_window","native_compute",
          "native_publish","native_present","boss_projectile","boss_buffer"}
WALL = {"main_physics","main_present_group","main_fixture_window","native_compute","native_publish"}
# Coverage and outputs must not be treated as savings.
COVERAGE = {"native.render_frames","projectile.ticks","projectile.contacts_queued",
            "projectile.contact_resolutions","projectile.removed","boss.buffer_live_rows"}

def validate(data):
    policy=data.get("route_policy")
    if policy not in {"fixed_operations","production_wall_time"}:raise ValueError("missing route policy")
    validate_map(data, production=policy=="production_wall_time")
    if data.get("work_schema") != 1 or data.get("present_fractions") != [0,.25,.5,.75] or data.get("view_policy") != "full_field":
        raise ValueError("unsupported work-cost fixture")
    if data.get("clock_source") != "windows_GetThreadTimes_and_QueryThreadCycleTime":
        raise ValueError("unexpected clock source")
    rows = {}
    for row in data["work_rows"]:
        label = row["label"]
        if label not in SCENARIOS or label in rows or set(row) != {"label","work","timings"}:
            raise ValueError("invalid work row")
        w,t = row["work"],row["timings"]
        if set(w) != COUNTERS or any(type(v) is not int or v < 0 for v in w.values()):
            raise ValueError("missing/invalid work counters: "+label)
        if set(t) != SCOPES:
            raise ValueError("missing time scopes")
        for k,v in t.items():
            if set(v) != TIME | ({"wall_us"} if k in WALL else set()) or any(type(x) is not int or x < 0 for x in v.values()):
                raise ValueError("invalid time evidence")
            if v["samples"] != v["cpu_samples"] or v["samples"] != v["cycle_samples"]:
                raise ValueError("incomplete OS clock coverage")
            if v["samples"] and not v["cycles"]:
                raise ValueError("missing cycle observations")
        for k in ("main_physics","main_present_group","native_compute","native_publish"):
            if t[k]["samples"] != 240: raise ValueError("missing fixed ticks")
        if t["main_fixture_window"]["samples"] != 1 or t["native_present"]["samples"] != 960 or w["native.render_frames"] != 960:
            raise ValueError("missing fixed presentation frames")
        if w["native.render_draw_commands"] != sum(w["native.render_"+k] for k in ("lines","polylines","circles","rects","texture_rects","polygons","triangle_arrays")):
            raise ValueError("draw accounting mismatch")
        if w["native.render_uploads"] != w["native.ring_uploads"]:
            raise ValueError("ring upload accounting mismatch")
        if w["boss.buffer_bytes"] != w["boss.buffer_capacity_rows"]*96 or w["boss.buffer_live_rows"] > w["boss.buffer_capacity_rows"]:
            raise ValueError("buffer payload accounting mismatch")
        if t["boss_buffer"]["samples"] != w["boss.buffer_calls"] or t["boss_projectile"]["samples"] != w["projectile.ticks"]:
            raise ValueError("boss timing coverage mismatch")
        if SCENARIOS[label][1]>0 and (w["projectile.ticks"]!=240 or w["boss.buffer_calls"]<=0 or w["projectile.bullet_visits"]<=0):
            raise ValueError("boss workload missing")
        if SCENARIOS[label][1]==0 and w["projectile.ticks"]!=0:
            raise ValueError("unexpected specialist projectile owner")
        if w["projectile.contacts_queued"]!=w["projectile.contact_resolutions"] or w["projectile.bullet_visits"]!=w["projectile.removal_visits"]:
            raise ValueError("collision accounting mismatch")
        rows[label]=row
    if set(rows)!=set(SCENARIOS):raise ValueError("missing work scenarios")
    return rows

def compare(a,b,exact):
    x,y=validate(a),validate(b)
    if a["route_policy"]!=b["route_policy"]:raise ValueError("route policy mismatch")
    issues,changes=compare_map(a,b,exact=exact,production=a["route_policy"]=="production_wall_time")
    for label in SCENARIOS:
        # The map gate already rejects changed inputs, outputs and coverage.
        if any(f.startswith(label+":") for f in issues):continue
        for k,old in sorted(x[label]["work"].items()):
            new=y[label]["work"][k]
            if old!=new:
                changes.append({"label":label,"metric":k,"before":old,"after":new})
                if exact or k in COVERAGE or new>old:
                    issues.append(f"{label} {k}: {old} -> {new}")
    return issues,changes

@contextlib.contextmanager
def test_affinity(enabled):
    if not enabled:
        yield None
        return
    if os.name!="nt":raise ValueError("contention probe is Windows only")
    k=ctypes.WinDLL("kernel32",use_last_error=True)
    k.GetCurrentProcess.restype=ctypes.c_void_p
    k.GetProcessAffinityMask.argtypes=[ctypes.c_void_p,ctypes.POINTER(ctypes.c_size_t),ctypes.POINTER(ctypes.c_size_t)]
    k.SetProcessAffinityMask.argtypes=[ctypes.c_void_p,ctypes.c_size_t]
    p=k.GetCurrentProcess();mask=ctypes.c_size_t();system=ctypes.c_size_t()
    if not k.GetProcessAffinityMask(p,ctypes.byref(mask),ctypes.byref(system)):raise ctypes.WinError(ctypes.get_last_error())
    bits=[1<<i for i in range(mask.value.bit_length()) if mask.value&(1<<i)]
    core=bits[1] if len(bits)>1 else bits[0]
    if not k.SetProcessAffinityMask(p,core):raise ctypes.WinError(ctypes.get_last_error())
    try:yield core
    finally:
        if not k.SetProcessAffinityMask(p,mask.value):raise ctypes.WinError(ctypes.get_last_error())

@contextlib.contextmanager
def contender(directory):
    ready=directory/"contender_ready";stop=directory/"contender_stop";log=directory/"contender.json"
    # 35% duty cycle, one inherited logical CPU, low priority, hard 30s cap.
    code="""import sys,time,json
from pathlib import Path
ready,stop,log=map(Path,sys.argv[1:])
begin=time.monotonic();cpu=time.process_time();x=1
ready.write_text('ready')
while not stop.exists() and time.monotonic()-begin<30:
    end=time.monotonic()+.007
    while time.monotonic()<end:x=(x*1664525+1013904223)&0xffffffff
    time.sleep(.013)
log.write_text(json.dumps({'cpu_seconds':time.process_time()-cpu,'elapsed_seconds':time.monotonic()-begin}))
"""
    p=subprocess.Popen([sys.executable,"-c",code,str(ready),str(stop),str(log)],
          creationflags=subprocess.CREATE_NO_WINDOW|subprocess.BELOW_NORMAL_PRIORITY_CLASS)
    try:
        deadline=time.monotonic()+5
        while not ready.exists():
            if p.poll() is not None or time.monotonic()>deadline:raise RuntimeError("contention probe failed to start")
            time.sleep(.02)
        yield
    finally:
        stop.touch()
        try:p.wait(timeout=3)
        except subprocess.TimeoutExpired:p.kill();p.wait()
    if p.returncode or not log.exists():raise RuntimeError("contention probe did not finish")
    d=json.loads(log.read_text())
    if d["cpu_seconds"]<=0:raise RuntimeError("no actual competing CPU work")

def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output",required=True)
    parser.add_argument("--timeout",type=int,default=90,help="fixture watchdog only; no timing-based acceptance")
    parser.add_argument("--historical-director-fixture",action="store_true",help="explicit prior AI behavior for historical work reference only")
    parser.add_argument("--reference",help="explicit prior work-cost evidence; never rewritten")
    parser.add_argument("--production-routes",action="store_true",help="diagnostic: actual wall-time route budgets may cause trace differences")
    parser.add_argument("--batch-overlay-rects",action="store_true",help="diagnostic candidate")
    buffers=parser.add_mutually_exclusive_group()
    buffers.add_argument("--compact-projectile-buffer",action="store_true",help="explicit compact policy")
    buffers.add_argument("--legacy-projectile-buffer",action="store_true",help="diagnostic pre-optimization capacity policy")
    wall_modes=parser.add_mutually_exclusive_group()
    wall_modes.add_argument("--wall-rows",action="store_true")
    wall_modes.add_argument("--legacy-wall-rows",action="store_true")
    parser.add_argument("--legacy-shield-terms",action="store_true")
    parser.add_argument("--legacy-sprite-lookup",action="store_true")
    parser.add_argument("--prepared-health",action="store_true",help="diagnostic snapshot health style cache")
    parser.add_argument("--legacy-row-span",action="store_true",help="reference row traversal")
    parser.add_argument("--contention",action="store_true",help="bounded, low-priority one-logical-core contention probe")
    opt=parser.parse_args()
    directory=(ROOT/opt.output).resolve()
    if not directory.is_relative_to(ROOT/"performance_reports"):parser.error("output must be under performance_reports")
    directory.mkdir(parents=True,exist_ok=False)
    ref=json.loads((ROOT/opt.reference).read_text(encoding="utf-8")) if opt.reference else None
    def run(index,reverse=False):
        return run_fixture(directory,index,"engine6_map_operation_profile.gd","engine6_work_cost.json",validate,
                           ("--dev-maps","--work-cost")+(("--historical-director-fixture",) if opt.historical_director_fixture else ())+(("--fixed-route-budget",) if not opt.production_routes else ())+(("--reverse-order",) if reverse else ())+(("--batch-overlay-rects",) if opt.batch_overlay_rects else ())+(("--compact-projectile-buffer",) if opt.compact_projectile_buffer else ())+(("--legacy-projectile-buffer",) if opt.legacy_projectile_buffer else ())+(("--legacy-row-span",) if opt.legacy_row_span else ())+(("--prepared-health",) if opt.prepared_health else ())+(("--wall-rows",) if opt.wall_rows else ())+(("--legacy-wall-rows",) if opt.legacy_wall_rows else ())+(("--legacy-sprite-lookup",) if opt.legacy_sprite_lookup else ())+(("--legacy-shield-terms",) if opt.legacy_shield_terms else ()),timeout=opt.timeout)
    with test_affinity(opt.contention) as affinity:
        a=run(1)
        if opt.contention:
            with contender(directory):b=run(2,True)
            c=run(3)
        else:
            b=run(2,True);c=None
    issues,changes=compare(a,b,True)
    if c is not None:
        repeat,extra=compare(a,c,True);issues+=repeat;changes+=extra
    repeats_ok=not issues
    if ref is not None:
        regression,extra=compare(ref,a,False);issues+=regression;changes+=extra
    result={"work_schema":1,"repeat_equal":repeats_ok,"reference_checked":ref is not None,"historical_director_fixture":opt.historical_director_fixture,
            "affinity_mask":affinity,"contention":json.loads((directory/"contender.json").read_text()) if opt.contention else None,
            "issues":issues,"changes":changes,"runs":[r for r in (a,b,c) if r is not None]}
    (directory/"result.json").write_text(json.dumps(result,indent=2)+"\n",encoding="utf-8")
    # Separate first run as a selectable reference; no automatic acceptance.
    print("WORK_COST_GATE",json.dumps({k:v for k,v in result.items() if k!="runs"}),flush=True)
    return int(bool(issues))

if __name__=="__main__":raise SystemExit(main())

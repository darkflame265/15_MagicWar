"""Offline analysis of committed Engine 6 evidence. Never launches a benchmark."""
import argparse
import json
import math
from pathlib import Path
from statistics import median

from run_engine6_fixed_trace import same_trace, validate_row, SCENARIOS

ROOT = Path(__file__).resolve().parents[1]
EVIDENCE = ROOT / "report/engine6_evidence"
ORDER = ("forest", "entrance", "village", "gate", "courtyard", "hall", "boss1", "boss2")
WORKLOAD = ("window", "requested_s", "start_units", "min_units", "end_units",
            "physics_ticks", "peak_bullets", "phase_ticks", "start_checksum",
            "shots", "start_hp", "end_hp", "boss_start_hp", "boss_end_hp")
SCOPES = ("render_server_cpu", "render_server_gpu", "process_cpu", "physics_total",
          "engine6_native_step", "engine6_present", "native_world_prepare",
          "native_world_background_draw", "forest_depth_split_draw",
          "village_depth_actor_prepare", "village_depth_prop_prepare", "lord_shield_cpu")

def read(name):
    return json.loads((EVIDENCE / name).read_text(encoding="utf-8"))

def finite_positive(value):
    return isinstance(value, (int, float)) and not isinstance(value, bool) and math.isfinite(value) and value > 0

def mean_fps(frame):
    value = frame["mean_ms"]
    if not finite_positive(value):
        raise ValueError("invalid frame time")
    return 1000 / value

def spread(values):
    if not values or not all(finite_positive(x) for x in values):
        raise ValueError("invalid sample range")
    lo, hi = min(values), max(values)
    return {"min": lo, "median": median(values), "max": hi,
            "range_pct_of_min": (hi / lo - 1) * 100}

def fixed_groups(runs):
    # Compare arrays as well as their hashes; never combine different builds
    # or use median across a mismatching workload. These runs were collected
    # in one historical build and experiment, not the current executable.
    visits = {label: [] for label in ORDER}
    if not runs:
        raise ValueError("no fixed runs")
    metadata = tuple(runs[0][k] for k in ("renderer", "cap", "vsync"))
    for run_index, run in enumerate(runs):
        if tuple(run[k] for k in ("renderer", "cap", "vsync")) != metadata:
            raise ValueError("fixed run renderer metadata mismatch")
        if not run["complete"] or run["failed"]:
            raise ValueError("incomplete fixed run")
        keys = [(r["label"], r["pass"]) for r in run["rows"]]
        if len(keys) != len(SCENARIOS)*2 or set(keys) != {(s, i) for s in SCENARIOS for i in range(2)}:
            raise ValueError("fixed run missing/duplicate scenario")
        for row in run["rows"]:
            validate_row(row)
            visits[row["label"]].append((run_index, row))
    result = []
    for label, items in visits.items():
        groups = []
        for i, row in items:
            group = next((g for g in groups if same_trace(g[0][1], row)), None)
            if group is None:
                groups.append([(i, row)])
            else:
                group.append((i, row))
        summary = []
        for group in groups:
            rows = [r for _, r in group]
            fps = [mean_fps(r["frame"]) for r in rows]
            clocks = []
            temperatures = []
            for r in rows:
                samples = r.get("gpu_samples", [])
                valid = [s["clocks.current.graphics"] for s in samples if finite_positive(s.get("clocks.current.graphics"))]
                clocks.append(median(valid) if valid else None)
                temperatures.extend(s["temperature.gpu"] for s in samples if finite_positive(s.get("temperature.gpu")))
            summary.append({"visits": [{"run": i, "pass": r["pass"]} for i, r in group],
                            "trace_sha256": rows[0]["trace_sha256"],
                            "fps": fps, "fps_spread": spread(fps),
                            "render_cpu_ms": [r["render_cpu"]["mean_ms"] for r in rows],
                            "render_gpu_ms": [r["render_gpu"]["mean_ms"] for r in rows],
                            "draw_calls": [r["draw_calls"]["mean_ms"] for r in rows],
                            "texture_mib": [r["memory"]["texture_bytes"]/1048576 for r in rows],
                            "gpu_clock_median_mhz": clocks,
                            "gpu_temperature_range_c": [min(temperatures), max(temperatures)] if temperatures else None})
        result.append({"label": label, "all_visits_match": len(groups)==1,
                       "trace_groups": summary})
    return result

def active_rows(run, focused=False):
    if (not run.get("complete") and not (focused and run.get("regression_repeat") is True and run.get("failed") is False)) or run.get("rendered_failed", True):
        raise ValueError("incomplete active run")
    rows = {}
    for row in run["rows"]:
        label = row["label"]
        if label in rows or label not in SCENARIOS:
            raise ValueError("duplicate or unexpected active scenario")
        if row.get("native", {}).get("legacy_ai_ticks") != 0:
            raise ValueError("native ownership unverified")
        mean_fps(row["metrics"]["frame_interval"])
        rows[label] = row
    if focused and set(rows)!={"gate","courtyard","hall"}:
        raise ValueError("incomplete focused repeat")
    if not focused and set(rows)!=SCENARIOS:
        raise ValueError("missing active map")
    return rows

def active_repeat(full, focused):
    if any(full.get(k)!=focused.get(k) or k not in full for k in ("renderer","cap","vsync")):
        raise ValueError("active repeat renderer metadata mismatch")
    before, after = active_rows(full), active_rows(focused, focused=True)
    if not set(after).issubset(before):
        raise ValueError("unpaired focused row")
    out = []
    for label in ORDER:
        if label not in after:
            continue
        a,b=before[label],after[label]
        differences=[k for k in WORKLOAD if k not in a or k not in b or a[k]!=b[k]]
        fa,fb=(mean_fps(r["metrics"]["frame_interval"]) for r in (a,b))
        out.append({"label":label,"first_fps":fa,"repeat_fps":fb,
                    "delta_fps":fb-fa,"change_pct":(fb/fa-1)*100,
                    "workload_metadata_differences":differences,
                    "classification":"different_metadata" if differences else "same_metadata_only"})
    return out

def bottlenecks(run):
    rows=active_rows(run)
    if set(rows)!=SCENARIOS:
        raise ValueError("missing active map")
    out=[]
    for label in ORDER:
        r=rows[label]
        frame=r["metrics"]["frame_interval"]
        samples=frame["samples"]
        if not isinstance(samples,int) or samples<=0:
            raise ValueError("invalid sample count")
        scopes={}
        for key in SCOPES:
            if key not in r["metrics"]:
                continue # absent is not zero
            total=r["metrics"][key]["total_ms"]
            if not math.isfinite(total) or total<0:
                raise ValueError("invalid scope total")
            scopes[key]=total/samples
        out.append({"label":label,"fps":mean_fps(frame),"frame_ms":frame["mean_ms"],
                    "target_gap_ms":max(0,frame["mean_ms"]-1.25),
                    "peak_bullets":r["peak_bullets"],"scope_ms_per_display_frame":scopes,
                    "scope_rank":sorted(scopes,key=scopes.get,reverse=True)})
    return out

def audit():
    fixed=read("engine6_fixed_trace_and_atlas.json")["final_released_atlas"]
    shield=read("engine6_shield_mesh_review.json")
    packet=read("engine6_village_actor_packet_review.json")
    return {"analysis_only":True,"current_runtime_measured":False,
            "fixed_source":"engine6_fixed_trace_and_atlas.json:final_released_atlas",
            "fixed_trace_groups":fixed_groups(fixed["runs"]),
            "same_build_repeats":[
                {"source":"engine6_shield_mesh_review.json","rows":active_repeat(shield["all_maps"],shield["focused_repeat"])},
                {"source":"engine6_village_actor_packet_review.json","rows":active_repeat(packet["final_active"],packet["focused_repeat"])}],
            "latest_active_source":"engine6_village_actor_packet_review.json:final_active",
            "latest_active_bottlenecks":bottlenecks(packet["final_active"]),
            "limitations":["Historical fixed trace matches are sampled state, not exhaustive visual identity.",
                           "Ordinary repeat metadata is not a complete trace.",
                           "Scopes overlap; do not add them or infer causal savings.",
                           "Device-wide historical telemetry does not identify a process or cause.",
                           "No new live performance or machine measurements."]}

def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output",type=Path,required=True)
    args=parser.parse_args()
    result=audit()
    args.output.write_text(json.dumps(result,indent=2)+"\n",encoding="utf-8")
    for row in result["fixed_trace_groups"]:
        print(row["label"],"groups",len(row["trace_groups"]),
              "FPS ranges",[(round(g["fps_spread"]["min"],2),round(g["fps_spread"]["max"],2)) for g in row["trace_groups"]])
    print("OFFLINE_AUDIT",len(result["latest_active_bottlenecks"]),"maps; no runtime launched")

if __name__=="__main__":
    main()

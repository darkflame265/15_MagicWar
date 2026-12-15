"""Check matched Engine 6 evidence against a reference; never infer matching workload."""
import argparse
import json
import math
from pathlib import Path


def load(path):
    obj = json.loads(Path(path).read_text(encoding="utf-8-sig"))
    if not isinstance(obj.get("rows"), list) or not obj["rows"]:
        raise ValueError(f"{path}: missing rows")
    rows = {}
    for r in obj["rows"]:
        label = r["label"]
        if label in rows:
            raise ValueError(f"{path}: duplicate scenario {label}")
        frame = r.get("frame") or r.get("metrics", {}).get("frame_interval")
        if not frame or any(not math.isfinite(frame[k]) or frame[k] <= 0 for k in ("mean_ms", "p99_ms")):
            raise ValueError(f"{path}: invalid frame times {label}")
        rows[label] = (r, frame)
    return obj, rows


def check(base, current, target=False):
    old, a = base
    new, b = current
    issues = []
    metadata_match = True
    for key in ("renderer", "cap", "vsync"):
        if key not in old or key not in new or old[key] != new[key]:
            metadata_match = False
            issues.append(f"metadata mismatch or missing: {key}")
    if new.get("cap") != 0 or new.get("vsync") != 0:
        issues.append("benchmark must be uncapped with VSync off")
    if new.get("complete", True) is not True:
        issues.append("incomplete scenario collection")
    if new.get("rendered_failed", True):
        issues.append("rendered verification failed or unspecified")
    for label in sorted(a.keys() | b.keys()):
        if label not in a or label not in b:
            issues.append(f"{label}: missing comparable scenario")
            continue
        r0, f0 = a[label]
        r1, f1 = b[label]
        # Do not certify distinct sampled workloads as a matched A/B.
        fields = ("window", "requested_s", "start_units", "min_units", "end_units",
                  "physics_ticks", "peak_bullets", "phase_ticks", "start_checksum")
        # Additional recorded workload fields must agree when either row
        # provides them. Older minimal fixtures remain readable.
        optional = ("shots", "start_hp", "end_hp", "boss_start_hp", "boss_end_hp")
        fields += tuple(k for k in optional if k in r0 or k in r1)
        workload_match = all(k in r0 and k in r1 and r0[k] == r1[k] for k in fields)
        if not workload_match:
            issues.append(f"{label}: workload mismatch; review or rerun")
        # A mismatch still fails the gate, but cannot establish a timed
        # regression. Same metadata is only a necessary condition.
        if metadata_match and workload_match and new.get("complete", True) is True and not new.get("rendered_failed", True) and not old.get("rendered_failed", True):
            for key, limit in (("mean_ms", 1.05), ("p99_ms", 1.10)):
                if f1[key] > f0[key] * limit:
                    issues.append(f"{label}: {key} regression {(f1[key]/f0[key]-1)*100:.1f}%")
        if r1.get("native", {}).get("legacy_ai_ticks") != 0:
            issues.append(f"{label}: native ownership not verified")
        if target and f1["mean_ms"] > 1.25:
            issues.append(f"{label}: below 800 FPS")
    return issues


def fixed_trace_check(reference, candidate, minimum_fps=None):
    """Two repeated identical traces on the same environment, not live FPS."""
    from run_engine6_fixed_trace import compare, same_trace
    from statistics import median
    from check_engine6_content_contract import validate
    validate()
    issues=[]
    for name, data in (("reference",reference),("candidate",candidate)):
        if data.get("complete") is not True or data.get("failed") is not False:
            raise ValueError(name+": incomplete or failed fixed trace")
        if data.get("cap")!=0 or data.get("vsync")!=0:
            raise ValueError(name+": cap or vsync enabled")
        compare(data["rows"])
    for key in ("renderer","machine","profile_schema"):
        if not reference.get(key) or reference[key]!=candidate.get(key):
            issues.append("metadata mismatch or missing: "+key)
    environment_match=not issues
    for label in sorted({r["label"] for r in reference["rows"]}):
        a=[r for r in reference["rows"] if r["label"]==label]
        b=[r for r in candidate["rows"] if r["label"]==label]
        if not all(same_trace(a[0], r) for r in a+b):
            issues.append(label+": workload mismatch; review or rerun")
            continue
        if environment_match:
            for key,limit in (("mean_ms",1.05),("p99_ms",1.10)):
                old=median(r["frame"][key] for r in a)
                new=median(r["frame"][key] for r in b)
                if new>old*limit:
                    issues.append(f"{label}: {key} regression {(new/old-1)*100:.1f}%")
        if minimum_fps and any(r["frame"]["mean_ms"]>1000/minimum_fps for r in b):
            issues.append(f"{label}: below {minimum_fps:g} fixed-render FPS (not live FPS)")
    return issues


def live_target_check(data, target):
    """Absolute descriptive sample only; never a regression comparison."""
    from check_engine6_content_contract import ROOT, validate
    validate()
    c=json.loads((ROOT/"tools/engine6_content_contract.json").read_text(encoding="utf-8"))
    expected={s for x in c["stages"] for s in x["scenarios"]}
    if data.get("failed") is not False or not data.get("checks"):
        raise ValueError("failed or incomplete live collection")
    rows=data["live"]
    if len(rows)!=len(expected) or {r["label"] for r in rows}!=expected:
        raise ValueError("missing/duplicate live scenarios")
    issues=[]
    for r in rows:
        f=r["frame"]
        if r.get("legacy")!=0 or r.get("measure_usec",0)<30000000 or r.get("ticks",0)<1912 or f.get("n",0)<=0:
            raise ValueError(r["label"]+": incomplete live coverage")
        if any(not math.isfinite(f[k]) or f[k]<=0 for k in ("mean_ms","p99_ms","max_ms")) or f["p99_ms"]>f["max_ms"] or f["mean_ms"]>f["max_ms"]:
            raise ValueError("invalid live frame time")
        if f["mean_ms"]>1000/target:
            issues.append(f'{r["label"]}: below {target:g} mean live FPS')
    return issues


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("baseline")
    parser.add_argument("current", nargs="?")
    parser.add_argument("--fixed-trace",action="store_true")
    parser.add_argument("--live-target",type=float)
    parser.add_argument("--minimum-fps",type=float)
    parser.add_argument("--require-target", action="store_true")
    opt = parser.parse_args()
    try:
        if opt.live_target is not None:
            if not math.isfinite(opt.live_target) or opt.live_target<=0 or opt.current or opt.fixed_trace:
                raise ValueError("invalid live-target arguments")
            issues=live_target_check(json.loads(Path(opt.baseline).read_text(encoding="utf-8-sig")),opt.live_target)
        elif opt.fixed_trace:
            if not opt.current or (opt.minimum_fps is not None and (not math.isfinite(opt.minimum_fps) or opt.minimum_fps<=0)):
                raise ValueError("invalid fixed-trace arguments")
            issues=fixed_trace_check(*(json.loads(Path(p).read_text(encoding="utf-8-sig")) for p in (opt.baseline,opt.current)),opt.minimum_fps)
        else:
            if not opt.current:raise ValueError("missing current evidence")
            issues = check(load(opt.baseline), load(opt.current), opt.require_target)
    except (ValueError, KeyError, TypeError, OSError) as exc:
        parser.error(str(exc))
    for issue in issues:
        print("FAIL", issue)
    print(f"Engine 6 gate: {len(issues)} issue(s)")
    return int(bool(issues))


if __name__ == "__main__":
    raise SystemExit(main())

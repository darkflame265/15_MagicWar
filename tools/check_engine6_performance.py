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


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("baseline")
    parser.add_argument("current")
    parser.add_argument("--require-target", action="store_true")
    opt = parser.parse_args()
    try:
        issues = check(load(opt.baseline), load(opt.current), opt.require_target)
    except (ValueError, KeyError, TypeError, OSError) as exc:
        parser.error(str(exc))
    for issue in issues:
        print("FAIL", issue)
    print(f"Engine 6 gate: {len(issues)} issue(s)")
    return int(bool(issues))


if __name__ == "__main__":
    raise SystemExit(main())

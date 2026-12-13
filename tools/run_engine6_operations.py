"""Bounded, serial, headless operation-count gate. No FPS/time comparisons."""
import argparse
import json
from pathlib import Path
import re
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[1]
BASELINE = ROOT / "report/engine6_evidence/engine6_operation_baseline.json"
METRICS = {
    "forest_depth": {"forest."+k for k in ("point_evaluations","depth_predicates","slice_resets","binary_search_calls","traveler_dispatches")},
    "blocked_routes": {"route."+k for k in ("initializations","selection_slots","expansions","link_slots","visibility_requests","static_link_requests","static_link_misses","clear_travel_calls")},
    "native_mixed_roster": {"native."+k for k in ("candidate_checks","projectile_candidates","director_updates","director_cells","director_commands","buffer_reallocations","completed")},
}
EXPECTED = {("forest_depth","scan"),("forest_depth","bucket"),("blocked_routes","cold"),("blocked_routes","warm"),("native_mixed_roster","current")}
INVARIANTS = {"forest.traveler_dispatches", "native.completed"}
SHA = re.compile(r"[0-9a-f]{64}")


def validate(data):
    if data.get("schema") != 1 or data.get("failures") != 0 or type(data.get("checks")) is not int or data["checks"] <= 0:
        raise ValueError("invalid or failed operation fixture")
    result = {}
    for row in data["rows"]:
        key = row["scenario"], row["variant"]
        if key not in EXPECTED or key in result:
            raise ValueError(f"unknown or duplicate fixture: {key}")
        if any(not isinstance(row[k],str) or not SHA.fullmatch(row[k]) for k in ("input_sha256","output_sha256")):
            raise ValueError(f"invalid digest: {key}")
        counts = row["counts"]
        if set(counts) != METRICS[key[0]] or any(type(v) is not int or v < 0 for v in counts.values()):
            raise ValueError(f"missing/invalid counter: {key}")
        result[key] = row
    if set(result) != EXPECTED:
        raise ValueError("missing operation fixtures")
    for scenario,a,b in [("forest_depth","scan","bucket"),("blocked_routes","cold","warm")]:
        x,y=result[scenario,a],result[scenario,b]
        if any(x[k]!=y[k] for k in ("input_sha256","output_sha256")):
            raise ValueError(f"input/output mismatch: {scenario}")
    if result["native_mixed_roster","current"]["counts"]["native.completed"] != 60:
        raise ValueError("incomplete native ticks")
    return result


def compare(reference,candidate, exact=False):
    a,b=validate(reference),validate(candidate)
    issues=[]
    changes=[]
    for key in sorted(a):
        x,y=a[key],b[key]
        if any(x[k]!=y[k] for k in ("input_sha256","output_sha256")):
            issues.append(f"{key}: input/output mismatch")
            continue
        for metric,old in sorted(x["counts"].items()):
            new=y["counts"][metric]
            if old!=new:
                changes.append({"scenario":key[0],"variant":key[1],"metric":metric,"before":old,"after":new})
            if ((exact or metric in INVARIANTS) and old!=new) or (not exact and new>old):
                issues.append(f"{key} {metric}: {old} -> {new}")
    return issues,changes


def variant_comparison(data):
    r=validate(data)
    out=[]
    for scenario,a,b in [("forest_depth","scan","bucket"),("blocked_routes","cold","warm")]:
        x,y=r[scenario,a],r[scenario,b]
        out.append({"scenario":scenario,"before_variant":a,"after_variant":b,
                    "counts":{k:{"before":v,"after":y["counts"][k]} for k,v in sorted(x["counts"].items())}})
    return out


def run_fixture(directory,index,script="engine6_operation_profile.gd",evidence="engine6_operation_profile.json",validator=validate,user_args=(),timeout=25):
    log=directory/f"run_{index}.log"
    cmd=[sys.executable,str(ROOT/"tools/run_quiet.py"),"--low-priority","--timeout",str(timeout),"--log",str(log),
         "godot","--","--script",f"res://tests/{script}","--quit-after","1200"]
    if user_args:
        cmd.extend(["--",*user_args])
    if subprocess.run(cmd,cwd=ROOT,creationflags=getattr(subprocess,"CREATE_NO_WINDOW",0)).returncode:
        raise RuntimeError("operation fixture failed")
    lines=log.read_text(encoding="utf-8",errors="replace").splitlines()
    if any(l.startswith(("SCRIPT ERROR","ERROR:","FAIL ","TIMEOUT:")) for l in lines):
        raise ValueError("fixture reported errors")
    roots=[l.removeprefix("ISOLATED_USER_DATA ") for l in lines if l.startswith("ISOLATED_USER_DATA ")]
    if len(roots)!=1:
        raise ValueError("missing isolated directory")
    path=Path(roots[0]).resolve()
    if not path.is_relative_to((ROOT/"performance_reports/test_user_data").resolve()):
        raise ValueError("unexpected evidence path")
    data=json.loads((path/evidence).read_text(encoding="utf-8"))
    validator(data)
    (directory/f"run_{index}.json").write_text(json.dumps(data,indent=2)+"\n",encoding="utf-8")
    return data


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output",required=True)
    parser.add_argument("--baseline",type=Path,default=BASELINE)
    parser.add_argument("--bootstrap",action="store_true",help="repeat only; never update a baseline automatically")
    args=parser.parse_args()
    directory=(ROOT/args.output).resolve()
    if not directory.is_relative_to((ROOT/"performance_reports").resolve()):
        parser.error("output must be under performance_reports")
    directory.mkdir(parents=True,exist_ok=False)
    a,b=[run_fixture(directory,i) for i in (1,2)]
    issues,_=compare(a,b,exact=True)
    changes=[]
    if not args.bootstrap:
        baseline=json.loads(args.baseline.read_text(encoding="utf-8"))
        regression,changes=compare(baseline,a)
        issues.extend(regression)
    result={"schema":1,"repeat_equal":not compare(a,b,exact=True)[0],"baseline_checked":not args.bootstrap,
            "issues":issues,"baseline_changes":changes,"variant_comparisons":variant_comparison(a),"runs":[a,b]}
    (directory/"result.json").write_text(json.dumps(result,indent=2)+"\n",encoding="utf-8")
    print("OPERATION_GATE",json.dumps({k:v for k,v in result.items() if k!="runs"}),flush=True)
    return int(bool(issues))


if __name__=="__main__":
    raise SystemExit(main())

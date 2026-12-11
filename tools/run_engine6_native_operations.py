"""Native command sink and scripted projectile operation regression gate."""
import argparse
import json
from run_engine6_operations import ROOT, SHA, run_fixture
from run_engine6_map_operations import BASELINE as MAP_BASELINE, SCENARIOS, compare as compare_maps, validate as validate_maps
from run_engine6_render_commands import RENDER_METRICS

BASELINE=ROOT/"report/engine6_evidence/engine6_native_operation_baseline.json"
COLLISION=set("ticks bullet_visits grid_clears grid_inserts grid_cell_visits body_candidates body_bounds_passes body_tests directional_shield_tests wall_candidates wall_bounds_passes wall_segment_tests boss_shield_candidates boss_shield_circle_tests player_shield_candidates player_shield_circle_tests contacts_queued contact_sort_comparisons contact_resolutions removal_visits removed".split())


def validate(data):
    maps=validate_maps(data)
    if type(data.get("probe_checks")) is not int or data["probe_checks"]<=0:
        raise ValueError("missing native probe checks")
    rows={}
    for row in data["native_rows"]:
        label=row["label"]
        if set(row)!={"label","render_counts","render_sha256","collision"} or label not in SCENARIOS or label in rows:
            raise ValueError("invalid native row")
        if not isinstance(row["render_sha256"],str) or not SHA.fullmatch(row["render_sha256"]):
            raise ValueError("invalid native command digest")
        c=row["collision"]
        r=row["render_counts"]
        if set(c)!=COLLISION or set(r)!=RENDER_METRICS or any(type(v) is not int or v<0 for v in list(c.values())+list(r.values())):
            raise ValueError("invalid native counters")
        if any(r[k]!=maps[label]["counts"][k] for k in RENDER_METRICS):
            raise ValueError("native/reference command counts differ")
        phase=SCENARIOS[label][1]
        if c["ticks"]!=(240 if phase else 0) or (phase and not all(c[k]>0 for k in ("bullet_visits","body_candidates","body_tests"))):
            raise ValueError("missing collision coverage")
        if not phase and any(c.values()):
            raise ValueError("unexpected scripted collision outside boss maps")
        if c["contacts_queued"]!=c["contact_resolutions"] or c["bullet_visits"]!=c["removal_visits"] or not c["body_tests"]<=c["body_bounds_passes"]<=c["body_candidates"] or c["wall_bounds_passes"]>c["wall_segment_tests"]:
            raise ValueError("inconsistent collision counters")
        rows[label]=row
    if set(rows)!=set(SCENARIOS):
        raise ValueError("missing native scenarios")
    return rows


def compare(reference,candidate):
    a,b=validate(reference),validate(candidate)
    issues,_=compare_maps(reference,candidate,exact=True)
    for label in SCENARIOS:
        if a[label]!=b[label]:
            issues.append(f"{label}: native commands/counters changed; review required")
    if reference["probe_checks"]!=candidate["probe_checks"]:
        issues.append("probe check count changed")
    return issues


def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("--output",required=True)
    p.add_argument("--bootstrap",action="store_true")
    args=p.parse_args()
    folder=(ROOT/args.output).resolve()
    if not folder.is_relative_to((ROOT/"performance_reports").resolve()):
        p.error("output must be under performance_reports")
    folder.mkdir(parents=True,exist_ok=False)
    a,b=[run_fixture(folder,i,"engine6_map_operation_profile.gd","engine6_map_operation_profile.json",validate,("--dev-maps","--native-operation-probe")+(("--reverse-order",) if i==2 else ())) for i in (1,2)]
    repeat=compare(a,b)
    base=json.loads(MAP_BASELINE.read_text(encoding="utf-8"))
    map_issues,_=compare_maps(base,a,exact=True)
    issues=repeat+map_issues
    if not args.bootstrap:issues.extend(compare(json.loads(BASELINE.read_text(encoding="utf-8")),a))
    result={"repeat_equal":not repeat,"map_baseline_equal":not map_issues,"baseline_checked":not args.bootstrap,"issues":issues,"runs":[a,b]}
    (folder/"result.json").write_text(json.dumps(result,indent=2)+chr(10),encoding="utf-8")
    print("NATIVE_OPERATION_GATE",json.dumps({k:v for k,v in result.items() if k!="runs"}),flush=True)
    return int(bool(issues))


if __name__=="__main__":
    raise SystemExit(main())

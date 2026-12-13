"""Fixed authored-map operation baseline, independent of wall-clock timings."""
import argparse
import json
from run_engine6_operations import ROOT, SHA, run_fixture

HISTORICAL_BASELINE=ROOT/"report/engine6_evidence/engine6_map_operation_baseline.json"
BASELINE=ROOT/"report/engine6_evidence/engine6_post_operation_baseline.json"
SCENARIOS={"forest":(1,0),"entrance":(2,0),"village":(3,0),"gate":(4,0),"courtyard":(5,0),"hall":(6,0),"boss1":(7,1),"boss2":(7,2)}
METRICS={
    *("route."+k for k in ("initializations","selection_slots","expansions","link_slots","visibility_requests","static_link_requests","static_link_misses","clear_travel_calls")),
    *("native."+k for k in ("candidate_checks","projectile_candidates","director_updates","director_cells","director_commands","buffer_reallocations","completed","detour_requests","detour_found","terrain_projectile_blocks","terrain_melee_blocks","specialist_mirrors","civilian_intents","duel_shots","duel_melee_hits","duel_escape_intents")),
    *("render."+k for k in ("transforms","transform_resets","polygons","polygon_points","polylines","polyline_points","polyline_segments","arcs","arc_samples","aa_polylines","aa_arcs")),
    *("map."+k for k in ("escape_work","movement_work","shield_samples","bullet_samples","weapon_requests")),
}
# Counts reflecting coverage or gameplay outputs must not be reduced as if
# they were avoidable work. Other counter changes also require review.
INVARIANTS={"native.completed","map.shield_samples","map.bullet_samples","map.weapon_requests",
            "native.detour_found","native.terrain_projectile_blocks","native.terrain_melee_blocks",
            "native.civilian_intents","native.duel_shots","native.duel_melee_hits","native.duel_escape_intents"}
FIELDS={"label","location","phase","ticks","warmup_ticks","deployment_ticks","seed","civilian_budget_fixture","input_sha256","trace_sha256","visual_sha256","start_units","min_units","end_units","peak_bullets","peak_escape","peak_move","counts"}


def validate(data, production=False):
    if data.get("schema")!=1 or data.get("failures")!=0 or type(data.get("checks")) is not int or data["checks"]<=0:
        raise ValueError("failed map operation fixture")
    result={}
    for row in data["rows"]:
        label=row["label"]
        if set(row)!=FIELDS or label not in SCENARIOS or label in result:
            raise ValueError("unknown/duplicate/incomplete map row")
        location,phase=SCENARIOS[label]
        if (row["location"],row["phase"])!=(location,phase) or row["ticks"]!=240 or row["seed"]!=20261210:
            raise ValueError("invalid workload specification")
        if row["warmup_ticks"]!=(165 if phase==2 else 60) or not 1<=row["deployment_ticks"]<=720:
            raise ValueError("invalid warmup")
        if row["civilian_budget_fixture"] is not (not production and label in ("entrance","village")):
            raise ValueError("invalid civilian test policy")
        if any(type(row[k]) is not int or row[k]<0 for k in ("location","phase","ticks","warmup_ticks","deployment_ticks","seed","start_units","min_units","end_units","peak_bullets","peak_escape","peak_move")):
            raise ValueError("invalid workload integer")
        if not 0<row["min_units"]<=min(row["start_units"],row["end_units"]) or (not production and max(row["peak_escape"],row["peak_move"])>512):
            raise ValueError("invalid workload coverage")
        if any(not isinstance(row[k],str) or not SHA.fullmatch(row[k]) for k in ("input_sha256","trace_sha256","visual_sha256")):
            raise ValueError("invalid digest")
        c=row["counts"]
        if set(c)!=METRICS or any(type(v) is not int or v<0 for v in c.values()):
            raise ValueError("invalid operation counters")
        for field,peak in (("map.escape_work","peak_escape"),("map.movement_work","peak_move")):
            if not row[peak]<=c[field]<=row[peak]*row["ticks"]:
                raise ValueError("invalid route allowance accounting")
        if c["native.completed"]!=240 or c["map.shield_samples"]!=20:
            raise ValueError("incomplete measured workload")
        if phase>0 and (row["peak_bullets"]<=0 or c["map.bullet_samples"]<=0):
            raise ValueError("missing boss bullet coverage")
        result[label]=row
    if set(result)!=set(SCENARIOS):
        raise ValueError("missing map scenarios")
    return result


def compare(reference,candidate,exact=False,production=False):
    a,b=validate(reference,production),validate(candidate,production)
    issues=[]
    changes=[]
    for label in SCENARIOS:
        x,y=a[label],b[label]
        if any(x[k]!=y[k] for k in FIELDS-{"counts"}):
            issues.append(f"{label}: workload or sampled output mismatch")
            continue
        for metric,old in sorted(x["counts"].items()):
            new=y["counts"][metric]
            if new==old:
                continue
            changes.append({"label":label,"metric":metric,"before":old,"after":new})
            if exact or metric in INVARIANTS or new>old:
                issues.append(f"{label} {metric}: {old} -> {new}")
    if reference["checks"]!=candidate["checks"]:
        issues.append("fixture check count changed")
    return issues,changes


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output",required=True)
    parser.add_argument("--bootstrap",action="store_true",help="compare repeats only; never replace baseline")
    args=parser.parse_args()
    directory=(ROOT/args.output).resolve()
    if not directory.is_relative_to((ROOT/"performance_reports").resolve()):
        parser.error("output must be under performance_reports")
    directory.mkdir(parents=True,exist_ok=False)
    a,b=[run_fixture(directory,i,"engine6_map_operation_profile.gd","engine6_map_operation_profile.json",validate,("--dev-maps",) if i==1 else ("--dev-maps","--reverse-order")) for i in (1,2)]
    repeat,_=compare(a,b,exact=True)
    issues=repeat[:]
    changes=[]
    if not args.bootstrap:
        regression,changes=compare(json.loads(BASELINE.read_text(encoding="utf-8")),a)
        issues.extend(regression)
    result={"repeat_equal":not repeat,"baseline_checked":not args.bootstrap,"issues":issues,"changes":changes,"runs":[a,b]}
    (directory/"result.json").write_text(json.dumps(result,indent=2)+chr(10),encoding="utf-8")
    print("MAP_OPERATION_GATE",json.dumps({k:v for k,v in result.items() if k!="runs"}),flush=True)
    return int(bool(issues))


if __name__=="__main__":
    raise SystemExit(main())

"""Exact headless logical command regression gate; never measures GPU draws."""
import argparse
import json
import math
from pathlib import Path
from run_engine6_operations import ROOT, SHA, run_fixture

BASELINE=ROOT/"report/engine6_evidence/engine6_render_command_baseline.json"
CASES=("dense_enhanced","dense_normal","mixed_age","early","expired","empty")
EXPECTED={(case,variant) for case in CASES for variant in ("separate","shared")}|{("retained_packet","current")}
RENDER_METRICS={"render."+k for k in ("transforms","transform_resets","polygons","polygon_points","polylines","polyline_points","polyline_segments","arcs","arc_samples","aa_polylines","aa_arcs")}
PACKET_METRICS={"packet.prepares","packet.base_redraw_requests","packet.effect_redraw_requests"}


def validate(data):
    if data.get("schema")!=1 or data.get("failures")!=0 or type(data.get("checks")) is not int or data["checks"]<=0:
        raise ValueError("failed command fixture")
    error=data["max_world_error"]
    if type(error) not in (int,float) or not math.isfinite(error) or not 0<=error<=0.001:
        raise ValueError("world geometry mismatch")
    rows={}
    for row in data["rows"]:
        key=row["scenario"],row["variant"]
        if key not in EXPECTED or key in rows:
            raise ValueError("unknown or duplicate command row")
        packet=key[0]=="retained_packet"
        fields=("input_sha256","output_sha256") if packet else ("input_sha256","output_sha256","primitive_sha256")
        if any(not isinstance(row[k],str) or not SHA.fullmatch(row[k]) for k in fields):
            raise ValueError("invalid command digest")
        counts=row["counts"]
        if set(counts)!=(PACKET_METRICS if packet else RENDER_METRICS) or any(type(v) is not int or v<0 for v in counts.values()):
            raise ValueError("invalid command counts")
        rows[key]=row
    if set(rows)!=EXPECTED:
        raise ValueError("incomplete command fixture")
    for case in CASES:
        a,b=(rows[case,v] for v in ("separate","shared"))
        if a["input_sha256"]!=b["input_sha256"]:
            raise ValueError("unmatched command input")
        for metric in RENDER_METRICS-{"render.transforms","render.transform_resets"}:
            if a["counts"][metric]!=b["counts"][metric]:
                raise ValueError("primitive count differs")
    if rows["retained_packet","current"]["counts"]["packet.prepares"]!=60:
        raise ValueError("incomplete retained packet fixture")
    return rows


def compare(reference,candidate):
    a,b=validate(reference),validate(candidate)
    issues=[]
    for key in sorted(a):
        if a[key]!=b[key]:
            issues.append(f"{key}: command digest or count changed; review required")
    if reference["checks"]!=candidate["checks"] or reference["max_world_error"]!=candidate["max_world_error"]:
        issues.append("fixture check count or geometry error changed")
    return issues


def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("--output",required=True)
    p.add_argument("--bootstrap",action="store_true",help="repeat without updating canonical baseline")
    args=p.parse_args()
    folder=(ROOT/args.output).resolve()
    if not folder.is_relative_to((ROOT/"performance_reports").resolve()):
        p.error("output must be under performance_reports")
    folder.mkdir(parents=True,exist_ok=False)
    a,b=[run_fixture(folder,i,"engine6_render_command_profile.gd","engine6_render_command_profile.json",validate) for i in (1,2)]
    repeat=compare(a,b)
    issues=repeat[:]
    if not args.bootstrap:
        issues.extend(compare(json.loads(BASELINE.read_text(encoding="utf-8")),a))
    result={"repeat_equal":not repeat,"baseline_checked":not args.bootstrap,"issues":issues,"runs":[a,b]}
    (folder/"result.json").write_text(json.dumps(result,indent=2)+chr(10),encoding="utf-8")
    print("RENDER_COMMAND_GATE",json.dumps({k:v for k,v in result.items() if k!="runs"}))
    return int(bool(issues))


if __name__=="__main__":
    raise SystemExit(main())

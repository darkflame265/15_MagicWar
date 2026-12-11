"""Deterministic route-detail gate layered on unchanged native map baseline."""
import argparse
import json
from run_engine6_operations import ROOT, run_fixture
from run_engine6_native_operations import BASELINE as NATIVE_BASELINE, SCENARIOS, compare as compare_native, validate as validate_native

PREVIOUS_BASELINE=ROOT/"report/engine6_evidence/engine6_route_detail_baseline.json"
PREPARED_BASELINE=ROOT/"report/engine6_evidence/engine6_prepared_edges_baseline.json"
BASELINE=ROOT/"report/engine6_evidence/engine6_post_operation_baseline.json"
PREPARED_METRICS={"detail."+k for k in "prepared_edge_uses edge_length_calculations exact_sweep_repeats exact_sweep_unique exact_sweep_resets".split()}
METRICS={"detail."+k for k in ("grid_queries extended_queries grid_cells grid_entries native_sweeps footprint_bounds_tests footprint_bounds_passes polygon_tests segment_tests graph_requests graph_wall_visits graph_invalidations graph_hits graph_builds scope_wall_visits scope_snapshot_checks scope_snapshot_items scope_rebuilds point_bounds_tests point_pushes standalone_segment_tests".split())}|PREPARED_METRICS
CHANGEABLE={"detail."+k for k in ("grid_queries extended_queries grid_cells grid_entries footprint_bounds_tests scope_wall_visits scope_snapshot_checks scope_snapshot_items scope_rebuilds".split())}


def validate(data):
    validate_native(data)
    rows={}
    for row in data["route_detail_rows"]:
        label=row["label"]
        if set(row)!={"label","footprints","counts"} or label not in SCENARIOS or label in rows:
            raise ValueError("invalid route detail row")
        if type(row["footprints"]) is not int or row["footprints"]<0:
            raise ValueError("invalid footprint count")
        c=row["counts"]
        if set(c)!=METRICS or any(type(v) is not int or v<0 for v in c.values()):
            raise ValueError("invalid route counter")
        if c["detail.graph_requests"]!=c["detail.graph_hits"]+c["detail.graph_builds"]:
            raise ValueError("graph accounting")
        if not c["detail.extended_queries"]<=c["detail.grid_queries"] or not c["detail.footprint_bounds_passes"]<=c["detail.footprint_bounds_tests"]:
            raise ValueError("sweep accounting")
        if c["detail.point_pushes"]>c["detail.point_bounds_tests"]:
            raise ValueError("point accounting")
        if c["detail.prepared_edge_uses"]+c["detail.edge_length_calculations"]!=c["detail.segment_tests"]:
            raise ValueError("edge preparation accounting")
        if c["detail.exact_sweep_repeats"]+c["detail.exact_sweep_unique"]!=c["detail.native_sweeps"]:
            raise ValueError("sweep repetition accounting")
        rows[label]=row
    if set(rows)!=set(SCENARIOS):raise ValueError("missing route rows")
    if rows["village"]["counts"]["detail.native_sweeps"]<=0:raise ValueError("missing village coverage")
    return rows


def compare(reference,candidate):
    a,b=validate(reference),validate(candidate)
    issues=compare_native(reference,candidate)
    for label in SCENARIOS:
        if a[label]!=b[label]:issues.append(f"{label}: route counters changed; review required")
    return issues


def compare_policy(before,after):
    a,b=validate(before),validate(after)
    issues=compare_native(before,after)
    changes=[]
    for label in SCENARIOS:
        x,y=a[label],b[label]
        c,d=x["counts"],y["counts"]
        if x["footprints"]!=y["footprints"]:issues.append(f"{label}: footprint count changed")
        if any(c[k]!=d[k] for k in METRICS-CHANGEABLE):issues.append(f"{label}: narrowphase or graph changed")
        if c["detail.extended_queries"] or c["detail.scope_snapshot_checks"] or c["detail.scope_snapshot_items"]:
            issues.append(f"{label}: incorrect legacy policy")
        if d["detail.scope_rebuilds"]+d["detail.scope_snapshot_checks"]!=c["detail.scope_rebuilds"]:
            # A changed snapshot can both compare and rebuild; this fixed trace
            # is static and therefore expects no misses after warmup.
            issues.append(f"{label}: unexpected scope accounting")
        if d["detail.scope_wall_visits"]>c["detail.scope_wall_visits"]:
            issues.append(f"{label}: scope loop grew")
        if d["detail.extended_queries"] and x["footprints"]<24:
            issues.append(f"{label}: small roster extended")
        keys=["detail.footprint_bounds_tests","detail.grid_cells","detail.grid_entries"]
        if sum(d[k] for k in keys)>sum(c[k] for k in keys):issues.append(f"{label}: sweep counted events grew")
        if label=="village" and not (d["detail.extended_queries"]>0 and d[keys[0]]<c[keys[0]] and d["detail.scope_rebuilds"]<c["detail.scope_rebuilds"]):
            issues.append("missing village improvement")
        changes.append({"label":label,"before":c,"after":d})
    return issues,changes


def compare_prepared(before,after):
    """Allow only the edge length calculation / prepared use substitution."""
    a,b=validate(before),validate(after)
    issues=compare_native(before,after)
    changes=[]
    for label in SCENARIOS:
        x,y=a[label],b[label]
        c,d=x["counts"],y["counts"]
        if x["footprints"]!=y["footprints"] or any(c[k]!=d[k] for k in METRICS-{"detail.prepared_edge_uses","detail.edge_length_calculations"}):
            issues.append(f"{label}: unrelated route detail changed")
        if c["detail.prepared_edge_uses"] or d["detail.edge_length_calculations"] or d["detail.prepared_edge_uses"]!=c["detail.edge_length_calculations"]:
            issues.append(f"{label}: incomplete prepared edge coverage")
        changes.append({"label":label,"legacy_length_calculations":c["detail.edge_length_calculations"],"prepared_edge_uses":d["detail.prepared_edge_uses"],"exact_sweep_repeats":d["detail.exact_sweep_repeats"],"native_sweeps":d["detail.native_sweeps"]})
    return issues,changes


def compare_previous(reference,candidate):
    """Preserve the prior schema and compare its fields without inventing counters."""
    validate(candidate)
    issues=compare_native(reference,candidate)
    old={r["label"]:r for r in reference["route_detail_rows"]}
    new=validate(candidate)
    if set(old)!=set(SCENARIOS):raise ValueError("missing historical scenarios")
    for label in SCENARIOS:
        c,d=old[label]["counts"],new[label]["counts"]
        if set(c)!=METRICS-PREPARED_METRICS:raise ValueError("invalid historical counter schema")
        if old[label]["footprints"]!=new[label]["footprints"] or any(c[k]!=d[k] for k in c):
            issues.append(f"{label}: historical route counters changed")
    return issues


def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("--output",required=True)
    args=p.parse_args()
    folder=(ROOT/args.output).resolve()
    if not folder.is_relative_to((ROOT/"performance_reports").resolve()):p.error("output must be under performance_reports")
    folder.mkdir(parents=True,exist_ok=False)
    a,b=[run_fixture(folder,i,"engine6_map_operation_profile.gd","engine6_map_operation_profile.json",validate,("--dev-maps","--native-operation-probe","--route-detail-probe")+(("--reverse-order",) if i==2 else ())) for i in (1,2)]
    repeat=compare(a,b)
    issues=repeat+compare(json.loads(BASELINE.read_text(encoding="utf-8")),a)+compare_native(json.loads(NATIVE_BASELINE.read_text(encoding="utf-8")),a)
    result={"repeat_equal":not repeat,"baseline_checked":True,"issues":issues,"runs":[a,b]}
    (folder/"result.json").write_text(json.dumps(result,indent=2)+chr(10),encoding="utf-8")
    print("ROUTE_DETAIL_GATE",json.dumps({k:v for k,v in result.items() if k!="runs"}),flush=True)
    return int(bool(issues))


if __name__=="__main__":
    raise SystemExit(main())

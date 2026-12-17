"""Local Engine 6 acceptance: fixed work, state and native command parity.

Always serial, below-normal, isolated headless. Safe to select while other
apps/games are running; performance is never judged from elapsed time/FPS.
A watchdog expiry means incomplete evidence, not a performance regression.
This gate does NOT certify raster/GPU visuals or release FPS.
"""
import argparse
import hashlib
import json
from pathlib import Path
import re
import subprocess
import sys

from run_engine6_operations import ROOT
from run_engine6_gate import verify_native_ownership_log
from run_engine6_work_cost import compare
from run_engine6_map_operations import SCENARIOS
from check_engine6_content_contract import validate as validate_content_contract, compare_scale

CURRENT_CONTRACT="report/engine6_evidence/engine6_current_work_contract_v1.json"
WORK_REFERENCE="report/engine6_evidence/engine6_work_cost_reference_v1.json"
ACCEPTED_REFERENCE="report/engine6_evidence/engine6_work_cost_accepted_wall_rows_v1.json"
AUX_REFERENCE="report/engine6_evidence/engine6_wall_rows_sprite_aux.json"
# Minimum functional coverage. Headless tests deliberately omit GPU pixels.
CASES=[
    ("reaper_corridor","reaper_corridor_test.gd","REAPER_CORRIDOR",76,("--test-reaper-arrival",),False),
    ("content_scale_work","engine6_content_scale_work.gd","CONTENT_SCALE_WORK",19740,(),False),
    ("owner","engine6_default_route_test.gd","ENGINE6_DEFAULT_ROUTE",177,("--require-native-owner",),False),
    ("dynamic_pursuit","engine6_dynamic_pursuit_test.gd","ENGINE6_INDIVIDUAL_THREAT",62,("--dev-maps",),False),
    ("practice_pressure","engine6_practice_pressure_test.gd","ENGINE6_PRACTICE_PRESSURE",40,("--dev-maps",),False),
    ("campaign_practice_parity","engine6_campaign_practice_parity_test.gd","ENGINE6_CAMPAIGN_PRACTICE_PARITY",121,("--dev-maps",),False),
    ("gate_formation","engine6_gate_formation_test.gd","ENGINE6_GATE_FORMATION",70,("--dev-maps",),False),
    ("route_native_minimum","engine6_route_native_minimum_test.gd","ROUTE_NATIVE_MINIMUM",131,("--dev-maps",),False),
    ("village_warning","engine6_village_warning_test.gd","ENGINE6_VILLAGE_WARNING",31,("--dev-maps",),False),
    ("boss_eight_patterns","boss_eight_patterns_test.gd","BOSS_EIGHT_PATTERNS",21,("--dev-maps","--space-collapse"),False),
    ("boss_beam_rebalance","boss_beam_rebalance_test.gd","BOSS_BEAM_REBALANCE",42,("--dev-maps",),False),
    ("boss_beam_trace_cache","boss_beam_trace_cache_test.gd","BOSS_BEAM_TRACE_CACHE",997,("--dev-maps",),False),
    ("campaign","engine6_campaign_test.gd","ENGINE6_CAMPAIGN",732,("--engine5-playtest","--dev-maps"),False),
    ("target_recovery","engine6_target_recovery_test.gd","TARGET_RECOVERY",45,("--dev-maps",),False),
    ("civilian_recovery_natural","engine6_civilian_idle_diagnostic.gd","CIVILIAN_RECOVERY_NATURAL",22,("--dev-maps","--verify-recovery"),False),
    ("sparse_grid","engine6_sparse_grid_test.gd","SPARSE_GRID",488,(),False),
    ("native_operations","engine6_native_operation_test.gd","NATIVE_OPERATION_TEST",124,(),False),
    ("row_span_stress","engine6_row_span_stress_test.gd","ROW_SPAN_STRESS",159,(),False),
    ("inserted_row_span","engine6_inserted_row_span_test.gd","INSERTED_ROW_SPAN",161,(),False),
    ("shield_direction","engine6_shield_direction_test.gd","SHIELD_DIRECTION",163,(),False),
    ("duel_buffer","engine6_duel_buffer_test.gd","DUEL_BUFFER_TEST",2246,(),False),
    ("wall_rows","engine6_wall_row_test.gd","WALL_ROW_TEST",167,(),False),
    ("shield_terms","engine6_shield_term_test.gd","SHIELD_TERM_TEST",81,(),False),
    ("local_raise","engine6_local_raise_test.gd","LOCAL_RAISE_TEST",23,(),False),
    ("recruitment","engine6_village_recruitment_test.gd","ENGINE6_VILLAGE_RECRUITMENT",103,("--skip-prologue",),False),
    ("recruitment_full_override","engine6_village_recruitment_test.gd","ENGINE6_VILLAGE_RECRUITMENT",104,("--test-full-recruitment","--skip-prologue"),False),
    ("prob_recruitment","engine6_probabilistic_recruitment_test.gd","PROB_RECRUITMENT",42547,(),False),
    ("run_progression","engine6_run_progression_test.gd","RUN_PROGRESSION",445,(),False),
    ("practice_exchange","engine6_practice_exchange_test.gd","PRACTICE_EXCHANGE",27,("--dev-maps",),False),
    ("practice_max_weapon","engine6_practice_max_weapon_test.gd","PRACTICE_MAX_WEAPON",86,("--dev-maps",),False),
    ("fast_deployment","engine6_fast_deployment_test.gd","FAST_DEPLOYMENT",1093,("--dev-maps",),False),
    ("portal_release_safety","engine6_live_portal_release_test.gd","LIVE_PORTAL_RELEASE",300,("--require-native",),False),
    ("run_item_icon_ui","engine6_run_item_icon_ui_test.gd","RUN_ITEM_ICON_UI",255,(),False),
    ("status_dashboard","engine6_status_dashboard_test.gd","STATUS_DASHBOARD",536,("--dev-maps",),False),
    ("pause_status_navigation","pause_status_navigation_test.gd","PAUSE_STATUS_NAVIGATION",74,("--dev-maps",),False),
    ("stage_exit_zone","stage_exit_zone_test.gd","STAGE_EXIT_ZONE",322,(),False),
    ("dual_portal_walk","engine6_dual_portal_walk_test.gd","DUAL_PORTAL_WALK",25,("--dev-maps",),False),
    ("portal_animation","engine6_portal_animation_test.gd","PORTAL_ANIMATION",580,("--dev-maps",),False),
    ("health_style","engine6_health_style_test.gd","HEALTH_STYLE_TEST",63,(),False),
    ("village","engine6_village_depth_state_test.gd","VILLAGE_DEPTH_STATE",9385,("--dev-maps",),False),
    ("unit_fx","engine6_unit_fx_test.gd","UNIT_FX",852,(),True),
    ("info_background","engine6_info_background_test.gd","INFO_BACKGROUND_TEST",127,(),True),
    ("attack_command_accounting","engine6_present_attack_packet_test.gd","PRESENT_ATTACK_PACKET",164,(),False),
    ("compact_buffer","engine6_compact_buffer_visual_test.gd","COMPACT_BUFFER_TEST",430,(),True),
]
def validate_marker(log,marker,minimum,headless_marker=False):
    lines=Path(log).read_text(encoding="utf-8",errors="replace").splitlines()
    if any("SCRIPT ERROR" in l or "ERROR:" in l or l.startswith(("FAIL ","TIMEOUT:")) for l in lines):
        raise ValueError("fixture error: "+marker)
    found=[l for l in lines if l.startswith(marker+" checks=")]
    pattern=re.escape(marker)+r" checks=(\d+) failures=0(?: rendered=false)" if headless_marker else re.escape(marker)+r" checks=(\d+) failures=0(?: .*)?"
    match=re.fullmatch(pattern,found[0]) if len(found)==1 else None
    if match is None or int(match[1])<minimum:
        raise ValueError("missing/incomplete headless coverage: "+marker)
    return int(match[1])

def read_aux(log):
    out={}
    for line in Path(log).read_text(encoding="utf-8",errors="replace").splitlines():
        if not line.startswith(("WALL_ROW_WORK ","SPRITE_LOOKUP_WORK ")):continue
        prefix,label,value=line.split(" ",2)
        key="wall" if prefix=="WALL_ROW_WORK" else "sprite"
        row=out.setdefault(label,{})
        if key in row:raise ValueError("duplicate auxiliary counter")
        row[key]=json.loads(value)
    if set(out)!=set(SCENARIOS):raise ValueError("missing auxiliary scenario")
    for label,row in out.items():
        if set(row)!={"wall","sprite"} or type(row["sprite"]) is not int or row["sprite"]<0:
            raise ValueError("invalid sprite lookup evidence "+label)
        wall=row["wall"]
        if not isinstance(wall,dict) or set(wall)!={"build_entries","queries","rejected","skipped_walls"} or any(type(v) is not int or v<0 for v in wall.values()):
            raise ValueError("invalid wall row evidence "+label)
        if wall["rejected"]>wall["queries"]:raise ValueError("invalid rejection count")
    return out

def compare_aux(a,b,reference,work):
    if a!=b:raise ValueError("auxiliary work differs across repeated fixed inputs")
    old=reference["accepted"]
    prior=reference["wall_candidates_accepted"]
    candidates={r["label"]:r["work"]["projectile.wall_candidates"] for r in work["work_rows"]}
    results=[]
    for label,row in a.items():
        w=row["wall"];o=old[label]["wall"]
        old_total=prior[label]+o["build_entries"]+o["queries"]
        new_total=candidates[label]+w["build_entries"]+w["queries"]
        # Count distinct proxy work types, not an estimate of CPU cycles.
        if row["sprite"]>old[label]["sprite"] or new_total>old_total:
            raise ValueError("auxiliary work regression "+label)
        results.append({"label":label,"sprite_lookups":row["sprite"],"wall_work_proxy":new_total})
    return results


def verify_shield_terms(log1,log2,work):
    def read(log):
        counts={}
        for line in Path(log).read_text(encoding="utf-8",errors="replace").splitlines():
            if line.startswith("SHIELD_TERM_WORK "):
                _,label,value=line.split(" ",2)
                if label in counts:raise ValueError("duplicate shield count")
                counts[label]=int(value)
        if set(counts)!=set(SCENARIOS):raise ValueError("missing shield count")
        return counts
    a,b=read(log1),read(log2)
    expected={r["label"]:r["work"]["projectile.player_shield_circle_tests"]+r["work"]["projectile.boss_shield_circle_tests"] for r in work["work_rows"]}
    if a!=b or a!=expected:raise ValueError("shield reuse work missing or inconsistent")
    return a


RECOVERY_KEYS={"anchors","attachments","projection_rays","queries","candidates","targets","threats","replans","los_checks","geometry_checks","cells","pruned_cells"}
def read_recovery(log):
    out={}
    for line in Path(log).read_text(encoding="utf-8",errors="replace").splitlines():
        if not line.startswith("DIRECTOR_RECOVERY_WORK "):continue
        _,label,value=line.split(" ",2)
        row=json.loads(value)
        if label in out or set(row)!=RECOVERY_KEYS or any(type(v) is not int or v<0 for v in row.values()):
            raise ValueError("invalid recovery evidence "+label)
        if row["targets"]>row["queries"] or row["threats"]>row["targets"] or row["pruned_cells"]>row["cells"]:
            raise ValueError("inconsistent recovery evidence "+label)
        out[label]=row
    if set(out)!=set(SCENARIOS):raise ValueError("missing director recovery evidence")
    return out

def read_current_contract():
    contract=json.loads((ROOT/CURRENT_CONTRACT).read_text(encoding="utf-8"))
    if contract["schema"]!=1 or contract["id"]!="current_campaign_20261215_v1":
        raise ValueError("unsupported current work contract")
    path=ROOT/contract["work_reference"]
    # Git may use CRLF on Windows; digest the canonical LF JSON.
    if hashlib.sha256(path.read_bytes().replace(b"\r\n",b"\n")).hexdigest()!=contract["work_sha256"]:
        raise ValueError("current work reference digest mismatch")
    return contract

def compare_recovery(reference,a,b):
    if a!=b or set(a)!=set(reference):raise ValueError("current recovery repeat/coverage mismatch")
    for label,row in a.items():
        prior=reference[label]
        if set(row)!=RECOVERY_KEYS or set(prior)!=RECOVERY_KEYS:raise ValueError("recovery schema mismatch")
        for k,v in row.items():
            if v>prior[k] or (k in {"targets","threats"} and v!=prior[k]):
                raise ValueError(f"current recovery regression {label} {k}: {prior[k]} -> {v}")
    return a

def current_work_gate(directory,timeout,result):
    contract=read_current_contract()
    current=directory/"current_director_work"
    code=subprocess.run([sys.executable,str(ROOT/"tools/run_engine6_work_cost.py"),"--output",str(current),
                         "--reference",contract["work_reference"],"--timeout",str(timeout)],cwd=ROOT,check=False).returncode
    if code:raise RuntimeError("current fixed-work comparison incomplete or failed")
    new=json.loads((current/"result.json").read_text(encoding="utf-8"))
    if not new["repeat_equal"] or not new["reference_checked"] or new["issues"] or new.get("historical_director_fixture"):
        raise ValueError("current fixed-work reference comparison failed")
    a,b=current/"run_1.log",current/"run_2.log"
    result["current_aux_work"]=compare_aux(read_aux(a),read_aux(b),contract["aux"],new["runs"][0])
    result["current_director_recovery"]=compare_recovery(contract["recovery"],read_recovery(a),read_recovery(b))
    shield=verify_shield_terms(a,b,new["runs"][0])
    if any(shield[k]>contract["shield_terms"][k] for k in SCENARIOS):
        raise ValueError("current shield term work regression")
    result["shield_term_reuses"]=shield
    result["current_director_work_checks"]=[r["checks"] for r in new["runs"]]
    result["work_changes"]=new["changes"]
    result["current_reference_checked"]=True
    result["current_director_reference_rebaselined"]=False

def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output",required=True)
    parser.add_argument("--timeout",type=int,default=90,help="per-fixture watchdog; not a performance limit")
    parser.add_argument("--historical",action="store_true",help="also require the original historical AI/work references; retained for legacy diagnostics")
    opt=parser.parse_args()
    directory=(ROOT/opt.output).resolve()
    if not directory.is_relative_to(ROOT/"performance_reports"):parser.error("output must be under performance_reports")
    if not 1<=opt.timeout<=900:parser.error("invalid watchdog")
    directory.mkdir(parents=True,exist_ok=False)
    result={"mode":"headless_fixed_work","fps_measured":False,"gpu_visual_verified":False,
            "release_certified":False,"tests":[],"complete":False,"contract":CURRENT_CONTRACT,"historical_reference_checked":False,"historical_reference":WORK_REFERENCE,"historical_accepted_reference":ACCEPTED_REFERENCE}
    try:
        result["content_contract"]=validate_content_contract(ROOT)
        for label,script,marker,minimum,args,headless in CASES:
            log=directory/(label+".log")
            cmd=[sys.executable,str(ROOT/"tools/run_quiet.py"),"--low-priority","--timeout",str(opt.timeout),
                 "--log",str(log),"godot","--","--script","res://tests/"+script,"--quit-after","4800"]
            if args:cmd+=["--",*args]
            code=subprocess.run(cmd,cwd=ROOT,check=False).returncode
            if code:raise RuntimeError(f"{label}: incomplete or failed fixture (exit {code}); see {log}")
            count=validate_marker(log,marker,minimum,headless)
            if label=="owner":verify_native_ownership_log(log)
            if label=="content_scale_work":
                roots=[Path(line.removeprefix("ISOLATED_USER_DATA ")).resolve() for line in log.read_text(encoding="utf-8",errors="replace").splitlines() if line.startswith("ISOLATED_USER_DATA ")]
                if len(roots)!=1 or not roots[0].is_relative_to((ROOT/"performance_reports/test_user_data").resolve()):
                    raise ValueError("missing isolated scale evidence")
                candidate=json.loads((roots[0]/"engine6_content_scale_work.json").read_text(encoding="utf-8"))
                reference=json.loads((ROOT/"report/engine6_evidence/engine6_scale_work_reference_v1.json").read_text(encoding="utf-8"))
                issues=compare_scale(reference,candidate,ROOT)
                if issues:raise ValueError("scale work regression: "+"; ".join(issues))
                result["scale_work_reference_checked"]=True
            result["tests"].append({"label":label,"checks":count})
        current_work_gate(directory,opt.timeout,result)
        if opt.historical:
            work_dir=directory/"fixed_work"
            code=subprocess.run([sys.executable,str(ROOT/"tools/run_engine6_work_cost.py"),"--output",str(work_dir),
                                 "--reference",WORK_REFERENCE,"--historical-director-fixture","--timeout",str(opt.timeout)],cwd=ROOT,check=False).returncode
            if code:raise RuntimeError("fixed-work comparison incomplete or failed")
            work=json.loads((work_dir/"result.json").read_text(encoding="utf-8"))
            if not work["repeat_equal"] or not work["reference_checked"] or work["issues"]:
                raise ValueError("fixed-work comparison failed")
            prior=json.loads((ROOT/ACCEPTED_REFERENCE).read_text(encoding="utf-8"))
            issues,changes=compare(prior,work["runs"][0],False)
            result["accepted_reference_changes"]=changes
            if issues:raise ValueError("accepted work regression: "+"; ".join(issues))
            result["aux_reference"]=AUX_REFERENCE
            result["aux_work"]=compare_aux(read_aux(work_dir/"run_1.log"),read_aux(work_dir/"run_2.log"),
                                           json.loads((ROOT/AUX_REFERENCE).read_text(encoding="utf-8")),work["runs"][0])
            result["shield_term_reuses"]=verify_shield_terms(work_dir/"run_1.log",work_dir/"run_2.log",work["runs"][0])
            result["work_checks"]=[r["checks"] for r in work["runs"]]
            result["work_changes"]=work["changes"]
            result["historical_director_fixture"]=True
            historical=read_recovery(work_dir/"run_1.log")
            if historical!=read_recovery(work_dir/"run_2.log") or any(v for row in historical.values() for v in row.values()):
                raise ValueError("historical fixture accidentally used recovery")
            result["historical_reference_checked"]=True
        result["complete"]=True
    except (RuntimeError,ValueError,OSError,KeyError) as error:
        result["error"]=str(error)
    finally:
        (directory/"result.json").write_text(json.dumps(result,indent=2)+"\n",encoding="utf-8")
    print("LOCAL_WORK_GATE",json.dumps(result),flush=True)
    return int(not result["complete"])

if __name__=="__main__":raise SystemExit(main())

"""Fail closed on unregistered campaign stages, roles or benchmark cases."""
import json
import argparse
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]


def read(root, name):
    return (root / name).read_text(encoding="utf-8-sig")


def enum(text, name):
    m = re.search(r"\benum\s+" + name + r"\s*\{([^}]+)\}", text)
    if not m:
        raise ValueError("missing enum " + name)
    result = {}
    value = -1
    for part in m[1].split(","):
        part = part.strip()
        if not part:
            continue
        m2 = re.fullmatch(r"(\w+)(?:\s*=\s*(\d+))?", part)
        if not m2:
            raise ValueError("unsupported enum declaration " + part)
        value = int(m2[2]) if m2[2] is not None else value + 1
        if m2[1] in result or value in result.values():
            raise ValueError("duplicate enum declaration")
        result[m2[1]] = value
    return result


def validate(root=ROOT, contract=None):
    c = contract if contract is not None else json.loads(read(root, "tools/engine6_content_contract.json"))
    if c["schema"] != 1 or c["minimum_mean_fps"] != 500 or c["target_mean_fps"] != 650 or c["mean_regression_ratio"] != 1.05 or c["p99_regression_ratio"] != 1.10:
        raise ValueError("unexpected performance policy; explicit review required")
    stages = [x["id"] for x in c["stages"]]
    if len(stages) != len(set(stages)):
        raise ValueError("duplicate stage registration")
    route = read(root, "battlefield/campaign_route.gd")
    order = re.search(r"const ORDER\s*=\s*\[([^]]+)\]", route)
    if not order or [x.strip().removeprefix("LOC.") for x in order[1].split(",")] != stages:
        raise ValueError("canonical campaign route differs from performance contract")
    locations = enum(read(root, "ui/pause/development_map_menu.gd"), "Location")
    practice = c.get("practice_only", [])
    practice_ids = {x["id"] for x in practice}
    if len(practice_ids) != len(practice) or practice_ids & set(stages) or any(not (root/"tests"/x["fixture"]).is_file() for x in practice):
        raise ValueError("invalid practice-only registration")
    if set(locations) - {"CAMPAIGN", "WAR_TEST", "WAR_TEST_BASELINE"} != set(stages) | practice_ids:
        raise ValueError("unregistered development stage")
    expected = {}
    for x in c["stages"]:
        if x["owner"] == "prototype":
            source = read(root, x["setup_source"])
            if x["native_mode"] != "PROTOTYPE" or x["scenarios"] or not (root/"tests"/x["fixture"]).is_file() or "map.native_combat_mode=BattleStage.NativeCombatMode.PROTOTYPE" not in source:
                raise ValueError("invalid enemy-free prototype registration: " + x["id"])
            optional = x.get("optional_combat", {})
            if optional.get("owner") != "native" or optional.get("native_mode") != "STANDARD" or "map.native_combat_mode=BattleStage.NativeCombatMode.STANDARD" not in source:
                raise ValueError("missing optional native combat mode: " + x["id"])
            if "LOC." + x["id"] not in read(root, "tests/" + optional["fixture"]):
                raise ValueError("missing optional combat fixture: " + x["id"])
            continue  # No default combat workload until enemies are authored.
        if x["owner"] not in {"native", "native+civilian", "native+boss"}:
            raise ValueError("unsupported stage ownership")
        mode={"native":"STANDARD","native+civilian":"CIVILIAN","native+boss":"DUEL"}[x["owner"]]
        if x["native_mode"]!=mode:
            raise ValueError("stage adapter mismatch: "+x["id"])
        assignments=re.findall(r"map\.native_combat_mode\s*=\s*BattleStage\.NativeCombatMode\.(\w+)",read(root,x["setup_source"]))
        if assignments!=[mode]:
            raise ValueError("missing or incorrect native capability: "+x["id"])
        cases = x["scenarios"]
        if len(cases) != (2 if x["owner"] == "native+boss" else 1):
            raise ValueError("missing scenario/phase registration")
        for i, label in enumerate(cases):
            if label in expected:
                raise ValueError("duplicate scenario")
            expected[label] = (x["id"], i+1 if x["owner"] == "native+boss" else 0)
    for filename, pattern in [
        ("tests/engine6_dynamic_retention_profile.gd", r'\["(\w+)",\s*LOC\.(\w+),\s*(\d+)\]'),
        ("tests/engine6_tail_profile.gd", r'\["(\w+)",\s*LOC\.(\w+),\s*[\d.]+,\s*(\d+)\]'),
        ("tests/engine6_duel_buffer_profile.gd", r'\["(\w+)",\s*LOC\.(\w+),\s*[\d.]+,\s*(\d+)\]'),
    ]:
        entries = re.findall(pattern, read(root, filename))
        actual = {label: (stage, int(phase)) for label, stage, phase in entries}
        if len(entries) != len(actual) or actual != expected:
            raise ValueError("missing/incorrect benchmark cases in " + filename)
    # Static coverage of the existing fixed-work Python runner, without executing it.
    import ast
    tree = ast.parse(read(root, "tools/run_engine6_map_operations.py"))
    scenarios = next((ast.literal_eval(n.value) for n in tree.body if isinstance(n, ast.Assign)
                      and any(isinstance(t, ast.Name) and t.id == "SCENARIOS" for t in n.targets)), None)
    if scenarios != {label: (locations[stage], phase) for label, (stage, phase) in expected.items()}:
        raise ValueError("fixed-work scenarios differ from contract")
    fixed_tree=ast.parse(read(root,"tools/run_engine6_fixed_trace.py"))
    fixed_cases=next((ast.literal_eval(n.value) for n in fixed_tree.body if isinstance(n,ast.Assign)
                     and any(isinstance(t,ast.Name) and t.id=="SCENARIOS" for t in n.targets)),None)
    if fixed_cases!=set(expected):
        raise ValueError("fixed-render runner scenarios differ from contract")
    script = enum(read(root, "battlefield/army/battalion_battle.gd"), "Role")
    native = enum(read(root, "native/independent_battle_core.hpp"), "Role")
    roles = c["roles"]
    if (len(roles) != len(script) or len(roles) != len(native)
        or {x["script"] for x in roles} != set(script) or {x["native"] for x in roles} != set(native)):
        raise ValueError("unregistered role")
    for x in roles:
        if script[x["script"]] != native[x["native"]] or x["kind"] not in {"combat", "reserved", "civilian", "boss"}:
            raise ValueError("role ABI or ownership mismatch: " + x["script"])
    families={(x["path"],x["enum"]) for x in c["skill_enums"]}
    required={("player/battle_weapons.gd","Weapon"),("combat/support_status.gd","Skill"),("battlefield/encounters/lord_mage.gd","Spell")}
    if not required<=families or len(families)!=len(c["skill_enums"]):
        raise ValueError("missing or duplicate skill family")
    for family in c["skill_enums"]:
        if list(enum(read(root,family["path"]),family["enum"]))!=family["values"]:
            raise ValueError("unregistered skill in "+family["path"])
        if not (root/"tests"/family["fixture"]).is_file():
            raise ValueError("missing skill fixture")
    names=re.search(r'const SPELL_NAMES\s*:?=\s*(\[[^]]+\])',read(root,"ui/skill_bar/battle_skill_bar.gd"))
    if not names or json.loads(names[1])!=c["hud_skills"]:
        raise ValueError("unregistered HUD skill")
    # This fixed reference deliberately exercises the existing combat role
    # set. A new role requires explicit fixture registration and review,
    # not silently rewriting the old workload.
    scale_source=read(root,"tests/engine6_content_scale_work.gd")
    match=re.search(r"var roles:=\[([^]]+)\]",scale_source)
    if not match or {x.strip().removeprefix("ROLE.") for x in match[1].split(",")}!={x["script"] for x in roles if x["kind"]=="combat"}:
        raise ValueError("combat role missing from scale workload")
    cases = [(x["units"], x["projectiles"]) for x in c["scale_cases"]]
    if cases != [(50,100),(100,500),(200,1000),(500,3000),(1000,5000)]:
        raise ValueError("missing scalability workload")
    return {"stages":len(stages),"scenarios":len(expected),"roles":len(roles),"scale_cases":len(cases),"skill_families":len(c["skill_enums"]),"hud_skills":len(c["hud_skills"])}


def compare_scale(reference, candidate, root=ROOT):
    """Stable fixed inputs/outputs; no wall-time or FPS decisions."""
    validate(root)
    contract=json.loads(read(root,"tools/engine6_content_contract.json"))
    expected=set()
    for c in contract["scale_cases"]:
        u,b=c["units"],c["projectiles"]
        expected.update({("units",u,0),("projectiles",50,b),("mixed",u,b)})
    def rows(data):
        if data.get("failures")!=0 or not data.get("checks"):
            raise ValueError("failed/incomplete scale fixture")
        out={}
        for r in data["rows"]:
            k=(r["axis"],r["units"],r["requested_projectiles"])
            if k in out or r["ticks"]!=30 or r["peak_bullets"]<k[2] or r["native_campaign"] is not True or r["centralized"] is not True:
                raise ValueError("invalid scale workload")
            for f in ("bullet_samples","projectile_candidate_samples","render_commands","transforms","buffer_reallocations"):
                if type(r[f]) is not int or r[f]<0:
                    raise ValueError("invalid scale work counter "+f)
            out[k]=r
        if set(out)!=expected:raise ValueError("missing scale workload")
        return out
    a,b=rows(reference),rows(candidate)
    issues=[]
    for k in sorted(expected):
        if any(a[k][f]!=b[k][f] for f in ("checksum","peak_bullets","bullet_samples")):
            issues.append(str(k)+": workload mismatch; preserve prior reference")
            continue
        for f in ("projectile_candidate_samples","render_commands","transforms","buffer_reallocations"):
            if b[k][f]>a[k][f]:
                issues.append(str(k)+": work regression "+f)
    return issues


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--scale-work")
    args=parser.parse_args()
    try:
        result = validate()
        if args.scale_work:
            ref=json.loads(read(ROOT,"report/engine6_evidence/engine6_scale_work_reference_v1.json"))
            candidate=json.loads(Path(args.scale_work).read_text(encoding="utf-8-sig"))
            issues=compare_scale(ref,candidate)
            for issue in issues:print("FAIL",issue)
            if issues:return 1
            result["scale_work_reference_checked"]=True
    except (ValueError, KeyError, TypeError, OSError, SyntaxError) as exc:
        print("FAIL content contract:", exc)
        return 1
    print("ENGINE6_CONTENT_CONTRACT", json.dumps(result, sort_keys=True))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())

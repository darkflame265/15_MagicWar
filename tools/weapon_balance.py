"""AI-oriented reproducible weapon diagnostics. No GUI, save writes or balance overrides."""
import argparse
import csv
import hashlib
import json
import re
import subprocess
import sys
from datetime import datetime, timezone
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SCENARIOS = ("single", "moving", "crowd")
WEAPONS = ["bolt"] + [f"beam_{i}" for i in range(1, 5)] + [f"shell_{i}" for i in range(1, 5)]
INPUTS = ("battlefield/arena.gd", "player/arcane_volley.gd", "player/arcane_beam.gd", "player/arcane_beam_field.gd", "player/arcane_shell.gd", "player/battle_weapons.gd", "player/run_items.gd", "player/soul_economy.gd", "battlefield/campaign_route.gd", "native/bullet_simulation.dll", "tests/weapon_dps_probe.gd", "tests/weapon_economy_probe.gd")

def digest(p):
    return hashlib.sha256(p.read_bytes()).hexdigest()

def run_probe(script, args, folder, name, expected_rows):
    log = folder / (name + ".log")
    cmd = [sys.executable, str(ROOT / "tools/run_quiet.py"), "--low-priority", "--timeout", "120", "--log", str(log), "godot", "--", "--script", f"res://tests/{script}.gd", "--", *map(str, args)]
    result = subprocess.run(cmd, cwd=ROOT, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, encoding="utf-8", errors="replace")
    if result.returncode:
        raise RuntimeError(f"probe failed: {log}\n{result.stdout[-3000:]}")
    log_text = log.read_text(encoding="utf-8", errors="replace")
    matches = re.findall(r"^WEAPON_(?:DPS|ECONOMY) rows=\d+(?: failures=\d+)? path=(.+)$", log_text, re.M)
    if len(matches) != 1 or re.search(r"(?:SCRIPT ERROR|ERROR:)", log_text):
        raise RuntimeError(f"invalid probe receipt: {log}")
    path = Path(matches[0].strip()).resolve()
    if not path.is_relative_to(ROOT / "performance_reports/test_user_data"):
        raise RuntimeError("refusing non-isolated output")
    payload = json.loads(path.read_text(encoding="utf-8"))
    if payload["failures"] or len(payload["rows"]) != expected_rows:
        raise RuntimeError(f"incomplete results: {path}")
    (folder / (name + ".json")).write_text(json.dumps(payload, indent=2), encoding="utf-8")
    return payload

def csv_write(path, rows):
    with path.open("w", newline="", encoding="utf-8") as out:
        w = csv.DictWriter(out, fieldnames=list(rows[0])); w.writeheader(); w.writerows(rows)

def dps_summary(rows):
    result = []
    for scenario in sorted({x["scenario"] for x in rows}):
        for weapon in range(9):
            group = [x for x in rows if x["scenario"] == scenario and x["weapon"] == weapon]
            for c,s in [(0,0),(2,2),(4,4)]:
                values = [x for x in group if x["circles"] == c and x["speed"] == s]
                if values:
                    result.append({"scenario":scenario,"weapon":WEAPONS[weapon],"circles":c,"speed":s,"seeds":len(values),"dps":round(sum(x["dps"] for x in values)/len(values),3),"primary_dps":round(sum(x["primary_dps"] for x in values)/len(values),3)})
    return result

def compare(old, new):
    keys = ("scenario", "seed", "ticks", "weapon", "circles", "speed")
    index = {tuple(x[k] for k in keys):x for x in old}
    if len(index) != len(old) or set(index) != {tuple(x[k] for k in keys) for x in new} or len(new)!=len(old):
        raise ValueError("comparison requires identical fixture keys and duration")
    return [dict(**{k:x[k] for k in keys}, old_dps=index[tuple(x[k] for k in keys)]["dps"],new_dps=x["dps"],delta_dps=x["dps"]-index[tuple(x[k] for k in keys)]["dps"]) for x in new]

def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("mode",choices=["dps","economy","all"])
    p.add_argument("--scenario",choices=[*SCENARIOS,"all"],default="all")
    p.add_argument("--seed",type=int,action="append")
    p.add_argument("--seconds",type=int,default=10,choices=range(2,61),metavar="2..60")
    p.add_argument("--smoke",action="store_true")
    p.add_argument("--samples",type=int,default=1000)
    p.add_argument("--out",type=Path)
    p.add_argument("--compare",type=Path,help="previous dps.json, identical settings required")
    a=p.parse_args()
    if not 1<=a.samples<=10000:p.error("samples must be 1..10000")
    seeds=a.seed or [1731]
    if len(set(seeds))!=len(seeds) or len(seeds)>8:p.error("one to eight distinct seeds")
    folder=(a.out or ROOT/"performance_reports/weapon_balance"/datetime.now(timezone.utc).strftime("%Y%m%dT%H%M%S%fZ")).resolve()
    if not folder.is_relative_to(ROOT/"performance_reports"):p.error("output must be inside performance_reports")
    folder.mkdir(parents=True,exist_ok=False)
    hashes={n:digest(ROOT/n) for n in INPUTS}
    revision=subprocess.check_output(["git","rev-parse","HEAD"],cwd=ROOT,text=True).strip()
    manifest={"schema":1,"revision":revision,"inputs_sha256":hashes,"settings":vars(a)|{"out":str(folder),"compare":str(a.compare) if a.compare else None,"seed":seeds},"complete":False}
    def write_manifest(): (folder/"manifest.json").write_text(json.dumps(manifest,indent=2,default=str),encoding="utf-8")
    write_manifest()
    if a.mode in ("dps","all"):
        rows=[];builds=set()
        for scenario in SCENARIOS if a.scenario=="all" else [a.scenario]:
            for seed in seeds:
                payload=run_probe("weapon_dps_probe",[scenario,seed,a.seconds*60,"smoke" if a.smoke else "all"],folder,f"{scenario}_{seed}",12 if a.smoke else 225)
                rows.extend(payload["rows"]);builds.add(payload["native_build_id"])
        if len(builds)!=1:raise RuntimeError("native build changed during measurement")
        manifest["native_build_id"]=next(iter(builds))
        (folder/"dps.json").write_text(json.dumps(rows,indent=2),encoding="utf-8")
        csv_write(folder/"dps.csv",rows)
        csv_write(folder/"dps_summary.csv",dps_summary(rows))
        if a.compare:csv_write(folder/"dps_comparison.csv",compare(json.loads(a.compare.read_text(encoding="utf-8")),rows))
        print(f"DPS rows={len(rows)} native={manifest['native_build_id']}")
    if a.mode in ("economy","all"):
        payload=run_probe("weapon_economy_probe",[a.samples],folder,"economy",48)
        csv_write(folder/"economy.csv",payload["rows"])
        print(f"ECONOMY rows={len(payload['rows'])}")
    if any(digest(ROOT/n)!=h for n,h in hashes.items()):raise RuntimeError("source or native DLL changed during measurement")
    manifest["complete"]=True
    write_manifest()
    print(folder)

if __name__=="__main__":main()

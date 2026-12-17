"""Serial, low-priority functional checks; never run GUI or benchmarks."""
import hashlib
import json
import os
from pathlib import Path
import re
import subprocess
import sys
from datetime import datetime

ROOT = Path(__file__).resolve().parents[1]
SUITES = (
    ("reaper_corridor_test", ("--test-reaper-arrival",), r"REAPER_CORRIDOR checks=(\d+) failures=0"),
    ("engine6_persistence_arsenal_test", ("--skip-prologue",), r"PERSISTENCE_ARSENAL checks=(\d+) failures=0"),
    ("game_settings_test", (), r"SETTINGS FAILURES: 0"),
    ("engine6_campaign_input_profile_test", ("--skip-prologue",), r"CAMPAIGN_INPUT_PROFILE checks=(\d+) failures=0"),
    ("engine6_default_route_test", (), r"ENGINE6_DEFAULT_ROUTE checks=(\d+) failures=0"),
    ("engine6_handoff_terminal_test", ("--skip-prologue",), r"HANDOFF_TERMINAL checks=(\d+) failures=0"),
    ("engine6_special_encounters_test", ("--engine5-playtest",), r"ENGINE6_SPECIAL_ENCOUNTERS checks=(\d+) failures=0"),
    ("unit_inspection_test", (), r"UNIT_INSPECTION checks=(\d+) failures=0"),
    ("player_dash_direction_test", (), r"PLAYER_DASH_DIRECTION checks=(\d+) failures=0"),
    ("stage_exit_zone_test", (), r"PASS stage exit dwell and route selection"),
    ("development_map_menu_test", ("--dev-maps",), r"DEVELOPMENT MENU FAILURES: 0"),
)

def profile_state():
    data = Path(os.environ["APPDATA"]) / "Godot" / "app_userdata" / "15_MagicWar"
    state = {}
    for name in ("settings.cfg", "battle_unlocks.cfg", "development_map.cfg"):
        file = data / name
        state[name] = None
        if file.is_file():
            state[name] = {"sha256":hashlib.sha256(file.read_bytes()).hexdigest(),
                           "mtime_ns":file.stat().st_mtime_ns}
    return state

def main():
    if os.name != "nt":
        print("This isolated light-check runner is currently supported on Windows only.")
        return 2
    before = profile_state()
    run_id = datetime.now().strftime("%Y%m%d_%H%M%S_%f")
    directory = ROOT / "performance_reports" / "light_checks" / run_id
    directory.mkdir(parents=True)
    results = []
    for name, args, marker in SUITES:
        log = directory / (name + ".log")
        cmd = [
            sys.executable, str(ROOT / "tools/run_quiet.py"),
            "--low-priority", "--timeout", "45", "--log", str(log),
            "godot", "--", "--script", f"res://tests/{name}.gd", "--quit-after", "2400",
        ]
        if args:
            cmd.extend(["--", *args])
        proc = subprocess.run(cmd, cwd=ROOT, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                              creationflags=subprocess.CREATE_NO_WINDOW | subprocess.BELOW_NORMAL_PRIORITY_CLASS)
        raw = log.read_text(encoding="utf-8", errors="replace") if log.is_file() else ""
        match = re.search(r"^" + marker + r"\s*$", raw, re.M)
        data = re.search(r"^ISOLATED_USER_DATA (.+)$", raw, re.M)
        errors = bool(re.search(r"(?m)^\s*(?:SCRIPT ERROR:|ERROR:|FAIL(?:\s|$)|TIMEOUT:)", raw))
        passed = proc.returncode == 0 and match is not None and data is not None and not errors
        result = {"suite":name, "passed":passed, "exit":proc.returncode,
                  "checks":int(match.group(1)) if match and match.lastindex else None,
                  "pass_lines":len(re.findall(r"^PASS ",raw,re.M)),
                  "log":str(log.relative_to(ROOT)), "user_data":data.group(1).strip() if data else None}
        results.append(result)
        print(("PASS " if passed else "FAIL ") + name, flush=True)
        if not passed:
            print(proc.stdout.decode("utf-8", errors="replace")[-2500:], flush=True)
            break
    after = profile_state()
    unique_dirs = {r["user_data"] for r in results}
    hashes_unchanged = all((before[k] or {}).get("sha256") == (after[k] or {}).get("sha256") for k in before)
    unchanged = before == after
    ok = (len(results) == len(SUITES) and all(r["passed"] for r in results)
          and unchanged and len(unique_dirs) == len(results))
    summary = {"passed":ok, "live_profile_hashes_unchanged":hashes_unchanged, "live_profile_metadata_unchanged":unchanged,
               "separate_test_dirs":len(unique_dirs)==len(results),
               "suites":results}
    (directory / "summary.json").write_text(json.dumps(summary,indent=2)+"\n",encoding="utf-8")
    print("LIGHT_CHECKS",json.dumps(summary),flush=True)
    return 0 if ok else 1

if __name__ == "__main__":
    sys.exit(main())

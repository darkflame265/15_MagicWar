"""Serial, low-priority functional checks; never run GUI or benchmarks."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import re
import subprocess
import sys
from datetime import datetime

if __package__:
    from . import run_quiet
else:
    import run_quiet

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
    ("stage_exit_zone_test", (), r"STAGE_EXIT_ZONE checks=(\d+) failures=0"),
    ("development_map_menu_test", ("--dev-maps",), r"DEVELOPMENT MENU FAILURES: 0"),
)

# --all preserves the original light suite. Targeted checks are opt-in.
LIGHT = {name.removesuffix("_test"): (name, args, marker) for name, args, marker in SUITES}
CHECKS = {**LIGHT,
    "contact": ("troop_contact_test", (), r"TROOP_CONTACT failures=0"),
    "raise": ("engine6_local_raise_test", (), r"LOCAL_RAISE_TEST checks=(\d+) failures=0"),
    "owner": ("engine6_default_route_test", ("--require-native-owner",), r"ENGINE6_DEFAULT_ROUTE checks=(\d+) failures=0"),
}
ERROR_LINE = re.compile(r"(?m)^[ \t]*(?:SCRIPT ERROR:|ERROR:|FAIL(?:\s|$)|TIMEOUT:).*")


def selection(argv):
    parser = argparse.ArgumentParser(description=__doc__, allow_abbrev=False)
    parser.add_argument("checks", nargs="*", help="check names from --list, in order")
    parser.add_argument("--list", action="store_true", help="show available checks without running Godot")
    parser.add_argument("--all", action="store_true", help="run the original 11 light checks only")
    opts = parser.parse_args(argv)
    if sum([opts.list, opts.all, bool(opts.checks)]) != 1:
        parser.error("choose specific checks, --list or --all")
    if opts.list:
        return []
    names = list(LIGHT) if opts.all else list(dict.fromkeys(opts.checks))
    for name in names:
        if name not in CHECKS:
            parser.error(f"unknown check {name!r}; use --list")
    if "owner" in names and "engine6_default_route" in names:
        parser.error("choose one default route mode")
    if run_quiet.play_mode():
        for key in names:
            script = CHECKS[key][0]
            try:
                run_quiet.concurrent_guard("godot", godot_args(key, True), False, True)
            except ValueError as exc:
                parser.error(f"{script}: {exc}")
    return names


def godot_args(key, concurrent):
    name, args, _ = CHECKS[key]
    command = ["--script", f"res://tests/{name}.gd"]
    if not concurrent:
        command.extend(["--quit-after", "4800" if key == "owner" else "2400"])
    if args:
        command.extend(["--", *args])
    return command


def failure_reason(key, raw, code, isolated, match):
    error = ERROR_LINE.search(raw)
    if error:
        return error.group().strip()[:180]
    if code:
        return f"runner exit {code}"
    if not isolated:
        return "missing isolated user data"
    if key == "owner" and not re.search(r"^NATIVE_OWNERSHIP_GATE maps=7 failures=0\s*$", raw, re.M):
        return "missing strict ownership result"
    if not match or (match.lastindex and int(match.group(1)) == 0):
        return "missing completion marker or zero checks"
    return ""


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

def main(argv=None):
    keys = selection(argv)
    if not keys:
        for key, (name, args, _) in CHECKS.items():
            print(key, name + ".gd", *args)
        return 0
    if os.name != "nt":
        print("This isolated light-check runner is currently supported on Windows only.")
        return 2
    before = profile_state()
    run_id = datetime.now().strftime("%Y%m%d_%H%M%S_%f")
    directory = ROOT / "performance_reports" / "light_checks" / run_id
    directory.mkdir(parents=True)
    results = []
    for key in keys:
        name, _, marker = CHECKS[key]
        log = directory / (name + ".log")
        cmd = [
            sys.executable, str(ROOT / "tools/run_quiet.py"),
            "--low-priority", "--timeout", "45", "--log", str(log),
            "godot", "--", *godot_args(key, run_quiet.play_mode()),
        ]
        proc = subprocess.run(cmd, cwd=ROOT, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                              creationflags=subprocess.CREATE_NO_WINDOW | subprocess.BELOW_NORMAL_PRIORITY_CLASS)
        raw = log.read_text(encoding="utf-8", errors="replace") if log.is_file() else ""
        match = re.search(r"^" + marker + r"\s*$", raw, re.M)
        data = re.search(r"^ISOLATED_USER_DATA (.+)$", raw, re.M)
        reason = failure_reason(key, raw, proc.returncode, data, match)
        passed = not reason
        result = {"key":key, "reason":reason, "suite":name, "passed":passed, "exit":proc.returncode,
                  "checks":int(match.group(1)) if match and match.lastindex else None,
                  "pass_lines":len(re.findall(r"^PASS ",raw,re.M)),
                  "log":str(log.relative_to(ROOT)), "user_data":data.group(1).strip() if data else None}
        results.append(result)
        print(("PASS " if passed else "FAIL ") + name, flush=True)
        if not passed:
            print(reason, flush=True)
            if not raw:
                (directory / "runner.log").write_bytes(proc.stdout)
                print(proc.stdout.decode("utf-8", errors="replace").strip()[-180:])
            break
    after = profile_state()
    unique_dirs = {r["user_data"] for r in results}
    hashes_unchanged = all((before[k] or {}).get("sha256") == (after[k] or {}).get("sha256") for k in before)
    unchanged = before == after
    ok = (len(results) == len(keys) and all(r["passed"] for r in results)
          and unchanged and len(unique_dirs) == len(results))
    summary = {"requested":keys, "passed":ok, "live_profile_hashes_unchanged":hashes_unchanged, "live_profile_metadata_unchanged":unchanged,
               "separate_test_dirs":len(unique_dirs)==len(results),
               "suites":results}
    (directory / "summary.json").write_text(json.dumps(summary,indent=2)+"\n",encoding="utf-8")
    if not unchanged:
        print("FAIL live profile changed")
    if len(unique_dirs) != len(results):
        print("FAIL reused test directory")
    print("LIGHT_CHECKS", "PASS" if ok else "FAIL", f"{sum(r['passed'] for r in results)}/{len(keys)}",
          (directory / "summary.json").relative_to(ROOT), flush=True)
    return 0 if ok else 1

if __name__ == "__main__":
    sys.exit(main())

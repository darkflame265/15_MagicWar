"""Run one isolated rendered Engine 6 validation and compare its fresh evidence."""
import argparse
import json
from pathlib import Path
import subprocess
import sys

from check_engine6_performance import check, load
from audit_resource_dependencies import inventory, export_conflicts
from audit_runtime_assets import tracked

ROOT = Path(__file__).resolve().parents[1]


def evidence_from_log(log, root=ROOT):
    # run_quiet logs the newly-created APPDATA for each run. Never inspect
    # the live user directory or select an arbitrary previous evidence file.
    lines = Path(log).read_text(encoding="utf-8", errors="replace").splitlines()
    prefixes = [line[len("ISOLATED_USER_DATA "):] for line in lines
                if line.startswith("ISOLATED_USER_DATA ")]
    if len(prefixes) != 1:
        raise ValueError("expected one isolated user data path")
    data = Path(prefixes[0]).resolve()
    allowed = (Path(root) / "performance_reports/test_user_data").resolve()
    if not data.is_relative_to(allowed):
        raise ValueError("evidence path is outside isolated test data")
    result = data / "engine6_depth_extension.json"
    if not result.is_file():
        raise ValueError("missing fresh rendered evidence")
    obj = json.loads(result.read_text(encoding="utf-8"))
    if obj.get("complete") is not True or obj.get("rendered_failed") is not False:
        raise ValueError("incomplete or failed rendered fixture")
    return result


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--baseline", required=True)
    parser.add_argument("--require-target", action="store_true")
    parser.add_argument("--log", default="performance_reports/quiet/engine6_gate.log")
    parser.add_argument("--timeout", type=int, default=200)
    parser.add_argument("--existing-log", help="validate a completed isolated run instead of launching a GUI")
    opt = parser.parse_args()
    try:
        base = load(ROOT / opt.baseline)
        log = ROOT / (opt.existing_log or opt.log)
        if not opt.existing_log:
            conflicts = export_conflicts(inventory(ROOT, tracked(ROOT)),
                (ROOT / "export_presets.cfg").read_text(encoding="utf-8-sig"))
            if conflicts:
                for path in conflicts:
                    print("FAIL export excludes project dependency:", path)
                return 1
            command = [sys.executable, str(ROOT / "tools/run_quiet.py"),
                       "--allow-gui", "--timeout", str(opt.timeout),
                       "--log", str(log), "godot", "--",
                       "--rendering-method", "gl_compatibility",
                       "--script", "res://tests/engine6_depth_extension_profile.gd",
                       "--", "--dev-maps"]
            result = subprocess.run(command, cwd=ROOT, check=False)
            if result.returncode:
                print(f"Rendered fixture failed: {result.returncode}")
                return result.returncode
        current = evidence_from_log(log)
        issues = check(base, load(current), opt.require_target)
        for issue in issues:
            print("FAIL", issue)
        print(f"Engine 6 gate: {len(issues)} issue(s); evidence: {current}")
        return int(bool(issues))
    except (ValueError, KeyError, OSError, TypeError) as exc:
        parser.error(str(exc))


if __name__ == "__main__":
    raise SystemExit(main())

"""Run one isolated rendered Engine 6 validation and compare its fresh evidence."""
import argparse
import json
import re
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


def verify_native_ownership_log(log):
    lines = Path(log).read_text(encoding="utf-8", errors="replace").splitlines()
    if any("SCRIPT ERROR" in line or "ERROR:" in line or line.startswith("FAIL ") for line in lines):
        raise ValueError("native ownership fixture reported an error")
    markers = [line for line in lines if line.startswith("NATIVE_OWNERSHIP_GATE ")]
    if markers != ["NATIVE_OWNERSHIP_GATE maps=7 failures=0"]:
        raise ValueError("native ownership not verified for all seven normal campaign maps")


def verify_unit_fx_log(log):
    lines = Path(log).read_text(encoding="utf-8", errors="replace").splitlines()
    if any("SCRIPT ERROR" in line or "ERROR:" in line or line.startswith("FAIL ") for line in lines):
        raise ValueError("native unit FX fixture reported an error")
    markers = [line for line in lines if line.startswith("UNIT_FX checks=")]
    result = re.fullmatch(r"UNIT_FX checks=(\d+) failures=0 rendered=true", markers[0]) if len(markers)==1 else None
    if result is None or int(result[1]) < 314:
        raise ValueError("missing rendered native unit FX acceptance")


def verify_compact_buffer_log(log):
    lines = Path(log).read_text(encoding="utf-8", errors="replace").splitlines()
    if any("SCRIPT ERROR" in line or "ERROR:" in line or line.startswith("FAIL ") for line in lines):
        raise ValueError("compact buffer fixture reported an error")
    markers = [line for line in lines if line.startswith("COMPACT_BUFFER_TEST checks=")]
    result = re.fullmatch(r"COMPACT_BUFFER_TEST checks=(\d+) failures=0 rendered=true", markers[0]) if len(markers)==1 else None
    if result is None or int(result[1]) < 437:
        raise ValueError("missing rendered compact buffer acceptance")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--baseline", required=True)
    parser.add_argument("--work-reference", help="optional independent fixed-work preflight; never replaces rendered gate")
    parser.add_argument("--require-target", action="store_true")
    parser.add_argument("--log", default="performance_reports/quiet/engine6_gate.log")
    parser.add_argument("--timeout", type=int, default=200)
    parser.add_argument("--existing-log", help="validate a completed isolated run instead of launching a GUI")
    opt = parser.parse_args()
    try:
        base = load(ROOT / opt.baseline)
        log = ROOT / (opt.existing_log or opt.log)
        if opt.existing_log and opt.work_reference:
            raise ValueError("historical evidence cannot certify current work cost")
        if opt.existing_log and opt.require_target:
            raise ValueError("historical rendered evidence cannot certify the current default owner or final target")
        if not opt.existing_log:
            # Fail before any rendered benchmark if a feature silently
            # bypasses the production C++ engine. No diagnostic mode flags.
            owner_log = log.with_name(log.stem + "_native_owner.log")
            owner_command = [sys.executable, str(ROOT / "tools/run_quiet.py"),
                             "--low-priority", "--timeout", "45",
                             "--log", str(owner_log), "godot", "--",
                             "--script", "res://tests/engine6_default_route_test.gd",
                             "--quit-after", "4800", "--", "--require-native-owner"]
            owner = subprocess.run(owner_command, cwd=ROOT, check=False)
            if owner.returncode:
                print("FAIL current default native ownership gate; rendered validation blocked")
                return 1
            verify_native_ownership_log(owner_log)
            if opt.work_reference:
                import tempfile
                output = tempfile.mkdtemp(prefix="work_preflight_",dir=ROOT/"performance_reports")
                # Work runner requires a fresh directory and refuses overwrites.
                Path(output).rmdir()
                command = [sys.executable,str(ROOT/"tools/run_engine6_work_cost.py"),
                           "--output",output,"--reference",opt.work_reference]
                work=subprocess.run(command,cwd=ROOT,check=False)
                if work.returncode:
                    print("FAIL current fixed-work preflight; rendered validation blocked")
                    return work.returncode

            conflicts = export_conflicts(inventory(ROOT, tracked(ROOT)),
                (ROOT / "export_presets.cfg").read_text(encoding="utf-8-sig"))
            if conflicts:
                for path in conflicts:
                    print("FAIL export excludes project dependency:", path)
                return 1
            fx_log = log.with_name(log.stem + "_unit_fx.log")
            fx_command = [sys.executable, str(ROOT / "tools/run_quiet.py"),
                          "--allow-gui", "--timeout", "50", "--log", str(fx_log),
                          "godot", "--", "--rendering-method", "gl_compatibility",
                          "--script", "res://tests/engine6_unit_fx_test.gd"]
            fx = subprocess.run(fx_command, cwd=ROOT, check=False)
            if fx.returncode:
                print("FAIL native unit FX rendered gate")
                return fx.returncode
            verify_unit_fx_log(fx_log)
            buffer_log = log.with_name(log.stem + "_compact_buffer.log")
            buffer_command = [sys.executable,str(ROOT/"tools/run_quiet.py"),"--allow-gui","--timeout","70","--log",str(buffer_log),
                              "godot","--","--rendering-method","gl_compatibility","--script","res://tests/engine6_compact_buffer_visual_test.gd"]
            buffer_result=subprocess.run(buffer_command,cwd=ROOT,check=False)
            if buffer_result.returncode:return buffer_result.returncode
            verify_compact_buffer_log(buffer_log)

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
        if opt.existing_log:
            print("Historical evidence comparison only; current native ownership is not certified.")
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

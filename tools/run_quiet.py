"""Run MagicWar validation without opening child console windows."""
import argparse
import os
from pathlib import Path
import shutil
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[1]

def main():
    sys.stdout.reconfigure(errors="backslashreplace")
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--log", required=True)
    parser.add_argument("--timeout", type=float, default=600)
    parser.add_argument("--allow-gui", action="store_true")
    parser.add_argument("--low-priority", action="store_true", help="Windows below-normal priority for concurrent gameplay")
    parser.add_argument("--jobs", type=int, default=None, help="SCons jobs (default 4, or 1 with --low-priority)")
    parser.add_argument("mode", choices=["build", "godot", "exec"])
    parser.add_argument("args", nargs=argparse.REMAINDER)
    opt = parser.parse_args()
    if opt.jobs is not None and opt.jobs < 1:
        parser.error("--jobs must be positive")
    if opt.low_priority and opt.allow_gui:
        parser.error("--low-priority mode does not permit GUI runs")
    jobs = opt.jobs if opt.jobs is not None else (1 if opt.low_priority else 4)
    args = opt.args[1:] if opt.args[:1] == ["--"] else opt.args
    env = os.environ.copy()
    if opt.mode == "build":
        env.setdefault("MAGICWAR_GODOT_CPP", str(Path(env["LOCALAPPDATA"]) / "Temp/MagicWar-legion-godot-cpp-45"))
        exe = shutil.which("scons")
        if not exe:
            parser.error("scons not found")
        cmd = [exe, "-C", "native", "platform=windows", "target=template_release", "arch=x86_64", "build_profile=" + (ROOT / "native/build_profile.json").as_posix(), f"-j{jobs}", *args]
    elif opt.mode == "godot":
        default = Path.home() / "Downloads/Godot_v4.7.2-stable_win64.exe/Godot_v4.7.2-stable_win64_console.exe"
        exe = env.get("MAGICWAR_GODOT", str(default))
        if not Path(exe).is_file():
            parser.error("Set MAGICWAR_GODOT to the Godot console executable")
        cmd = [exe, *([] if opt.allow_gui else ["--headless"]), "--path", str(ROOT), *args]
    else:
        if not args:
            parser.error("exec requires executable")
        cmd = [shutil.which(args[0]) or args[0], *args[1:]]
    log = ROOT / opt.log
    log.parent.mkdir(parents=True, exist_ok=True)
    flags = subprocess.CREATE_NO_WINDOW if os.name == "nt" else 0
    if opt.low_priority and os.name == "nt":
        flags |= subprocess.BELOW_NORMAL_PRIORITY_CLASS
    with log.open("wb") as output:
        output.write((repr(cmd) + "\n").encode())
        output.flush()
        try:
            code = subprocess.run(cmd, cwd=ROOT, env=env, stdin=subprocess.DEVNULL, stdout=output, stderr=subprocess.STDOUT, creationflags=flags, timeout=opt.timeout).returncode
        except subprocess.TimeoutExpired:
            output.write(b"\nTIMEOUT: direct child terminated\n")
            code = 124
        except OSError as exc:
            output.write(str(exc).encode("utf-8", errors="replace"))
            code = 1
    with log.open("rb") as output:
        output.seek(max(0, log.stat().st_size - 16000))
        print(output.read().decode("utf-8", errors="replace"))
    print(f"Quiet run exit={code}, log={log}")
    return code

if __name__ == "__main__":
    sys.exit(main())

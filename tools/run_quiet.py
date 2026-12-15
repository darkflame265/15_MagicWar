"""Run MagicWar validation without opening child console windows."""
import argparse
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[1]

# Local machine preference, never shipped in game/export or Git.
PLAY_MARKER = ROOT / "performance_reports" / "ai_concurrent_play.lock"
SHORT_SCRIPTS = frozenset({
    "engine6_ai_accelerated.gd", "engine6_health_style_test.gd",
    "engine6_shield_term_test.gd", "engine6_local_raise_test.gd",
    "engine7_packet_test.gd",
})

def play_mode():
    return PLAY_MARKER.exists()

def set_play_mode(enabled):
    if enabled:
        PLAY_MARKER.parent.mkdir(parents=True, exist_ok=True)
        PLAY_MARKER.touch(exist_ok=True)
    else:
        PLAY_MARKER.unlink(missing_ok=True)

def concurrent_guard(mode, args, allow_gui, low_priority):
    """Permit only bounded, quiet validation when the user is playing."""
    if mode != "godot" or allow_gui or not low_priority:
        raise ValueError("concurrent play: only short low-priority headless Godot checks")
    engine = args[:args.index("--")] if "--" in args else args
    script_args=engine.copy()
    if script_args.count("--check-only")>1:
        raise ValueError("concurrent play: duplicate check-only flag")
    if "--check-only" in script_args:script_args.remove("--check-only")
    if len(script_args)==2 and script_args[0]=="--script":
        script=script_args[1]
    elif len(script_args)==1 and script_args[0].startswith("--script="):
        script=script_args[0].split("=",1)[1]
    else:
        raise ValueError("concurrent play: only a single test script and optional check-only")
    if not script.startswith("res://tests/") or not script.endswith(".gd") or any(x in script.removeprefix("res://tests/") for x in ("/","\\","..",":")):
        raise ValueError("concurrent play: invalid project test script")
    scripts=[script]
    if "--check-only" in engine:
        if "--" in args:raise ValueError("concurrent play: check-only accepts no user arguments")
        return
    if scripts[0].removeprefix("res://tests/") not in SHORT_SCRIPTS:
        raise ValueError("concurrent play: test not in short allowlist; use --check-only")
    if scripts[0].endswith("/engine6_ai_accelerated.gd"):
        user=args[args.index("--")+1:] if "--" in args else []
        stages=[a.split("=",1)[1] for a in user if a.startswith("--stage=")]
        ticks=[a.split("=",1)[1] for a in user if a.startswith("--ticks=")]
        if len(stages)!=1 or stages[0] not in ("forest","entrance","village","gate","courtyard","hall","boss1","boss2") or len(ticks)!=1 or not ticks[0].isdigit() or not 60<=int(ticks[0])<=120 or any(not (a.startswith(("--stage=","--ticks=")) or a in ("--dev-maps","--work-counts")) for a in user):
            raise ValueError("concurrent play: one stage, 60..120 ticks, no repeat")
    elif "--" in args:raise ValueError("concurrent play: short fixture accepts no user arguments")

def godot_command(exe, args, allow_gui=False):
    engine=args[:args.index("--")] if "--" in args else args
    if any(a.split("=",1)[0]=="--audio-driver" for a in engine):
        raise ValueError("quiet runner always uses Dummy audio; audio override prohibited")
    return [exe, *([] if allow_gui else ["--headless"]), "--audio-driver", "Dummy", "--path", str(ROOT), *args]

def main():
    sys.stdout.reconfigure(errors="backslashreplace")
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--log", required=True)
    parser.add_argument("--timeout", type=float, default=600)
    parser.add_argument("--allow-gui", action="store_true")
    parser.add_argument("--low-priority", action="store_true", help="Windows below-normal priority for concurrent gameplay")
    parser.add_argument("--jobs", type=int, default=None, help="SCons jobs (default 4, or 1 with --low-priority)")
    parser.add_argument("--isolate-user-data", action="store_true", help="Use a unique Windows APPDATA directory for Godot (automatic for project test scripts and low-priority Godot)")
    parser.add_argument("mode", choices=["build", "godot", "exec"])
    parser.add_argument("args", nargs=argparse.REMAINDER)
    opt = parser.parse_args()
    if opt.jobs is not None and opt.jobs < 1:
        parser.error("--jobs must be positive")
    if opt.low_priority and opt.allow_gui:
        parser.error("--low-priority mode does not permit GUI runs")
    jobs = opt.jobs if opt.jobs is not None else (1 if opt.low_priority else 4)
    args = opt.args[1:] if opt.args[:1] == ["--"] else opt.args
    concurrent=play_mode()
    if concurrent:
        try:concurrent_guard(opt.mode,args,opt.allow_gui,opt.low_priority)
        except ValueError as exc:parser.error(str(exc))
        opt.timeout=min(opt.timeout,15)
    env = os.environ.copy()
    isolated_data = None
    if opt.low_priority and jobs != 1:
        parser.error("low-priority builds must use one job")
    if opt.isolate_user_data and opt.mode != "godot":
        parser.error("--isolate-user-data requires godot mode")
    if opt.mode == "build":
        if opt.low_priority and any(a.startswith("-j") or a.startswith("--jobs") for a in args):
            parser.error("use the runner's single-job limit in low-priority mode")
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
        is_test = any(
            a.replace("\\", "/").startswith("res://tests/")
            or a.replace("\\", "/").startswith("--script=res://tests/")
            for a in args
        )
        if opt.low_priority:
            # Do not permit arguments that bypass the headless/no-benchmark policy.
            forbidden = {"--editor", "-e", "--project-manager", "-p", "--display-driver", "--path", "--benchmark", "--profiling"}
            if any(a.split("=", 1)[0] in forbidden or a.startswith(("--combat-profile", "--campaign-profile", "--war-")) for a in args):
                parser.error("low-priority Godot mode does not permit editor/display/benchmark overrides")
        if opt.isolate_user_data or opt.low_priority or is_test:
            if os.name != "nt":
                parser.error("isolated Godot user data is currently verified on Windows only")
            parent = ROOT / "performance_reports" / "test_user_data"
            parent.mkdir(parents=True, exist_ok=True)
            isolated_data = Path(tempfile.mkdtemp(prefix="godot_", dir=parent))
            env["APPDATA"] = str(isolated_data)
            env["MAGICWAR_TEST_USER_DIR"] = str(isolated_data / "Godot" / "app_userdata" / "15_MagicWar")
        try:cmd = godot_command(exe,args,opt.allow_gui)
        except ValueError as exc:parser.error(str(exc))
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
        if opt.mode=="godot":
            output.write(("QUIET_POLICY audio=Dummy concurrent="+str(concurrent).lower()+"\n").encode())
        if isolated_data is not None:
            output.write(("ISOLATED_USER_DATA " + env["MAGICWAR_TEST_USER_DIR"] + "\n").encode())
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
    if isolated_data is not None:
        print("Isolated Godot user data:", env["MAGICWAR_TEST_USER_DIR"])
    print(f"Quiet run exit={code}, log={log}")
    return code

if __name__ == "__main__":
    sys.exit(main())

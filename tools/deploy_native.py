"""Build, verify and deploy a Windows native DLL without stopping Godot."""
import argparse
import hashlib
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import time

ROOT = Path(__file__).resolve().parents[1]
NATIVE = ROOT / "native"
CACHE = NATIVE / ".objects"
LIVE = NATIVE / "bullet_simulation.dll"
CANDIDATE = CACHE / "deploy_candidate" / LIVE.name
LOGS = ROOT / "performance_reports" / "quiet"
FLAGS = subprocess.CREATE_NO_WINDOW | subprocess.BELOW_NORMAL_PRIORITY_CLASS if os.name == "nt" else 0

def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()

def source_id():
    files = sorted(p for p in NATIVE.iterdir() if p.is_file() and (p.suffix in (".cpp", ".hpp", ".h") or p.name in ("SConstruct", "build_profile.json", "bullet_simulation.gdextension")))
    h = hashlib.sha256()
    for p in files:
        h.update(p.name.encode() + b"\0" + p.read_bytes() + b"\0")
    return h.hexdigest()

def write_if_changed(path, data):
    if not path.exists() or path.read_bytes() != data:
        path.write_bytes(data)

def run(cmd, log, timeout, env=None):
    with log.open("wb") as stream:
        result = subprocess.run(cmd, cwd=ROOT, env=env, stdin=subprocess.DEVNULL, stdout=stream, stderr=subprocess.STDOUT, creationflags=FLAGS, timeout=timeout)
    output = log.read_text(encoding="utf-8", errors="replace")
    print(output[-6000:], flush=True)
    if result.returncode:
        raise RuntimeError(f"command failed: {result.returncode}; {log}")
    return output

PROBE = """extends SceneTree
func _initialize() -> void:
    call_deferred("run")
func fail(message: String) -> void:
    printerr(message)
    quit(1)
func run() -> void:
    if not ClassDB.class_exists("IndependentBattleHost"):
        fail("native class missing")
        return
    var h = ClassDB.instantiate("IndependentBattleHost")
    var expected := OS.get_cmdline_user_args()[0]
    if not h.has_method("native_build_id") or h.call("native_build_id") != expected:
        fail("wrong loaded build")
        return
    if not h.has_method("campaign_set_mage_projectiles"):
        fail("mage API missing")
        return
    if not h.setup(PackedInt64Array([1,2]),PackedVector2Array([Vector2(600,500),Vector2(900,500)]),PackedVector2Array([Vector2.LEFT,Vector2.LEFT]),PackedFloat64Array([1,4,0,0,0,96,20,96,1,1,0,6,1,0,1,500,14,500,1,1]),Rect2(0,0,2000,1200),false,false,true,true):
        fail("knight fixture setup failed")
        return
    h.campaign_player_init(Vector2(200,500),200,14)
    h.campaign_set_dynamic_pursuit(true)
    h.campaign_set_mage_projectiles(true)
    h.queue_command(1,2,10000,Vector2.RIGHT)
    var moved := false
    var hurt := false
    for i in 240:
        if not h.request_tick():
            fail("native tick rejected")
            return
        h.campaign_sync()
        var row: Array = h.campaign_unit(1)
        if row[1].x < 550: moved = true
        if h.frame_info().player_hp < 200: hurt = true
    h.shutdown()
    if not moved or not hurt:
        fail("lone player knight failed: movement=%s damage=%s" % [moved,hurt])
        return
    print("NATIVE_DEPLOY_PROBE_OK ", expected)
    quit(0)
"""

def probe(dll, build_id, log):
    exe = os.environ.get("MAGICWAR_GODOT", str(Path.home() / "Downloads/Godot_v4.7.2-stable_win64.exe/Godot_v4.7.2-stable_win64_console.exe"))
    with tempfile.TemporaryDirectory(prefix="MagicWar-native-load-") as tmp:
        p = Path(tmp)
        (p / "native").mkdir()
        (p / ".godot").mkdir()
        (p / "project.godot").write_text('config_version=5\n[application]\nconfig/name="MagicWar Native Probe"\n[rendering]\nrenderer/rendering_method="gl_compatibility"\n', encoding="utf-8")
        shutil.copy2(dll, p / "native" / LIVE.name)
        shutil.copy2(NATIVE / "bullet_simulation.gdextension", p / "native" / "bullet_simulation.gdextension")
        (p / ".godot" / "extension_list.cfg").write_text("res://native/bullet_simulation.gdextension\n", encoding="utf-8")
        (p / "probe.gd").write_text(PROBE, encoding="utf-8")
        env = os.environ.copy()
        env["APPDATA"] = str(p / "appdata")
        output = run([exe, "--headless", "--path", str(p), "--script", "res://probe.gd", "--", build_id], log, 30, env)
        if "NATIVE_DEPLOY_PROBE_OK " + build_id not in output:
            raise RuntimeError("load probe did not confirm build ID")

def main():
    sys.stdout.reconfigure(errors="backslashreplace")
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--timeout", type=int, default=480)
    args = parser.parse_args()
    CACHE.mkdir(exist_ok=True)
    LOGS.mkdir(parents=True, exist_ok=True)
    CANDIDATE.parent.mkdir(exist_ok=True)
    lock = CACHE / "deploy.lock"
    try:
        fd = os.open(lock, os.O_CREAT | os.O_EXCL | os.O_WRONLY)
    except FileExistsError:
        print("Deployment already running or stale lock exists:", lock)
        return 2
    os.close(fd)
    try:
        manifest = source_id()
        build_id = manifest[:16]
        write_if_changed(CACHE / "native_build_id.hpp", ('#define MAGICWAR_NATIVE_BUILD_ID "' + build_id + '"\n').encode())
        env = os.environ.copy()
        env["MAGICWAR_NATIVE_TARGET"] = ".objects/deploy_candidate/bullet_simulation"
        if not env.get("MAGICWAR_GODOT_CPP"):
            temp = Path(env["LOCALAPPDATA"]) / "Temp"
            for name in ("MagicWar-legion-godot-cpp-45", "mw-raise-wave-godot-cpp-45"):
                sdk = temp / name
                if (sdk / "SConstruct").is_file():
                    env["MAGICWAR_GODOT_CPP"] = str(sdk)
                    break
        if not (Path(env.get("MAGICWAR_GODOT_CPP", "")) / "SConstruct").is_file():
            raise RuntimeError("Godot C++ SDK missing; set MAGICWAR_GODOT_CPP to the SDK root")
        run([sys.executable, str(ROOT / "tools/run_quiet.py"), "--low-priority", "--timeout", str(args.timeout), "--log", str(LOGS / "native_deploy_build.log"), "build"], LOGS / "native_deploy_runner.log", args.timeout + 20, env)
        if not CANDIDATE.is_file() or source_id() != manifest:
            raise RuntimeError("candidate missing or native sources changed during build; retry")
        probe(CANDIDATE, build_id, LOGS / "native_deploy_candidate.log")
        if source_id() != manifest:
            raise RuntimeError("native sources changed during verification; retry")
        backup_dir = LOGS / "native_dll_backups"
        backup_dir.mkdir(exist_ok=True)
        backup = backup_dir / (digest(LIVE) + ".dll") if LIVE.is_file() else None
        if backup and not backup.exists():
            shutil.copy2(LIVE, backup)
        staged = CACHE / "deploy_staged.dll"
        shutil.copy2(CANDIDATE, staged)
        try:
            os.replace(staged, LIVE)
        except OSError as exc:
            raise RuntimeError(f"DLL locked; existing file preserved. Close Godot manually if necessary and rerun: {exc}") from exc
        try:
            if digest(LIVE) != digest(CANDIDATE):
                raise RuntimeError("deployed hash mismatch")
            probe(LIVE, build_id, LOGS / "native_deploy_installed.log")
        except Exception:
            if backup:
                shutil.copy2(backup, staged)
                os.replace(staged, LIVE)
            raise
        write_if_changed(CACHE / "deployed_build_id.txt", (build_id + "\n").encode())
        print("DEPLOYED_BUILD_ID", build_id, "SHA256", digest(LIVE), flush=True)
        print("Fresh process verified. Existing Godot process may need restart; compare F10 loaded build ID.", flush=True)
        return 0
    except (OSError, RuntimeError, subprocess.TimeoutExpired) as exc:
        print("DEPLOY_FAILED", exc, flush=True)
        return 1
    finally:
        lock.unlink(missing_ok=True)

if __name__ == "__main__":
    sys.exit(main())


"""Compile a current/reference pure-C++ spatial-search fixture in a temp directory."""
import argparse
import os
from pathlib import Path
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]
FLAGS = subprocess.CREATE_NO_WINDOW if os.name == "nt" else 0

def main():
    p = argparse.ArgumentParser()
    p.add_argument("--reference", default="0c6efba")
    p.add_argument("--terrain-rich", action="store_true", help="Add rich terrain and 192,000 contact oracle cases")
    opt = p.parse_args()
    if os.name != "nt":
        p.error("This runner uses the Windows MSVC toolchain")
    vswhere = Path(os.environ["ProgramFiles(x86)"]) / "Microsoft Visual Studio/Installer/vswhere.exe"
    vs = subprocess.check_output([str(vswhere), "-latest", "-products", "*", "-requires",
        "Microsoft.VisualStudio.Component.VC.Tools.x86.x64", "-property", "installationPath"],
        creationflags=FLAGS).decode().strip()
    vcvars = Path(vs) / "VC/Auxiliary/Build/vcvars64.bat"
    if not vcvars.is_file():
        p.error("MSVC vcvars64.bat not found")
    ref = subprocess.check_output(["git", "show", opt.reference + ":native/independent_battle_core.hpp"],
                                  cwd=ROOT, creationflags=FLAGS)
    with tempfile.TemporaryDirectory(prefix="magicwar-spatial-") as tmp:
        d = Path(tmp)
        (d / "independent_battle_core_baseline.hpp").write_bytes(ref)
        exe = d / "spatial.exe"
        batch = d / "compile.cmd"
        source = ROOT / "tests/engine6_spatial_search_parity.cpp"
        batch.write_text(
            f'@echo off\ncall "{vcvars}" >nul\nif errorlevel 1 exit /b 1\n'
            f'cl /nologo /std:c++17 /EHsc /O2 /DNOMINMAX /I"{d}" /I"{ROOT / "native"}" '
            f'"{source}" /Fe:"{exe}" /Fo:"{d / "spatial.obj"}"\nexit /b %errorlevel%\n',
            encoding="utf-8")
        print(f"Reference: {opt.reference}; same MSVC /O2 executable", flush=True)
        build = subprocess.run([os.environ["ComSpec"], "/d", "/c", str(batch)], cwd=d,
                               creationflags=FLAGS, stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
        print(build.stdout.decode(errors="replace"), flush=True)
        build.check_returncode()
        if not exe.is_file():
            raise RuntimeError("MSVC did not produce the fixture executable")
        run = subprocess.run([str(exe), *(["--terrain-rich"] if opt.terrain_rich else [])], cwd=d, creationflags=FLAGS,
                             stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
        output = run.stdout.decode(errors="replace")
        print(output, flush=True)
        if run.returncode == 0 and (output.count("SPATIAL_CASE ") != (15 if opt.terrain_rich else 8) or "SPATIAL_PARITY pass=1" not in output):
            raise RuntimeError("Missing fixture results; cannot treat as a pass")
        if opt.terrain_rich and "TERRAIN_CONTACT_PARITY checks=192000 mismatches=0" not in output:
            raise RuntimeError("Missing or failing contact oracle")
        return run.returncode

if __name__ == "__main__":
    raise SystemExit(main())

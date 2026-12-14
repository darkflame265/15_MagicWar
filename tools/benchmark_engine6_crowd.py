"""Bounded native crowd movement A/B with the same compiler and inputs."""
import os
from pathlib import Path
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]
FLAGS = subprocess.CREATE_NO_WINDOW | subprocess.BELOW_NORMAL_PRIORITY_CLASS

def main():
    vswhere = Path(os.environ["ProgramFiles(x86)"]) / "Microsoft Visual Studio/Installer/vswhere.exe"
    vs = subprocess.check_output([str(vswhere), "-latest", "-products", "*", "-requires",
        "Microsoft.VisualStudio.Component.VC.Tools.x86.x64", "-property", "installationPath"],
        creationflags=FLAGS).decode().strip()
    vcvars = Path(vs) / "VC/Auxiliary/Build/vcvars64.bat"
    with tempfile.TemporaryDirectory(prefix="magicwar-crowd-") as tmp:
        d = Path(tmp)
        exe = d / "crowd.exe"
        source = ROOT / "tests/engine6_crowd_cell_skip_test.cpp"
        batch = d / "compile.cmd"
        batch.write_text(f'@echo off\ncall "{vcvars}" >nul\nif errorlevel 1 exit /b 1\n'
                         f'cl /nologo /std:c++17 /EHsc /O2 /DNOMINMAX /I"{ROOT / "native"}" '
                         f'"{source}" /Fe:"{exe}" /Fo:"{d / "crowd.obj"}"\nexit /b %errorlevel%\n', encoding="utf-8")
        subprocess.run([os.environ["ComSpec"], "/d", "/c", str(batch)], cwd=d,
                       creationflags=FLAGS, check=True, timeout=90)
        run = subprocess.run([str(exe)], cwd=d, creationflags=FLAGS, text=True,
                             capture_output=True, timeout=45)
        print(run.stdout, end="")
        if run.stderr:
            print(run.stderr, end="")
        if run.returncode == 0 and (run.stdout.count("CROWD_PAIR ") != 16 or
                                    run.stdout.count("CROWD_WORK ") != 2 or
                                    run.stdout.count("CROWD_KERNEL ") != 2 or
                                    "CROWD_PREFIX pass=1" not in run.stdout):
            raise RuntimeError("Incomplete comparison")
        return run.returncode

if __name__ == "__main__":
    raise SystemExit(main())

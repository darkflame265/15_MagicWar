"""Serial fixed-tick render experiment with bounded in-flight GPU telemetry."""
import argparse
import ctypes
import threading
import json
import math
from pathlib import Path
import subprocess
import sys
import time

ROOT = Path(__file__).resolve().parents[1]
SCENARIOS = {"forest","entrance","village","gate","courtyard","hall","boss1","boss2"}
TRACE_FIELDS = ("native_checksum","snapshot_tick","allies","enemies","player_hp","combat_clock","bullet_count",
                "boss_hp","boss_phase","player_shield_active","player_ripples","player_purges",
                "boss_shield_active","boss_ripples","boss_purges")
MATCH_FIELDS = ("physics_ticks","warmup_ticks","frames_per_tick","window","shots")


class NvmlSampler:
    """Read device counters without launching a process during measurement."""
    class Memory(ctypes.Structure):
        _fields_ = [(k, ctypes.c_ulonglong) for k in ("total", "free", "used")]

    class Utilization(ctypes.Structure):
        _fields_ = [("gpu", ctypes.c_uint), ("memory", ctypes.c_uint)]

    def __init__(self):
        self.rows = []
        self.error = None
        self.device = None
        self.dll = None
        self.initialized = False
        self.stop = threading.Event()
        self.thread = None
        try:
            self.dll = ctypes.CDLL("nvml.dll")
            if self.dll.nvmlInit_v2() != 0:
                raise RuntimeError("nvmlInit failed")
            self.initialized = True
            count = ctypes.c_uint()
            if self.dll.nvmlDeviceGetCount_v2(ctypes.byref(count)) != 0:
                raise RuntimeError("device enumeration failed")
            for index in range(count.value):
                dev = ctypes.c_void_p()
                name = ctypes.create_string_buffer(96)
                if self.dll.nvmlDeviceGetHandleByIndex_v2(index, ctypes.byref(dev)) == 0 and self.dll.nvmlDeviceGetName(dev, name, len(name)) == 0 and b"RTX 3060 Ti" in name.value:
                    self.device = dev
                    break
            if self.device is None:
                raise RuntimeError("RTX 3060 Ti not found")
        except (OSError, AttributeError, RuntimeError) as exc:
            self.error = str(exc)

    def read_uint(self, fn, *args):
        v = ctypes.c_uint()
        return v.value if getattr(self.dll, fn)(self.device, *args, ctypes.byref(v)) == 0 else None

    def sample(self):
        while not self.stop.is_set():
            try:
                power = self.read_uint("nvmlDeviceGetPowerUsage")
                mem, util = self.Memory(), self.Utilization()
                memory = mem.used/1048576 if self.dll.nvmlDeviceGetMemoryInfo(self.device, ctypes.byref(mem)) == 0 else None
                utilization = util.gpu if self.dll.nvmlDeviceGetUtilizationRates(self.device, ctypes.byref(util)) == 0 else None
                self.rows.append({"unix":time.time(), "temperature.gpu":self.read_uint("nvmlDeviceGetTemperature",0),
                    "clocks.current.graphics":self.read_uint("nvmlDeviceGetClockInfo",0),
                    "clocks.current.memory":self.read_uint("nvmlDeviceGetClockInfo",2),
                    "memory.used":memory, "utilization.gpu":utilization,
                    "power.draw":power/1000 if power is not None else None})
            except (OSError, AttributeError, ValueError) as exc:
                self.error = str(exc)
                break
            self.stop.wait(0.25)

    def __enter__(self):
        if self.device is not None:
            self.thread = threading.Thread(target=self.sample, daemon=True)
            self.thread.start()
        return self

    def __exit__(self, *args):
        self.stop.set()
        if self.thread is not None:
            self.thread.join()
        if self.initialized:
            self.dll.nvmlShutdown()


def validate_row(row):
    expected=(row["physics_ticks"]-row["warmup_ticks"])*row["frames_per_tick"]
    if row["physics_ticks"]<=row["warmup_ticks"] or len(row["trace"])!=row["physics_ticks"] or expected<=0:
        raise ValueError("incomplete tick schedule")
    if len(row["start_state"])!=len(TRACE_FIELDS) or any(len(t)!=len(TRACE_FIELDS) for t in row["trace"]):
        raise ValueError("invalid trace field count")
    if row["frame"]["samples"]!=expected or any(not math.isfinite(row["frame"][k]) or row["frame"][k]<=0 for k in ("mean_ms","p99_ms")):
        raise ValueError("incomplete or invalid frame samples")
    if row["native"]["legacy_ai_ticks"]!=0:
        raise ValueError("legacy AI executed")
    if row["end_unix"]<=row["start_unix"]:
        raise ValueError("invalid telemetry interval")


def same_trace(a,b):
    return (a["start_state"] == b["start_state"] and a["trace_sha256"] == b["trace_sha256"]
            and a["trace"] == b["trace"] and all(a[k]==b[k] for k in MATCH_FIELDS))


def compare(rows):
    groups = {}
    for row in rows:
        validate_row(row)
        groups.setdefault(row["label"], []).append(row)
    if set(groups)!=SCENARIOS:
        raise ValueError("missing or unexpected fixed scenario")
    pairs = []
    for label, visits in sorted(groups.items()):
        if len(visits) != 2:
            raise ValueError(f"{label}: expected two visits")
        a, b = sorted(visits, key=lambda r: r["pass"])
        if [a["pass"],b["pass"]]!=[0,1]:
            raise ValueError(f"{label}: duplicate or missing pass")
        match=same_trace(a,b)
        first_diff = next((i for i, (x, y) in enumerate(zip(a["trace"], b["trace"])) if x != y), None)
        different_fields=[] if first_diff is None else [k for k,x,y in zip(TRACE_FIELDS,a["trace"][first_diff],b["trace"][first_diff]) if x!=y]
        pairs.append({"label": label, "matched": match,"first_different_fields":different_fields, "start_state_matched":a["start_state"]==b["start_state"], "first_different_tick": first_diff,
                      "first_fps": 1000/a["frame"]["mean_ms"], "repeat_fps": 1000/b["frame"]["mean_ms"],
                      "mean_change_percent": (b["frame"]["mean_ms"]/a["frame"]["mean_ms"]-1)*100,
                      "p99_change_percent": (b["frame"]["p99_ms"]/a["frame"]["p99_ms"]-1)*100,
                      "texture_delta_bytes": b["memory"]["texture_bytes"]-a["memory"]["texture_bytes"]})
    return pairs


def cross_run_matches(runs):
    result=[]
    for label in sorted(SCENARIOS):
        visits=[r for run in runs for r in run["rows"] if r["label"]==label]
        result.append({"label":label,"visits":len(visits),"matched":all(same_trace(visits[0],r) for r in visits[1:])})
    return result


def run_one(directory, reverse):
    label = "reverse" if reverse else "forward"
    log = directory / (label+".log")
    flags = getattr(subprocess, "CREATE_NO_WINDOW", 0)
    with NvmlSampler() as monitor:
        command = [sys.executable, str(ROOT/"tools/run_quiet.py"), "--allow-gui",
                   "--timeout", "180", "--log", str(log), "godot", "--",
                   "--rendering-method", "gl_compatibility", "--script",
                   "res://tests/engine6_fixed_trace_profile.gd", "--", "--dev-maps", "--engine6-renderer"]
        if reverse:
            command.append("--reverse-first")
        code = subprocess.run(command, cwd=ROOT, creationflags=flags).returncode
    if code:
        raise RuntimeError(f"fixed trace {label} failed: {code}")
    roots = [line.removeprefix("ISOLATED_USER_DATA ") for line in log.read_text(encoding="utf-8", errors="replace").splitlines() if line.startswith("ISOLATED_USER_DATA ")]
    if len(roots) != 1:
        raise ValueError("expected one isolated directory")
    data_path = Path(roots[0]).resolve()
    if not data_path.is_relative_to((ROOT/"performance_reports/test_user_data").resolve()):
        raise ValueError("unexpected evidence location")
    data = json.loads((data_path/"engine6_fixed_trace.json").read_text(encoding="utf-8"))
    if not data["complete"] or data["failed"] or len(data["rows"]) != len(SCENARIOS)*2 or data["cap"]!=0 or data["vsync"]!=0 or not (data["renderer"].startswith("gl_compatibility ") and "RTX 3060 Ti" in data["renderer"]):
        raise ValueError("incomplete fixed experiment")
    telemetry = monitor.rows
    data['telemetry_error'] = monitor.error
    for row in data["rows"]:
        row["gpu_samples"] = [s for s in telemetry if row["start_unix"] <= s["unix"] <= row["end_unix"]]
    data["telemetry"] = telemetry
    data["pairs"] = compare(data["rows"])
    print("FIXED_PAIRS", label, json.dumps(data["pairs"]), flush=True)
    (directory/(label+".json")).write_text(json.dumps(data, indent=2), encoding="utf-8")
    return data


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output", required=True)
    parser.add_argument("--both-orders", action="store_true")
    args = parser.parse_args()
    directory = (ROOT/args.output).resolve()
    if not directory.is_relative_to((ROOT/"performance_reports").resolve()):
        parser.error("output must be under performance_reports")
    directory.mkdir(parents=True, exist_ok=False)
    results = [run_one(directory, False)]
    if args.both_orders:
        results.append(run_one(directory, True))
    cross=cross_run_matches(results)
    (directory/"results.json").write_text(json.dumps({"runs": results,"cross_run_matches":cross}, separators=(",",":")), encoding="utf-8")
    # A diagnostic can reveal nonmatching workloads; never certify those.
    mismatches = sum(not p["matched"] for r in results for p in r["pairs"])
    missing_telemetry = sum(not row["gpu_samples"] for r in results for row in r["rows"])
    print("FIXED_TELEMETRY missing_stage_samples=", missing_telemetry)
    cross_mismatches=sum(not r["matched"] for r in cross)
    print("FIXED_EXPERIMENT runs=", len(results), "mismatches=", mismatches,"cross_scenarios_mismatched=",cross_mismatches, flush=True)
    return int(mismatches > 0 or cross_mismatches > 0 or missing_telemetry > 0 or any(r["telemetry_error"] for r in results))


if __name__ == "__main__":
    raise SystemExit(main())

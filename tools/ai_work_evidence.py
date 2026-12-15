"""Deterministic work and replay evidence; never a timing/FPS certificate."""
from __future__ import annotations
import hashlib
import json
import os
from pathlib import Path
import subprocess

SCHEMA=1
SEED=20261210
STAGES=("forest","entrance","village","gate","courtyard","hall","boss1","boss2")
COUNTERS=frozenset("""render_frames render_clears render_creates render_property_sets render_transforms render_draw_commands render_lines render_polylines render_polyline_points render_circles render_rects render_texture_rects render_polygons render_polygon_points render_triangle_arrays render_triangle_vertices render_triangle_indices render_uploads render_upload_bytes line_segments_submitted multiline_commands_submitted fx_arc_calls fx_arc_points fx_pose_builds fx_info_rebuilds fx_info_reuses buffer_reallocations""".split())
SAMPLES=frozenset(("projectile_candidates","live_bullets","presented_bodies","culled_bodies"))

def file_hash(path):
    h=hashlib.sha256()
    with Path(path).open("rb") as f:
        for part in iter(lambda:f.read(1048576),b""):h.update(part)
    return h.hexdigest()

def canonical_hash(value):
    return hashlib.sha256(json.dumps(value,sort_keys=True,ensure_ascii=True,separators=(",",":"),allow_nan=False).encode()).hexdigest()

def inputs(root):
    """Tracked blob IDs plus exact working bytes for changed/new inputs.
    Conservative runtime/test/native/tool scope; no full asset re-read.
    This is source provenance, not a guarantee of imported cache identity.
    """
    root=Path(root)
    def git(*args):
        return subprocess.check_output(["git",*args],cwd=root,creationflags=getattr(subprocess,"CREATE_NO_WINDOW",0),stderr=subprocess.PIPE)
    scope=("art","battlefield","combat","player","systems","ui","native","tests","tools","project.godot","arena.tscn","icon.svg","icon.svg.import")
    tracked={}
    for entry in git("ls-tree","-r","-z","HEAD","--",*scope).split(b"\0"):
        if entry:
            meta,name=entry.split(b"\t",1);tracked[os.fsdecode(name)]=meta.decode()
    dirty=set(os.fsdecode(n) for n in git("diff","--name-only","--no-renames","-z","HEAD","--",*scope).split(b"\0") if n)
    dirty.update(os.fsdecode(n) for n in git("ls-files","--others","--exclude-standard","-z","--",*scope).split(b"\0") if n)
    for n in dirty:
        path=root/n
        tracked[n]="work:"+file_hash(path) if path.is_file() and not path.is_symlink() else "missing-or-link"
    # Always hash installed native DLL and actual runner even if Git says clean.
    for n in ("native/bullet_simulation.dll","tools/run_quiet.py"):
        tracked[n]="actual:"+file_hash(root/n)
    default=Path.home()/"Downloads/Godot_v4.7.2-stable_win64.exe/Godot_v4.7.2-stable_win64_console.exe"
    exe=Path(os.environ.get("MAGICWAR_GODOT",str(default)))
    # Windows Godot console.exe is often only a small launcher. Include
    # the sibling runtime executable in the identity, without hashing a
    # large binary during concurrent play. This is metadata, not a full
    # engine-binary integrity proof.
    binaries=[exe]
    if exe.name.endswith("_console.exe"):
        actual=exe.with_name(exe.name.removesuffix("_console.exe")+".exe")
        if actual.is_file():binaries.append(actual)
    engines=[]
    for binary in binaries:
        st=binary.stat()
        engines.append({"path":str(binary.resolve()),"size":st.st_size,"mtime_ns":st.st_mtime_ns})
    return {"schema":SCHEMA,"source_sha256":canonical_hash(tracked),"input_files":len(tracked),
            "dll_sha256":file_hash(root/"native/bullet_simulation.dll"),
            "engine_files":engines,"engine_binary_hash_verified":False,"import_cache_verified":False}

def integer_counts(values,keys):
    if not isinstance(values,dict) or set(values)!=keys or any(type(v) is not int or v<0 for v in values.values()):
        raise ValueError("missing or invalid deterministic counts")
    return values

def validate(data):
    if data.get("schema")!=1 or not data.get("complete") or data.get("rendered") is not False or data.get("tick_hz")!=60 or data.get("durable_hp") is not True:
        raise ValueError("not complete headless work evidence")
    if len(data["rows"])!=1 or not isinstance(data.get("native_build"),str) or not data["native_build"]:
        raise ValueError("expected one stage and known native build")
    row=data["rows"][0];ticks=row["ticks"]
    if row["label"] not in STAGES or type(ticks) is not int or not 60<=ticks<=3600 or len(row["trace"])!=ticks or row["native_build"]!=data["native_build"]:
        raise ValueError("invalid stage/tick/build coverage")
    if not isinstance(row["start_state"],list) or len(row["start_state"])!=15 or any(not isinstance(x,list) or len(x)!=15 for x in row["trace"]):
        raise ValueError("invalid trace shape")
    if any(type(row[k]) is not int or row[k]<0 for k in ("shots","peak_bullets")) or type(data.get("checks")) is not int or data["checks"]<ticks+len(COUNTERS)+3:
        raise ValueError("invalid coverage or checks")
    work=row["work"]
    if work["schema"]!=1 or work["present_fraction"]!=.5 or work["gpu_rendered"] is not False or work["gpu_info"] is not False or len(work["view"])!=4 or not all(isinstance(x,(int,float)) for x in work["view"]):
        raise ValueError("incompatible headless submission protocol")
    counts=integer_counts(work["counters"],COUNTERS);samples=integer_counts(work["samples"],SAMPLES)
    if counts["render_frames"]!=ticks or (samples["presented_bodies"] and not counts["render_draw_commands"]):
        raise ValueError("missing presentation coverage")
    return row

def recipe(data):
    row=validate(data)
    return {"schema":SCHEMA,"stage":row["label"],"ticks":row["ticks"],"seed":SEED,
            "protocol":"canonical_fixed_60hz_work_v1","durable_hp":True,
            "start_state_sha256":canonical_hash(row["start_state"]),
            "trace_sha256":canonical_hash(row["trace"]),
            "work_sha256":canonical_hash(row["work"]),
            "native_build":row["native_build"]}

def compare(a,b):
    ar,br=validate(a),validate(b)
    if (ar["label"],ar["ticks"],ar["work"]["view"])!=(br["label"],br["ticks"],br["work"]["view"]):
        raise ValueError("different workload protocol")
    fields=("start_state","trace","shots","peak_bullets")
    matched=all(ar[k]==br[k] for k in fields)
    first_difference=None
    if not matched:
        if ar["start_state"]!=br["start_state"]:first_difference="start_state"
        else:
            first_difference=next((i+1 for i,(x,y) in enumerate(zip(ar["trace"],br["trace"])) if x!=y),"shots_or_peak")
    out={}
    if matched:
        for group in ("counters","samples"):
            for k,v in sorted(ar["work"][group].items()):
                w=br["work"][group][k]
                out[k]={"reference":v,"candidate":w,"delta":w-v,"change_percent":round((w/v-1)*100,4) if v else None}
    return {"matched":matched,"first_difference":first_difference,"work_equal":matched and ar["work"]==br["work"],
            "metrics":out,"stage":ar["label"],"ticks":ar["ticks"],"reference_build":ar["native_build"],"candidate_build":br["native_build"],
            "gpu_rendered":False,"timing_certified":False,"fps_measured":False,"decision":"work_only" if matched else "inconclusive_trace"}

def package(data,provenance):
    return {"schema":SCHEMA,"kind":"headless_work_evidence","recipe":recipe(data),"inputs":provenance,"data":data,"data_sha256":canonical_hash(data)}

def unpack(value):
    if value.get("schema")!=SCHEMA or value.get("kind")!="headless_work_evidence" or value["data_sha256"]!=canonical_hash(value["data"]) or value["recipe"]!=recipe(value["data"]):
        raise ValueError("invalid evidence integrity")
    return value["data"]

def reuse(value,current):
    data=unpack(value)
    if value["inputs"]!=current:raise ValueError("input fingerprint differs; run fresh or use replay")
    return {"recipe":recipe(data),"work":validate(data)["work"],"reused":True,"fresh_execution":False,
            "import_cache_verified":False,"timing_certified":False,"fps_measured":False}

STATE_FIELDS=("native_checksum","native_tick","allies","enemies","player_hp","combat_clock","bullets","boss_hp","boss_phase","shield_active","shield_ripples","shield_purges","boss_shield_active","boss_shield_ripples","boss_shield_purges")

def state_at(value,tick):
    row=validate(unpack(value))
    if type(tick) is not int or not 0<=tick<=row["ticks"]:
        raise ValueError("tick outside captured trace")
    state=row["start_state"] if tick==0 else row["trace"][tick-1]
    return {"recipe":value["recipe"],"tick":tick,"state":dict(zip(STATE_FIELDS,state)),
            "fresh_execution":False,"full_snapshot":False}

"""MagicWar AI workbench: compact JSON, bounded diagnostics, immutable evidence.

No shell evaluation, no live DLL swaps, no automatic commits, no baseline updates.
"""
from __future__ import annotations
import argparse
import hashlib
import json
import math
import os
from pathlib import Path
import re
import shutil
import statistics
import subprocess
import sys
import time
import uuid
import tarfile
import tempfile
from contextlib import contextmanager, nullcontext
from run_quiet import play_mode,set_play_mode
import ai_work_evidence as work_evidence

ROOT=Path(__file__).resolve().parents[1]
OUT=ROOT/"performance_reports"/"ai_workbench"
KNOWLEDGE=ROOT/"ai_workspace"/"experiments.json"
STAGES=("forest","entrance","village","gate","courtyard","hall","boss1","boss2")
RUNTIME=("art/","battlefield/","combat/","player/","systems/","ui/")
DLL="native/bullet_simulation.dll"
SCHEMA=1
FLAGS=getattr(subprocess,"CREATE_NO_WINDOW",0)

def git(*args, binary=False, root=ROOT):
    out=subprocess.check_output(["git",*args],cwd=root,creationflags=FLAGS)
    return out if binary else out.decode("utf-8",errors="replace").strip()

def digest(path):
    h=hashlib.sha256()
    with Path(path).open("rb") as f:
        for block in iter(lambda:f.read(1048576),b""):h.update(block)
    return h.hexdigest()

def write_json(path,data):
    path=Path(path)
    path.parent.mkdir(parents=True,exist_ok=True)
    temp=path.with_name(path.name+".tmp")
    temp.write_text(json.dumps(data,ensure_ascii=True,indent=2)+"\n",encoding="utf-8")
    temp.replace(path)

def load_json(path):
    return json.loads(Path(path).read_text(encoding="utf-8-sig"))

def relative(path):
    return Path(path).resolve().relative_to(ROOT).as_posix()

def record_path(path):
    p=Path(path)
    p=(ROOT/p).resolve()
    if not p.is_relative_to((ROOT/"performance_reports").resolve()) or not p.is_file():
        raise ValueError("evidence must be an existing file under performance_reports")
    return p

def new_run(kind):
    OUT.mkdir(parents=True,exist_ok=True)
    p=OUT/(time.strftime("%Y%m%d_%H%M%S")+"_"+kind+"_"+uuid.uuid4().hex[:8])
    p.mkdir()
    return p

@contextmanager
def execution_lock():
    # Only Workbench children are serialized. Never stop the editor or other apps.
    OUT.mkdir(parents=True,exist_ok=True)
    with (OUT/"execution.lock").open("a+b") as f:
        if os.name=="nt":
            import msvcrt
            f.seek(0)
            try:msvcrt.locking(f.fileno(),msvcrt.LK_NBLCK,1)
            except OSError:raise RuntimeError("another Workbench execution is active")
            try:yield
            finally:f.seek(0);msvcrt.locking(f.fileno(),msvcrt.LK_UNLCK,1)
        else:
            import fcntl
            fcntl.flock(f,fcntl.LOCK_EX|fcntl.LOCK_NB)
            try:yield
            finally:fcntl.flock(f,fcntl.LOCK_UN)

def errors(log):
    lines=Path(log).read_text(encoding="utf-8",errors="replace").splitlines()
    return [x[:400] for x in lines if x.startswith(("FAIL ","ERROR:","SCRIPT ERROR","TIMEOUT:","Traceback"))][:8]

def execute(args,log,root=ROOT):
    start=time.perf_counter()
    with Path(log).open("wb") as f:
        code=subprocess.run([str(x) for x in args],cwd=root,stdout=f,stderr=subprocess.STDOUT,stdin=subprocess.DEVNULL,creationflags=FLAGS).returncode
    return {"exit":code,"seconds":round(time.perf_counter()-start,3),"log":relative(log),"errors":errors(log)}

def godot_run(project,folder,name,script,args=(),rendered=False,timeout=90):
    log=folder/(name+".log")
    # run_quiet always enforces a bounded direct child and isolated user data.
    command=[sys.executable,str(project/"tools/run_quiet.py"),"--allow-gui" if rendered else "--low-priority",
             "--isolate-user-data","--timeout",str(timeout),"--log",str(log),"godot","--"]
    if rendered:command+=["--rendering-method","gl_compatibility"]
    command+=["--script","res://tests/"+script]
    if args:command+=["--",*args]
    result=execute(command,folder/(name+".runner.log"),project)
    result["log"]=relative(log) if log.exists() else result["log"]
    if log.exists():result["errors"]=errors(log)
    return result,log

def isolated_evidence(project,log,filename):
    roots=[line.removeprefix("ISOLATED_USER_DATA ") for line in log.read_text(encoding="utf-8",errors="replace").splitlines() if line.startswith("ISOLATED_USER_DATA ")]
    if len(roots)!=1:raise ValueError("missing unique isolated user data")
    p=Path(roots[0]).resolve()
    if not p.is_relative_to((project/"performance_reports/test_user_data").resolve()):raise ValueError("invalid isolated output")
    return load_json(p/filename)

def changed(base):
    base=git("rev-parse","--verify","--end-of-options",base+"^{commit}")
    names=set(git("diff","--name-only",base,"--").splitlines())
    names.update(git("ls-files","--others","--exclude-standard").splitlines())
    return sorted(x for x in names if x and not x.endswith(".uid"))

def plan(paths):
    from run_engine6_local_gate import CASES
    available={r[0] for r in CASES}
    chosen=set();reasons=[];full=False;build=False;render=False
    for path in paths:
        if path.startswith("native/"):
            build|=path!=DLL
            full=True
            chosen.update(("owner","campaign_practice_parity","campaign","unit_fx","content_scale_work"))
            render|=any(x in path for x in ("render","fx","host","pose","stroke","circle"))
            reasons.append("native shared path: "+path)
        elif path.startswith(("battlefield/","combat/","player/","systems/")) or path=="project.godot":
            full=True
            chosen.update(("owner","campaign_practice_parity","campaign"))
            if "deployment" in path or "gate" in path:chosen.update(("fast_deployment","gate_formation"))
            if "village" in path:chosen.update(("village","village_warning"))
            if "boss" in path:chosen.update(("boss_eight_patterns","boss_beam_trace_cache"))
            reasons.append("gameplay shared path: "+path)
        elif path.startswith(("art/","ui/")):
            render=True
            chosen.update(("unit_fx","status_dashboard","run_item_icon_ui"))
            reasons.append("visual path: "+path)
        elif path.startswith("tests/"):
            hits={r[0] for r in CASES if path=="tests/"+r[1]}
            chosen.update(hits)
            if not hits:reasons.append("unregistered diagnostic; validate directly: "+path)
        elif path.startswith(("tools/","ai_workspace/")):
            reasons.append("tooling: "+path)
        elif not path.startswith("report/") and not path.endswith(".md"):
            full=True;reasons.append("unknown impact: "+path)
    return {"changed":paths,"quick_cases":sorted(chosen&available),"native_build_required":build,
            "full_gate_recommended":full,"rendered_review_recommended":render,"reasons":reasons,
            "quick_is_not_full_certification":True,"unknown_or_tooling_tests_manual":True}

def check_accel(data,stage,ticks):
    expected=set(STAGES if stage=="all" else (stage,))
    rows=data["rows"]
    if not data["complete"] or data["rendered"] or data["tick_hz"]!=60 or {r["label"] for r in rows}!=expected or len(rows)!=len(expected):
        raise ValueError("incomplete acceleration coverage")
    for r in rows:
        if r["ticks"]!=ticks or len(r["trace"])!=ticks or r["elapsed_usec"]<=0 or r["native_build"]!=data["native_build"]:
            raise ValueError("incomplete tick/build evidence")
    return data

def simulate(project,folder,name,stage,ticks,reverse=False,work=False):
    args=["--dev-maps",f"--stage={stage}",f"--ticks={ticks}"]
    if reverse:args.append("--reverse-first")
    if work:args.append("--work-counts")
    run,log=godot_run(project,folder,name,"engine6_ai_accelerated.gd",args,timeout=120)
    if run["exit"] or run["errors"]:raise RuntimeError(f"{name} failed: {run}")
    data=check_accel(isolated_evidence(project,log,"engine6_ai_accelerated.json"),stage,ticks)
    write_json(folder/(name+".json"),data)
    return data,run

def accel_summary(data,run):
    rows=[{"stage":r["label"],"ticks":r["ticks"],"game_seconds":r["game_seconds"],
           "simulation_seconds":round(r["elapsed_usec"]/1e6,3),
           "setup_seconds":round(r["setup_usec"]/1e6,3),"trace":r["trace_sha256"],"peak_bullets":r["peak_bullets"]} for r in data["rows"]]
    game=sum(r["game_seconds"] for r in rows)
    return {"mode":"headless_fixed_ticks","native_build":data["native_build"],"checks":data["checks"],"rows":rows,
            "game_seconds":game,"process_seconds":run["seconds"],"effective_speedup":round(game/max(.001,run["seconds"]),2),
            "fps_measured":False,"durable_hp":True,"run":run}

def matched_accel(visits):
    groups={}
    for name,d in visits:
        for r in d["rows"]:groups.setdefault(r["label"],[]).append((name,r))
    result=[]
    for label,rs in sorted(groups.items()):
        ref=rs[0][1]
        matched=all(all(r[k]==ref[k] for k in ("ticks","start_state","trace","trace_sha256","shots")) for _,r in rs)
        a=[r["elapsed_usec"] for n,r in rs if n=="A"];b=[r["elapsed_usec"] for n,r in rs if n=="B"]
        result.append({"stage":label,"matched":matched,"visits":len(rs),
            "simulation_change_percent":round((statistics.median(b)/statistics.median(a)-1)*100,2) if matched and a and b else None})
    return result

def runtime_path(path):
    return path.startswith(RUNTIME) or path in {"project.godot","arena.tscn","icon.svg","icon.svg.import"} or path.endswith(".gdextension")

def extract_tar_stream(fileobj,target):
    count=0;size=0
    with tarfile.open(fileobj=fileobj,mode="r|") as archive:
        for member in archive:
            path=(target/member.name).resolve()
            if not path.is_relative_to(target.resolve()):
                raise ValueError("archive path escapes isolated project")
            if member.isdir():
                path.mkdir(parents=True,exist_ok=True)
            elif member.isfile():
                path.parent.mkdir(parents=True,exist_ok=True)
                with archive.extractfile(member) as src,path.open("xb") as dst:
                    shutil.copyfileobj(src,dst,1024*1024)
                count+=1;size+=member.size
            else:raise ValueError("unsupported archive member")
    return count,size

def stream_archive(revision,paths,target):
    # Git emits an immutable tracked tree. Stream directly into a fresh
    # directory, eliminating the redundant compressed archive on disk.
    start=time.perf_counter()
    with tempfile.TemporaryFile() as err, subprocess.Popen(["git","archive","--format=tar",revision,"--",*paths],cwd=ROOT,
                          stdout=subprocess.PIPE,stderr=err,creationflags=FLAGS) as child:
        try:
            count,size=extract_tar_stream(child.stdout,target)
            # A streaming tar reader can stop at its end markers before the
            # producer finishes writing record padding. Drain before closing.
            while child.stdout.read(65536):pass
        except BaseException:
            if child.poll() is None:child.kill()
            child.wait();raise
        finally:
            child.stdout.close()
        if child.wait()!=0:
            err.seek(0)
            raise RuntimeError("git archive failed: "+err.read().decode("utf-8",errors="replace")[-1000:])
    return {"files":count,"bytes":size,"seconds":round(time.perf_counter()-start,3),"archive_on_disk":False}

def prepare_project(folder,reference,candidate):
    # Compare ONLY DLLs. Refuse revisions with different gameplay/asset files.
    a,b=(git("rev-parse","--verify","--end-of-options",x+"^{commit}") for x in (reference,candidate))
    diff=git("diff","--name-only",a,b,"--").splitlines()
    if any(runtime_path(p) for p in diff):raise ValueError("runtime sources differ; use separate project-version investigation")
    if any(runtime_path(p) for p in git("diff","--name-only",b,"--").splitlines()):
        raise ValueError("working runtime differs from candidate; import cache not safely reusable")
    project=folder/"isolated_project";project.mkdir()
    paths=["project.godot","arena.tscn","icon.svg","icon.svg.import","art","battlefield","combat","player","systems","ui","tests","native/bullet_simulation.gdextension",DLL,"tools/run_quiet.py"]
    prepare_start=time.perf_counter()
    extracted=stream_archive(b,paths,project)
    # Copy only existing imported resource cache and class metadata; no editor
    # state, user data, local saves, shader caches or live DLL are modified.
    cache=project/".godot";cache.mkdir()
    cache_start=time.perf_counter()
    shutil.copytree(ROOT/".godot/imported",cache/"imported")
    for name in ("global_script_class_cache.cfg","uid_cache.bin","extension_list.cfg","scene_groups_cache.cfg",".gdignore"):
        if (ROOT/".godot"/name).is_file():shutil.copy2(ROOT/".godot"/name,cache/name)
    # Overlay only the two new diagnostic scripts from this tool version.
    for name in ("engine6_ai_accelerated.gd","engine6_ai_fixed_render.gd"):
        shutil.copy2(ROOT/"tests"/name,project/"tests"/name)
    hashes={}
    for key,rev in (("A",a),("B",b)):
        blob=git("show",rev+":"+DLL,binary=True)
        path=folder/(key+".dll");path.write_bytes(blob);hashes[key]=digest(path)
    if hashes["A"]==hashes["B"]:raise ValueError("identical DLL binaries")
    manifest={"reference":a,"candidate":b,"dll_sha256":hashes,
              "preparation":{"extraction":extracted,"cache_and_dll_seconds":round(time.perf_counter()-cache_start,3),"total_seconds":round(time.perf_counter()-prepare_start,3)},
              "fixture_sha256":{n:digest(project/"tests"/n) for n in ("engine6_ai_accelerated.gd","engine6_ai_fixed_render.gd")},
              "isolated_project":relative(project),"runtime_paths_equal":True,"live_dll_sha256":digest(ROOT/DLL)}
    write_json(folder/"manifest.json",manifest)
    return project,manifest

def render_visit(project,folder,name,stage,reverse,extra=(),script="engine6_ai_fixed_render.gd"):
    from run_engine6_fixed_trace import validate_row,NvmlSampler
    args=["--dev-maps",f"--stage={stage}"]+(["--reverse-first"] if reverse else [])+list(extra)
    # Keep historical and switch-A rendering explicit after default activation.
    if "--engine7-resident" not in args:args.append("--engine6-renderer")
    with NvmlSampler() as monitor:
        run,log=godot_run(project,folder,name,script,args,True,180)
    if run["exit"] or run["errors"]:raise RuntimeError(f"render visit failed: {run}")
    data=isolated_evidence(project,log,"engine6_fixed_trace.json")
    expected=set(STAGES if stage=="all" else (stage,))
    if not data["complete"] or data["failed"] or data["cap"]!=0 or data["vsync"]!=0 or len(data["rows"])!=2*len(expected) or {r["label"] for r in data["rows"]}!=expected:
        raise ValueError("incomplete render experiment")
    for label in expected:
        if sorted(r["pass"] for r in data["rows"] if r["label"]==label)!=[0,1]:
            raise ValueError("missing or duplicate fixed render pass")
    ids={l.split(" ",1)[1] for l in log.read_text(encoding="utf-8",errors="replace").splitlines() if l.startswith("AI_RENDER_BUILD ")}
    if len(ids)!=1:raise ValueError("missing/ambiguous render build identity")
    data["native_build"]=ids.pop()
    data["telemetry_error"]=monitor.error
    for r in data["rows"]:
        validate_row(r)
        r["gpu_samples"]=[s for s in monitor.rows if r["start_unix"]<=s["unix"]<=r["end_unix"]]
    write_json(folder/(name+".json"),data)
    return data,run

def environment_summary(rows,mode_key):
    keys=("temperature.gpu","clocks.current.graphics","clocks.current.memory","utilization.gpu","power.draw")
    result={}
    for mode in "AB":
        samples=[x for r in rows if mode_key(r)==mode for x in r["gpu_samples"]]
        result[mode]={"samples":len(samples)}
        for key in keys:
            v=[x[key] for x in samples if isinstance(x.get(key),(int,float)) and math.isfinite(x[key])]
            if v:result[mode][key]={"min":min(v),"median":statistics.median(v),"max":max(v)}
    return result

def matched_render(visits):
    from run_engine6_fixed_trace import same_trace
    groups={}
    for name,d in visits:
        for r in d["rows"]:groups.setdefault(r["label"],[]).append((name,r,d))
    out=[]
    for label,rs in sorted(groups.items()):
        _,ref,metadata=rs[0]
        match=all(same_trace(ref,r) and all(d[k]==metadata[k] for k in ("renderer","machine","cap","vsync","profile_schema")) for _,r,d in rs)
        telemetry=all(r["gpu_samples"] and not d["telemetry_error"] for _,r,d in rs)
        def values(mode,key):
            return [r["frame"][key] for n,r,_ in rs if n==mode]
        mean=p99=None
        if match and telemetry:
            mean=100*(statistics.median(values("B","mean_ms"))/statistics.median(values("A","mean_ms"))-1)
            p99=100*(statistics.median(values("B","p99_ms"))/statistics.median(values("A","p99_ms"))-1)
        def spread(mode):
            v=values(mode,"mean_ms")
            return 100*(max(v)-min(v))/statistics.median(v)
        scopes={}
        if match and telemetry:
            for key in ("render_cpu","render_gpu","physics","draw_calls"):
                if all(key in r and r[key].get("mean_ms",0)>0 for _,r,_ in rs):
                    x,y=[statistics.median([r[key]["mean_ms"] for n,r,_ in rs if n==mode]) for mode in ("A","B")]
                    scopes[key]={"A":x,"B":y,"change_percent":100*(y/x-1)}
        out.append({"stage":label,"matched":match,"telemetry_present":bool(telemetry),"visits":len(rs),
            "repeat_mean_spread_percent":{"A":spread("A"),"B":spread("B")},
            "matched_scopes":scopes,
            "environment":environment_summary([dict(r,_mode=n) for n,r,_ in rs],lambda r:r["_mode"]),
            "mean_change_percent":mean,"p99_change_percent":p99,
            "decision":"inconclusive" if mean is None else ("regression" if mean>5 or p99>10 else "within_limits")})
    return out

def compare_builds(opt,folder):
    project,manifest=prepare_project(folder,opt.reference,opt.candidate)
    visits=[];runs=[];ids={}
    for i,mode in enumerate("ABBA"):
        shutil.copy2(folder/(mode+".dll"),project/DLL)
        if digest(project/DLL)!=manifest["dll_sha256"][mode]:raise ValueError("isolated DLL copy mismatch")
        name=f"{i+1}_{mode}"
        data,run=(render_visit(project,folder,name,opt.stage,i%2==1) if opt.rendered else simulate(project,folder,name,opt.stage,opt.ticks,i%2==1))
        if mode in ids and ids[mode]!=data["native_build"]:raise ValueError("build identity changed between visits")
        ids[mode]=data["native_build"];visits.append((mode,data));runs.append(run)
    if ids["A"]==ids["B"]:raise ValueError("DLL builds not distinguished")
    if digest(ROOT/DLL)!=manifest["live_dll_sha256"]:raise ValueError("live DLL changed externally during experiment")
    rows=matched_render(visits) if opt.rendered else matched_accel(visits)
    complete=all(r["matched"] and (not opt.rendered or r["decision"]!="inconclusive") for r in rows)
    regression=any(r.get("decision")=="regression" for r in rows)
    return {"mode":"fixed_render" if opt.rendered else "headless_fixed_ticks","sequence":"ABBA","build_ids":ids,
            "manifest":manifest,"rows":rows,"runs":runs,"complete":complete,
            "decision":"inconclusive" if not complete else ("regression" if regression else "diagnostic_pass"),
            "live_fps_certified":False,"production_dll_untouched":True}

def resident_admitted(requested,active,accepted,fallbacks,expected,candidate):
    if candidate:return requested is True and active is True and fallbacks==0 and accepted>=expected
    return not requested and not active and accepted==0 and fallbacks==0

def engine7_fallback_trace(opt,folder):
    data,run=render_visit(ROOT,folder,"fallback_trace",opt.stage,False,("--engine7-resident",),"engine7_fixed_render_diagnostic.gd")
    counts={}
    stage=None
    log=ROOT/run["log"]
    for line in log.read_text(encoding="utf-8",errors="replace").splitlines():
        if line.startswith("FIXED_BEGIN "):stage=json.loads(line.split(" ",1)[1])["label"]
        if line.startswith("ENGINE7_REJECTION "):
            r=json.loads(line.split(" ",1)[1])
            key=(stage,r["reason"],r.get(r["reason"]) or r["reason"])
            counts[key]=counts.get(key,0)+1
    rows=[{"stage":a,"layer":b,"reason":c,"frames":n} for (a,b,c),n in sorted(counts.items())]
    admission=[{"stage":r["label"],"pass":r["pass"],"fallbacks":r["native"].get("engine7_resident_fallback_frames",0),"accepted":r["native"].get("engine7_resident_accepted_frames",0),"active":r["native"].get("engine7_resident_active",False)} for r in data["rows"]]
    return {"complete":True,"rejections":rows,"visits":admission,"run":run,"timing_certified":False,"production_activated":False}

def compare_switch(opt,folder):
    # Explicit, allowlisted diagnostic switches; never mutate live settings.
    before=digest(ROOT/DLL)
    inputs={name:digest(ROOT/name) for name in ("tests/engine6_ai_fixed_render.gd","ui/skill_bar/battle_skill_bar.gd")}
    visits=[];runs=[];ids=set();admission_failures=[]
    for i,mode in enumerate("ABBA"):
        extra=(("--engine7-resident",) if mode=="B" else ()) if opt.switch=="engine7-resident" else (f"--{opt.switch}="+("on" if mode=="B" else "off"),)
        data,run=render_visit(ROOT,folder,f"{i+1}_{mode}",opt.stage,i%2==1,extra)
        if opt.switch=="engine7-resident":
            for row in data["rows"]:
                n=row["native"]
                if not resident_admitted(n.get("engine7_resident_requested",False),n.get("engine7_resident_active",False),n.get("engine7_resident_accepted_frames",0),n.get("engine7_resident_fallback_frames",0),row["physics_ticks"]*row["frames_per_tick"],mode=="B"):
                    admission_failures.append({"stage":row["label"],"visit":i+1,"pass":row["pass"],"mode":mode,"fallbacks":n.get("engine7_resident_fallback_frames",0),"accepted":n.get("engine7_resident_accepted_frames",0),"error":n.get("engine7_resident_error","")})
        visits.append((mode,data));runs.append(run);ids.add(data["native_build"])
    if len(ids)!=1 or digest(ROOT/DLL)!=before or any(digest(ROOT/name)!=h for name,h in inputs.items()):
        raise ValueError("build or diagnostic input changed during switch comparison")
    rows=matched_render(visits)
    for row in rows:
        if any(x["stage"]==row["stage"] for x in admission_failures):row["decision"]="admission_failed"
    complete=not admission_failures and all(r["matched"] and r["decision"]!="inconclusive" for r in rows)
    regression=any(r["decision"]=="regression" for r in rows)
    return {"mode":"fixed_render_switch","admission_failures":admission_failures,"switch":opt.switch,"sequence":"ABBA","native_build":ids.pop(),"source_sha256":inputs,
            "rows":rows,"runs":runs,"complete":complete,
            "decision":"inconclusive" if not complete else ("regression" if regression else "diagnostic_pass"),
            "live_fps_certified":False,"production_dll_untouched":True}

def verify(opt,folder):
    from run_engine6_local_gate import CASES,validate_marker,verify_native_ownership_log
    if opt.level=="full":
        run=execute([sys.executable,"tools/run_engine6_local_gate.py","--output",str(folder/"full"),"--timeout","60"],folder/"full.runner.log")
        p=folder/"full/result.json";data=load_json(p) if p.exists() else {}
        return {"mode":"full_headless","complete":not run["exit"] and data.get("complete",False),"checks":sum(r["checks"] for r in data.get("tests",[])),"suites":len(data.get("tests",[])),"run":run,"release_certified":False}
    selection=plan(changed(opt.base))
    wanted=set(opt.case or selection["quick_cases"])
    if not wanted:raise ValueError("no selected game fixture; use --case or validate tooling directly")
    if not wanted<={r[0] for r in CASES}:raise ValueError("unknown fixture")
    rows=[]
    for label,script,marker,minimum,args,headless in CASES:
        if label not in wanted:continue
        run,log=godot_run(ROOT,folder,label,script,args,timeout=60)
        row={"label":label,**run}
        try:
            if run["exit"]:raise ValueError("fixture failed")
            row["checks"]=validate_marker(log,marker,minimum,headless)
            if label=="owner":verify_native_ownership_log(log)
            # Scale reference validation is mandatory at full level; quick
            # scale fixture reports only functional completion.
        except (ValueError,RuntimeError,OSError) as e:row["failure"]=str(e)
        rows.append(row)
        if "failure" in row:break
    return {"mode":"quick_headless","complete":len(rows)==len(wanted) and not any("failure" in r for r in rows),
            "rows":rows,"selection":selection,"scale_reference_checked":False,"release_certified":False}

def diagnose(path):
    data=load_json(path)
    rows=data.get("rows") or data.get("live",[]);out=[]
    for r in rows:
        m=r.get("metrics",{})
        phases={k:v["mean_ms"] for k,v in m.items() if k in ("physics_total","engine6_present","render_server_cpu","render_server_gpu","process_cpu") and isinstance(v,dict) and "mean_ms" in v}
        frame=m.get("frame_interval",r.get("frame",{}))
        if phases or frame:
            out.append({"stage":r.get("label",r.get("tag")),"mean_fps":round(1000/frame["mean_ms"],2) if frame.get("mean_ms",0)>0 else None,
                        "p99_ms":frame.get("p99_ms"),"largest_measured_scope":max(phases,key=phases.get) if phases else None,"mean_scope_ms":phases})
    if not out:raise ValueError("unsupported or empty diagnostic JSON")
    return {"rows":out,"scope_warning":"nested/offset scopes are not additive; descriptive only, not causal","evidence":relative(path)}

def collect_rendered(opt,folder,profile=False):
    if not opt.rendered:raise ValueError("explicit --rendered permission required")
    if profile:
        script="engine6_ai_tail.gd";filename="engine6_tail_profile.json"
        args=["--dev-maps",f"--stage={opt.stage}",f"--seconds={opt.seconds}","--engine6-renderer"]
    else:
        script="engine6_ai_live.gd";filename="engine6_live_fps.json"
        args=["--dev-maps","--live-only",f"--stage={opt.stage}"]
        flag={2:None,6:"--long-live",12:"--endurance-live",30:"--extended-live"}[opt.seconds]
        if flag:args.append(flag)
        if getattr(opt,"resident",False):args.append("--engine7-resident")
        elif not getattr(opt,"default_renderer",False):args.append("--engine6-renderer")
    run,log=godot_run(ROOT,folder,"profile" if profile else "live",script,args,True,320 if opt.seconds==30 else 150)
    if run["exit"] or run["errors"]:raise RuntimeError(f"render collection failed: {run}")
    data=isolated_evidence(ROOT,log,filename)
    expected=set(STAGES if opt.stage=="all" else (opt.stage,))
    rows=data["rows" if profile else "live"]
    if data["failed"] or len(rows)!=len(expected) or {r["label"] for r in rows}!=expected:
        raise ValueError("incomplete rendered coverage")
    evidence=folder/filename;write_json(evidence,data)
    result=diagnose(evidence)
    result.update({"mode":"detailed_live_profile" if profile else "live_fps_sample","run":run,
                   "sample_seconds_per_stage":opt.seconds,"release_certified":False})
    if not profile:
        for r in rows:
            if r["measure_usec"]!=opt.seconds*1000000 or r["ticks"]<(opt.seconds+2)*60-8 or r["legacy"]!=0 or r["frame"]["n"]<=0:
                raise ValueError("invalid live coverage")
        expect_resident=getattr(opt,"resident",False) or getattr(opt,"default_renderer",False)
        result["admission_failures"]=[{"stage":r["label"],"fallbacks":r.get("resident_fallbacks",0),"accepted":r.get("resident_accepted",0),"active":r.get("resident_active",False)} for r in rows if not resident_admitted(r.get("resident_requested",False),r.get("resident_active",False),r.get("resident_accepted",0),r.get("resident_fallbacks",0),r["frame"]["n"],expect_resident)]
        result["renderer_mode"]="engine7-default" if getattr(opt,"default_renderer",False) else "engine7-resident" if expect_resident else "engine6"
        result["floor_failures"]=[r["label"] for r in rows if r["frame"]["mean_ms"]>2]
        result["target_failures"]=[r["label"] for r in rows if r["frame"]["mean_ms"]>1000/650]
        result["full_live_sample"]=opt.stage=="all" and opt.seconds==30
        if result["full_live_sample"]:
            from check_engine6_performance import live_target_check
            result["floor_failures"]=live_target_check(data,500)
            result["target_failures"]=live_target_check(data,650)
        result["decision"]="admission_failed" if result["admission_failures"] else "floor_missed" if result["floor_failures"] else ("target_missed" if result["target_failures"] else "sample_targets_met")
    return result

def historical_dense_summary(reference,candidate,units=1000):
    """Compare observations, never certify a regression across changed workloads."""
    def pick(data):
        if isinstance(data,dict):
            if data.get("failed"):raise ValueError("failed historical fixture")
            data=data["scale"]
        rows=[r for r in data if r.get("units")==units and r.get("active") and r.get("batch")]
        if len(rows)!=1:raise ValueError("expected one active batched roster per evidence file")
        r=rows[0]
        if not (r["raised"] and r["raise_complete"] and r["min_presented"]==units and r["max_culled"]==0 and r["physics_ticks"]>=350 and r["shots"]>=10 and r["engine6"]["legacy_ai_ticks"]==0):
            raise ValueError("incomplete historical dense coverage")
        return r
    a,b=pick(reference),pick(candidate)
    keys=("frame_interval","physics_total","battle_ai_total","engine6_present","process_cpu","render_server_cpu","render_server_gpu","world_draw_cpu")
    def timing(r,k):
        v=r["metrics"][k]["mean_ms"]
        if not isinstance(v,(int,float)) or not math.isfinite(v) or v<=0:raise ValueError("invalid dense timing: "+k)
        return v
    scopes={}
    for k in keys:
        x,y=timing(a,k),timing(b,k)
        scopes[k]={"reference_ms":x,"candidate_ms":y,"delta_ms":y-x,"ratio":y/x}
    settings={k:[a["metadata"].get(k),b["metadata"].get(k)] for k in ("window","renderer","gpu","cpu","engine","debug_build","fps_cap","vsync")}
    workload={k:[a.get(k),b.get(k)] for k in ("start_checksum","end_checksum","view","zoom","peak_bullets","physics_ticks","min_units","min_presented","max_culled","shots","fixture_deaths")}
    return {"mode":"historical_dense_observations","units":units,"reference_fps":1000/scopes["frame_interval"]["reference_ms"],
            "candidate_fps":1000/scopes["frame_interval"]["candidate_ms"],"scopes":scopes,"settings":settings,"workload":workload,
            "settings_differences":[k for k,v in settings.items() if v[0]!=v[1]],
            "workload_differences":[k for k,v in workload.items() if v[0]!=v[1]],
            "matched_ab":False,"causal_regression_certified":False,
            "largest_scope_increase":max((k for k in keys if k not in ("frame_interval","process_cpu")),key=lambda k:scopes[k]["delta_ms"]),
            "note":"Nested and offset scopes are not additive; old/new gameplay and render workloads differ. Reproduce both revisions at equal resolution and test feature cohorts before attributing causality."}

def dense_revision_sweep(opt,folder):
    """Use independent full runtime trees and their own imported resources."""
    revisions=[git("rev-parse","--verify","--end-of-options",rev+"^{commit}") for rev in opt.revisions]
    if not 2<=len(revisions)<=4 or len(set(revisions))!=len(revisions):
        raise ValueError("select two to four distinct revisions")
    fixture=ROOT/"tests/engine6_ai_historical_dense.gd"
    live_hash=digest(ROOT/DLL)
    manifest={"revisions":revisions,"resolution":opt.resolution,"fixture_sha256":digest(fixture),
              "live_dll_sha256":live_hash,"runs":[],"matched_ab":False}
    write_json(folder/"manifest.json",manifest)
    for i,rev in enumerate(revisions):
        label=f"{i}_{rev[:8]}"
        project=folder/label;project.mkdir()
        paths=["project.godot","arena.tscn","icon.svg","icon.svg.import","art","battlefield","combat","player","systems","ui","tests","native/bullet_simulation.gdextension",DLL]
        if git("ls-tree","--name-only",rev,"native/bullet_simulation.gdextension.uid"):
            paths.append("native/bullet_simulation.gdextension.uid")
        row={"revision":rev,"label":label,"project":relative(project)}
        manifest["runs"].append(row)
        write_json(folder/"manifest.json",manifest)
        try:
            row["extraction"]=stream_archive(rev,paths,project)
            row["dll_sha256"]=digest(project/DLL)
            row["base_fixture_sha256"]=digest(project/"tests/engine6_render_scale_test.gd")
            (project/"tools").mkdir()
            shutil.copy2(ROOT/"tools/run_quiet.py",project/"tools/run_quiet.py")
            shutil.copy2(fixture,project/"tests/engine6_ai_historical_dense.gd")
            # Never copy current .godot caches into a different revision.
            import_log=folder/(label+"_import.log")
            row["import"]=execute([sys.executable,str(project/"tools/run_quiet.py"),"--isolate-user-data","--timeout","120","--log",str(import_log),"godot","--","--editor","--import"],folder/(label+"_import_runner.log"),project)
            row["import"]["errors"]=errors(import_log)
            if row["import"]["exit"] or row["import"]["errors"]:raise RuntimeError("isolated import failed")
            run,log=godot_run(project,folder,label,"engine6_ai_historical_dense.gd",("--dev-maps",f"--resolution={opt.resolution}","--engine6-renderer"),True,45)
            row["run"]=run
            if run["exit"] or run["errors"]:raise RuntimeError("isolated dense fixture failed")
            data=isolated_evidence(project,log,"engine6_ai_historical_dense.json")
            if len(data)!=1:raise ValueError("historical sample count mismatch")
            expected={"1080p":"(1920, 1080)","1440p":"(2560, 1440)"}[opt.resolution]
            if data[0]["metadata"]["window"]!=expected:raise ValueError("historical resolution mismatch")
            comparison=historical_dense_summary(data,data)
            row["fps"]=comparison["candidate_fps"]
            row["p99_ms"]=data[0]["metrics"]["frame_interval"]["p99_ms"]
            row["present_ms"]=comparison["scopes"]["engine6_present"]["candidate_ms"]
            row["physics_ms"]=comparison["scopes"]["physics_total"]["candidate_ms"]
            row["peak_bullets"]=data[0]["peak_bullets"]
            row["evidence"]=relative(folder/(label+".json"))
            write_json(folder/(label+".json"),data)
            row["success"]=True
        except (RuntimeError,ValueError,OSError,KeyError,subprocess.SubprocessError) as e:
            row["success"]=False;row["error"]=str(e)
        write_json(folder/"manifest.json",manifest)
        if digest(ROOT/DLL)!=live_hash:raise RuntimeError("live DLL changed during historical sweep")
    good=[r for r in manifest["runs"] if r["success"]]
    manifest["complete"]=len(good)==len(revisions)
    manifest["comparisons"]=[{"reference":a["revision"],"candidate":b["revision"],
                              **historical_dense_summary(load_json(ROOT/a["evidence"]),load_json(ROOT/b["evidence"]))}
                             for a,b in zip(good,good[1:])]
    write_json(folder/"manifest.json",manifest)
    return manifest

def collect_dense(folder,resolution="1440p"):

    run,log=godot_run(ROOT,folder,"dense1000","engine6_bounded_gpu_scale.gd",("--dev-maps","--batch-1000",f"--resolution={resolution}","--engine6-renderer"),True,45)
    if run["exit"] or run["errors"]:raise RuntimeError(f"dense collection failed: {run}")
    data=isolated_evidence(ROOT,log,"engine6_bounded_gpu_batch.json")
    if len(data)!=1:raise ValueError("invalid dense coverage")
    r=data[0]
    if r["units"]!=1000 or not r["active"] or not r["batch"] or not r["raised"] or not r["raise_complete"] or r["shots"]<10 or r["physics_ticks"]<350 or r["engine6"]["legacy_ai_ticks"]!=0:
        raise ValueError("incomplete active dense workload")
    if r["min_presented"]!=1000 or r["max_culled"]!=0:raise ValueError("dense roster not fully visible")
    if r["engine6"].get("fx_gpu_info_failed",False) or ("fx_gpu_info_frames" in r["engine6"] and r["engine6"]["fx_gpu_info_frames"]<=0):
        raise ValueError("production dense GPU info policy did not complete")
    expected_window={"1080p":"(1920, 1080)","1440p":"(2560, 1440)"}[resolution]
    if r["metadata"]["window"]!=expected_window:raise ValueError("dense resolution mismatch")
    f=r["metrics"]["frame_interval"]
    if any(not math.isfinite(f[k]) or f[k]<=0 for k in ("mean_ms","p99_ms","max_ms")):
        raise ValueError("invalid dense frame statistics")
    write_json(folder/"dense1000.json",data)
    return {"mode":"active_dense_sample","units":1000,"mean_fps":1000/f["mean_ms"],"p99_ms":f["p99_ms"],"max_ms":f["max_ms"],
            "ticks":r["physics_ticks"],"all_visible":True,"revived":True,"resolution":resolution,"run":run,"p99_target_met":f["p99_ms"]<=16.67,
            "release_certified":False,"matched_ab":False,"gpu_info_frames":r["engine6"].get("fx_gpu_info_frames",0),"gpu_info_failed":r["engine6"].get("fx_gpu_info_failed",False)}

def dense_matched_summary(data,switch):
    rows=data["rows"]
    if not data["complete"] or data["checks"]<24 or data["cap"]!=0 or data["vsync"]!=0 or data["profile_schema"]!="dense_fixed_v1" or len(rows)!=4:
        raise ValueError("incomplete dense fixed run")
    if [r["mode"] for r in rows]!=list("ABBA") or [r["pass"] for r in rows]!=list(range(4)):
        raise ValueError("dense mode order mismatch")
    ref=rows[0]
    for r in rows:
        if r["label"]!="dense1000" or r["switch"]!=switch or r["native_build"]!=ref["native_build"] or r["physics_ticks"]!=420 or r["warmup_ticks"]!=120 or r["frames_per_tick"]!=1 or len(r["trace"])!=420 or r["min_presented"]!=1000 or r["max_culled"]!=0 or not r["revived"] or r["shots"]<10 or r["legacy_ai_ticks"]!=0 or r["end_unix"]<=r["start_unix"]:
            raise ValueError("dense fixed coverage mismatch")
        if switch=="gpu-info":
            w=r.get("native_sections",{})
            keys=("gpu_info_frames","gpu_info_style_builds","gpu_info_texture_bytes","gpu_info_texture_uploads")
            if any(type(w.get(k)) is not int or w[k]<0 for k in keys) or any((w[k]>0)!=(r["mode"]=="B") for k in keys):
                raise ValueError("missing actual GPU info comparison coverage")
        for key in ("frame","physics","render_cpu","render_gpu","draw_calls"):
            if r[key]["samples"]!=300 or not math.isfinite(r[key]["mean_ms"]) or r[key]["mean_ms"]<=0 or not math.isfinite(r[key]["p99_ms"]) or r[key]["p99_ms"]<=0:
                raise ValueError("invalid dense fixed statistics")
    match=all(all(r[k]==ref[k] for k in ("start_state","trace","trace_sha256","shots","window")) for r in rows)
    scopes={}
    telemetry=all(r.get("gpu_samples") for r in rows) and not data.get("telemetry_error")
    if match and telemetry:
        for key in ("frame","physics","render_cpu","render_gpu","draw_calls"):
            a,b=[statistics.median([r[key]["mean_ms"] for r in rows if r["mode"]==m]) for m in "AB"]
            scopes[key]={"A":a,"B":b,"change_percent":100*(b/a-1)}
    p99=([statistics.median([r["frame"]["p99_ms"] for r in rows if r["mode"]==m]) for m in "AB"] if scopes else None)
    p99_change=100*(p99[1]/p99[0]-1) if p99 else None
    decision="inconclusive" if not scopes else ("regression" if scopes["frame"]["change_percent"]>5 or p99_change>10 else "within_limits")
    return {"mode":"dense_fixed_matched","switch":switch,"matched":match,"telemetry_present":bool(telemetry),"decision":decision,
            "ticks_per_visit":420,"visits":4,"samples_per_visit":300,"native_build":ref["native_build"],"scopes":scopes,
            "p99_ms":p99,"p99_change_percent":p99_change,"live_fps_certified":False,
            "environment":environment_summary(rows,lambda r:r["mode"]),
            "mean_repeat_spread_percent":{m:100*(max(v)-min(v))/statistics.median(v) for m in "AB" for v in [[r["frame"]["mean_ms"] for r in rows if r["mode"]==m]]}}

def dense_matched(opt,folder):
    from run_engine6_fixed_trace import NvmlSampler
    inputs={name:digest(ROOT/name) for name in (DLL,"tests/engine6_ai_dense_matched.gd","tests/engine6_bounded_gpu_scale.gd","battlefield/arena.gd","battlefield/army/engine6_campaign.gd","ui/skill_bar/battle_skill_bar.gd")}
    with NvmlSampler() as monitor:
        run,log=godot_run(ROOT,folder,"dense_fixed","engine6_ai_dense_matched.gd",("--dev-maps",f"--switch={opt.switch}","--engine6-renderer"),True,100)
    if run["exit"] or run["errors"]:raise RuntimeError(f"dense fixed failed: {run}")
    data=isolated_evidence(ROOT,log,"engine6_ai_dense_matched.json")
    data["telemetry_error"]=monitor.error
    for r in data["rows"]:
        r["gpu_samples"]=[x for x in monitor.rows if r["start_unix"]<=x["unix"]<=r["end_unix"]]
    write_json(folder/"dense_fixed.json",data)
    result=dense_matched_summary(data,opt.switch)
    if any(digest(ROOT/name)!=h for name,h in inputs.items()):raise ValueError("dense input changed during measurement")
    result["source_sha256"]=inputs
    result["run"]=run
    if opt.switch in ("profile-sections","gpu-info"):
        result["native_sections"]=[{"mode":r["mode"],"pass":r["pass"],"sections":r.get("native_sections",{})} for r in data["rows"]]
    return result

def marginal_summary(data):
    rows=data if isinstance(data,list) else data["rows"]
    out=[]
    def mean(v):return v.get("mean_ms",v.get("mean"))
    for r in rows:
        a,b=r["baseline"],r["restored"]
        if mean(a["calls"])!=mean(b["calls"]):raise ValueError("layer visibility restoration failed")
        center={k:(mean(a[k])+mean(b[k]))/2 for k in ("cpu","gpu","calls")}
        hidden=[]
        for k,x in r["hidden"].items():
            bracket=r.get("brackets",{}).get(k)
            local_a,local_b=bracket if bracket else (a,b)
            if mean(local_a["calls"])!=mean(local_b["calls"]):raise ValueError("group restoration calls differ: "+k)
            local={name:(mean(local_a[name])+mean(local_b[name]))/2 for name in center}
            delta={name:local[name]-mean(x[name]) for name in center}
            drift={name:abs(mean(local_a[name])-mean(local_b[name])) for name in ("cpu","gpu")}
            reliable=bool(bracket) and all(drift[name]<=local[name]*.10 and delta[name]>drift[name] for name in ("cpu","gpu"))
            hidden.append({"group":k,**{name+"_removed":round(delta[name],4) for name in center},
                           "local_cpu_drift_ms":round(drift["cpu"],4),"local_gpu_drift_ms":round(drift["gpu"],4),
                           "cpu_evidence":"stable_positive" if bracket and drift["cpu"]<=local["cpu"]*.10 and delta["cpu"]>drift["cpu"] and delta["calls"]>0 else "noisy_or_unresolved",
                           "both_timing_scopes_stable_positive":reliable and delta["calls"]>0})
        out.append({"stage":r.get("label","dense"+str(r["units"])),"units":r["units"],"baseline":center,
                    "restore_cpu_delta_ms":round(mean(b["cpu"])-mean(a["cpu"]),4),
                    "groups":sorted(hidden,key=lambda x:-x["calls_removed"])})
    return out

def attribute(opt,folder):
    dense=opt.stage=="dense1000"
    script="engine6_dense_render_profile.gd" if dense else "engine6_ai_attribution.gd"
    filename="engine6_dense_render_profile.json" if dense else "engine6_draw_attribution.json"
    args=("--dev-maps","--only-1000","--bracket") if dense else ("--dev-maps",f"--stage={opt.stage}")
    run,log=godot_run(ROOT,folder,"attribution",script,args+("--engine6-renderer",),True,90)
    if run["exit"] or run["errors"]:raise RuntimeError(f"attribution failed: {run}")
    data=isolated_evidence(ROOT,log,filename)
    rows=marginal_summary(data)
    expected={"gate","hall"} if opt.stage=="gate-hall" else {opt.stage}
    if {r["stage"] for r in rows}!=expected or len(rows)!=len(expected):raise ValueError("incomplete attribution")
    write_json(folder/filename,data)
    return {"mode":"frozen_layer_marginal","rows":rows,"run":run,"note":"local visible/hidden/visible controls; timing marked noisy if drift exceeds 10% or the measured effect; overlapping groups are not additive; not causal live FPS"}

def metrics():
    rows=[]
    for p in sorted(OUT.glob("*/result.json")):
        try:rows.append(load_json(p))
        except (ValueError,OSError):continue
    by={}
    for r in rows:
        k=r["command"];by.setdefault(k,[]).append(r)
    return {"runs":len(rows),"slowest_runs":[{"command":r["command"],"seconds":r["elapsed_seconds"],"evidence":r.get("evidence"),"success":r["success"]} for r in sorted(rows,key=lambda r:-r["elapsed_seconds"])[:5]],"by_command":{k:{"count":len(rs),"total_seconds":round(sum(r["elapsed_seconds"] for r in rs),3),
            "median_seconds":round(statistics.median(r["elapsed_seconds"] for r in rs),3),
            "failures":sum(not r["success"] for r in rs)} for k,rs in by.items()},"note":"local completed runs only; no projected savings"}

def work_index(stage,ticks):
    return OUT/"work_cache"/f"{stage}_{ticks}.json"

def find_work_cache(stage,ticks,current):
    index=work_index(stage,ticks)
    if not index.is_file():return None,"no prior indexed evidence"
    try:
        entry=load_json(index)
        path=record_path(entry["path"])
        if entry["sha256"]!=digest(path):raise ValueError("cache file digest changed")
        value=load_json(path)
        recipe=value["recipe"]
        if (recipe["stage"],recipe["ticks"])!=(stage,ticks):raise ValueError("cache workload mismatch")
        result=work_evidence.reuse(value,current)
        result["source_evidence"]=relative(path)
        return result,None
    except (RuntimeError,ValueError,KeyError,OSError,TypeError) as e:
        return None,str(e)

def run_work(folder,stage,ticks,reference=None,before=None):
    if before is None:before=work_evidence.inputs(ROOT)
    data,run=simulate(ROOT,folder,"work",stage,ticks,work=True)
    after=work_evidence.inputs(ROOT)
    if before!=after:raise ValueError("work inputs changed during execution")
    packed=work_evidence.package(data,before)
    write_json(folder/"work_evidence.json",packed)
    result={"recipe":packed["recipe"],"work":work_evidence.validate(data)["work"],"inputs":before,"run":run,
            "concurrent_play":play_mode(),"timing_certified":False,"fps_measured":False,"fresh_execution":True}
    if reference is not None:
        result["comparison"]=work_evidence.compare(work_evidence.unpack(reference),data)
        result["same_inputs"]=before==reference["inputs"]
        result["repeatable"]=result["comparison"]["work_equal"] if result["same_inputs"] else None
    # Index only a valid fresh result; do not promote a failed repeat.
    if reference is None or (result["comparison"]["matched"] and result["repeatable"] is not False):
        path=folder/"work_evidence.json"
        write_json(work_index(stage,ticks),{"path":relative(path),"sha256":digest(path)})
    return result

def play_guard(opt):
    if not play_mode():return
    if opt.cmd in ("status","inspect","plan","diagnose","history","metrics","historical-dense","play-mode","work-compare","work-reuse","work-state","impact"):
        return
    if opt.cmd=="engine7-check":return
    if opt.cmd=="work" and opt.ticks<=120:return
    # replay derives its limits from validated evidence before any child launch.
    if opt.cmd=="work-replay":return
    if opt.cmd=="simulate" and opt.stage!="all" and opt.ticks<=120 and not opt.repeat:
        return
    if opt.cmd=="verify" and opt.level=="quick" and opt.case and len(opt.case)==1 and opt.case[0] in ("health_style","shield_terms","local_raise"):
        return
    raise ValueError("concurrent play active: no rendered runs, benchmarks, builds, full gates or multi-stage simulation; use short headless checks only")

def main():
    parser=argparse.ArgumentParser(description=__doc__)
    sub=parser.add_subparsers(dest="cmd",required=True)
    sub.add_parser("status")
    p=sub.add_parser("engine7-check",help="bounded packet checks; report whether native schema 2 was exercised");p.add_argument("--require-native",action="store_true",help="fail unless the loaded DLL provides schema 2")
    p=sub.add_parser("engine7-fallback-trace");p.add_argument("--stage",choices=(*STAGES,"all"),default="all");p.add_argument("--rendered",action="store_true",required=True,help="diagnostic actual fixed trace rejection reasons, not timing evidence")
    p=sub.add_parser("engine7-map-lifecycle");p.add_argument("--rendered",action="store_true",required=True,help="repeated actual F5/F10 renderer owner lifetime gate")
    p=sub.add_parser("engine7-lifecycle");p.add_argument("--rendered",action="store_true",required=True,help="repeated independent resident resource lifetime gate")
    p=sub.add_parser("engine7-live-scale");p.add_argument("--rendered",action="store_true",required=True,help="bounded matched real tick and renderer workload")
    p=sub.add_parser("engine7-mixed-scale");p.add_argument("--rendered",action="store_true",required=True,help="bounded all-visible mixed army composition gate");p.add_argument("--profile",action="store_true",help="bounded matched frozen-snapshot renderer timing; not live FPS certification");p.add_argument("--precision",action="store_true",help="isolate air semantic kinds at mismatching pixels")
    p=sub.add_parser("engine7-packed-scale");p.add_argument("--rendered",action="store_true",required=True,help="bounded packed topology fragmentation raster gate")
    p=sub.add_parser("engine7-campaign-route");p.add_argument("--rendered",action="store_true",required=True,help="bounded default F5/F10 shared renderer gate");p.add_argument("--reference",action="store_true",help="exercise explicit Engine6 rollback through the same routes")
    p=sub.add_parser("engine7-composition-gpu");p.add_argument("--rendered",action="store_true",required=True,help="whole native composition raster and atomic fallback gate")
    p=sub.add_parser("engine7-air-gpu");p.add_argument("--rendered",action="store_true",required=True,help="resident air GPU parity gate");p.add_argument("--packed",action="store_true",help="force ordered topology pages in bounded raster fixture")
    p=sub.add_parser("engine7-underlay-gpu");p.add_argument("--rendered",action="store_true",required=True,help="resident threat and exact mixed underlay gate");p.add_argument("--packed",action="store_true",help="force ordered topology pages in bounded raster fixture")
    p=sub.add_parser("engine7-ring-gpu");p.add_argument("--rendered",action="store_true",required=True,help="resident team ring exact raster gate")
    p=sub.add_parser("engine7-warning-gpu");p.add_argument("--rendered",action="store_true",required=True,help="resident ranged warning exact raster gate");p.add_argument("--packed",action="store_true",help="force ordered topology pages in bounded raster fixture")
    p=sub.add_parser("engine7-projectile-gpu");p.add_argument("--rendered",action="store_true",required=True,help="isolated resident projectile exact raster gate");p.add_argument("--packed",action="store_true",help="force ordered topology pages in bounded raster fixture")
    p=sub.add_parser("engine7-info-gpu");p.add_argument("--rendered",action="store_true",required=True,help="isolated resident information exact raster gate")
    p=sub.add_parser("engine7-mixed-gpu");p.add_argument("--rendered",action="store_true",required=True,help="isolated native mixed-body exact raster gate")
    p=sub.add_parser("engine7-gpu");p.add_argument("--rendered",action="store_true",required=True,help="explicit permission, isolated actual GPU body raster gate")
    p=sub.add_parser("work");p.add_argument("--stage",choices=STAGES,default="hall");p.add_argument("--ticks",type=int,choices=range(60,3601),metavar="60..3600",default=60);p.add_argument("--reuse",action="store_true",help="reuse explicit exact-provenance local evidence, not a fresh run")
    p=sub.add_parser("work-replay");p.add_argument("evidence")
    p=sub.add_parser("work-compare");p.add_argument("reference");p.add_argument("candidate")
    p=sub.add_parser("work-reuse");p.add_argument("evidence")
    p=sub.add_parser("work-state");p.add_argument("evidence");p.add_argument("--tick",type=int,required=True)
    p=sub.add_parser("impact");p.add_argument("path")
    p=sub.add_parser("play-mode");p.add_argument("mode",choices=("on","off","status"))
    p=sub.add_parser("inspect");p.add_argument("term");p.add_argument("--limit",type=int,default=20)
    p=sub.add_parser("plan");p.add_argument("--base",default="HEAD")
    p=sub.add_parser("simulate");p.add_argument("--stage",choices=(*STAGES,"all"),default="all");p.add_argument("--ticks",type=int,choices=range(60,3601),metavar="60..3600",default=600);p.add_argument("--repeat",action="store_true")
    p=sub.add_parser("compare-builds");p.add_argument("--reference",required=True);p.add_argument("--candidate",default="HEAD");p.add_argument("--stage",choices=(*STAGES,"all"),default="hall");p.add_argument("--ticks",type=int,choices=range(60,3601),metavar="60..3600",default=600);p.add_argument("--rendered",action="store_true",help="requires explicit rendered test permission")
    p=sub.add_parser("compare-switch");p.add_argument("--switch",choices=("hud-outer","pose-optimizations","engine7-resident"),required=True);p.add_argument("--stage",choices=(*STAGES,"all"),default="hall");p.add_argument("--rendered",action="store_true",required=True)
    p=sub.add_parser("verify");p.add_argument("--level",choices=("quick","full"),default="quick");p.add_argument("--base",default="HEAD");p.add_argument("--case",action="append")
    p=sub.add_parser("diagnose");p.add_argument("evidence")
    p=sub.add_parser("history");p.add_argument("--query",default="")
    sub.add_parser("metrics")
    p=sub.add_parser("dense-match");p.add_argument("--switch",choices=("control","hud-outer","pose-optimizations","profile","profile-sections","info-circle","air-batch","layer-retention","local-info","gpu-info"),default="control");p.add_argument("--rendered",action="store_true",required=True)
    p=sub.add_parser("attribute");p.add_argument("--stage",choices=("gate-hall","gate","hall","dense1000"),default="gate-hall");p.add_argument("--rendered",action="store_true",required=True)
    p=sub.add_parser("dense");p.add_argument("--rendered",action="store_true",required=True);p.add_argument("--resolution",choices=("1080p","1440p"),default="1440p")
    p=sub.add_parser("dense-revisions");p.add_argument("--revisions",nargs="+",required=True);p.add_argument("--resolution",choices=("1080p","1440p"),default="1080p");p.add_argument("--rendered",action="store_true",required=True)
    p=sub.add_parser("historical-dense");p.add_argument("candidate",help="existing raw dense JSON under performance_reports");p.add_argument("--reference",default="7a0d863",help="Git revision containing historical render lifetime evidence")
    for command,seconds in (("live",(2,6,12,30)),("profile",(2,6,8,12))):
        p=sub.add_parser(command)
        p.add_argument("--stage",choices=(*STAGES,"all"),default="hall")
        p.add_argument("--seconds",type=int,choices=seconds,default=6)
        if command=="live":
            renderer=p.add_mutually_exclusive_group()
            renderer.add_argument("--resident",action="store_true",help="explicit Engine7 route; verify all frames admitted")
            renderer.add_argument("--default-renderer",action="store_true",help="no renderer override; verify production default admission")
        p.add_argument("--rendered",action="store_true",required=True)

    sub.add_parser("build",help="explicit native deploy via existing guarded tool")
    sub.add_parser("finalize",help="full headless gate only; never stages/pushes unrelated changes")
    opt=parser.parse_args();start=time.perf_counter();folder=None
    success=True
    try:
        play_guard(opt)
        if opt.cmd=="play-mode":
            if opt.mode!="status":set_play_mode(opt.mode=="on")
            result={"concurrent_play":play_mode(),"audio":"Dummy","rendered_allowed":False if play_mode() else "explicit_permission_required","timing_certification_allowed":False if play_mode() else "requires_clean_environment"}
        elif opt.cmd=="status":
            result={"concurrent_play":play_mode(),"head":git("rev-parse","HEAD"),"dirty":git("status","--short").splitlines(),"dll_sha256":digest(ROOT/DLL),"contract":"PERFORMANCE_CONTRACT.md","knowledge":relative(KNOWLEDGE),"work_state":[x for x in (ROOT/"WORK_STATE.md").read_text(encoding="utf-8-sig").splitlines() if x.startswith("- Performance contract")]}
        elif opt.cmd=="inspect":
            if not 1<=opt.limit<=100 or not opt.term or "\n" in opt.term:raise ValueError("invalid search")
            cmd=["git","grep","-n","-I","-F","-e",opt.term,"--","native","battlefield","combat","player","systems","ui","tests","tools"]
            q=subprocess.run(cmd,cwd=ROOT,stdout=subprocess.PIPE,stderr=subprocess.PIPE,creationflags=FLAGS)
            if q.returncode not in (0,1):raise ValueError("git grep failed")
            lines=q.stdout.decode("utf-8",errors="replace").splitlines()
            result={"matches":len(lines),"shown":[x[:500] for x in lines[:opt.limit]],"tracked_only":True}
        elif opt.cmd=="plan":result=plan(changed(opt.base))
        elif opt.cmd=="impact":
            path=Path(opt.path)
            if path.is_absolute() or ".." in path.parts or not (ROOT/path).is_file():
                raise ValueError("impact requires existing project-relative file")
            name=path.as_posix()
            terms=["res://"+name]
            if path.suffix in (".hpp",".h",".gd"):terms.append('"'+path.name+'"')
            cmd=["git","grep","-l","-I","-F",*[a for term in terms for a in ("-e",term)],"--","native","battlefield","combat","player","systems","ui","tests","tools","project.godot"]
            q=subprocess.run(cmd,cwd=ROOT,stdout=subprocess.PIPE,stderr=subprocess.PIPE,creationflags=FLAGS)
            if q.returncode not in (0,1):raise ValueError("reference search failed")
            hits=sorted(set(q.stdout.decode("utf-8",errors="replace").splitlines())-{name})
            result={"path":name,"direct_literal_references":hits,"plan":plan([name,*hits]),"complete_dependency_graph":False,"tracked_only":True}
        elif opt.cmd=="work-compare":
            a=work_evidence.unpack(load_json(record_path(opt.reference)))
            b=work_evidence.unpack(load_json(record_path(opt.candidate)))
            result=work_evidence.compare(a,b);success=result["matched"]
        elif opt.cmd=="work-state":
            result=work_evidence.state_at(load_json(record_path(opt.evidence)),opt.tick)
        elif opt.cmd=="work-reuse":
            result=work_evidence.reuse(load_json(record_path(opt.evidence)),work_evidence.inputs(ROOT))
            result["source_evidence"]=relative(record_path(opt.evidence))
        elif opt.cmd=="diagnose":result=diagnose(record_path(opt.evidence))
        elif opt.cmd=="history":
            rows=load_json(KNOWLEDGE)["experiments"];q=opt.query.casefold()
            result={"experiments":[r for r in rows if q in json.dumps(r,ensure_ascii=False).casefold()]}
        elif opt.cmd=="metrics":result=metrics()
        elif opt.cmd=="historical-dense":
            ref=git("rev-parse","--verify",opt.reference+"^{commit}")
            path="report/engine6_evidence/engine6_render_lifetime_profile_final.json"
            raw=git("show",ref+":"+path,binary=True)
            candidate=record_path(opt.candidate)
            result=historical_dense_summary(json.loads(raw.decode("utf-8-sig")),load_json(candidate))
            result["reference_revision"]=ref
            result["reference_sha256"]=hashlib.sha256(raw).hexdigest()
            result["candidate_path"]=relative(candidate)
            result["candidate_sha256"]=digest(candidate)
        else:
            with execution_lock():
                folder=new_run(opt.cmd)
                if opt.cmd=="engine7-check":
                    run,log=godot_run(ROOT,folder,"packet","engine7_packet_test.gd",timeout=15)
                    marker=re.findall(r"^ENGINE7_PACKET checks=(\d+) failures=(\d+) native_ticks=(\d+) builds=(\d+) repeated=(\d+) bytes=(\d+) gpu_verified=false",log.read_text(encoding="utf-8",errors="replace"),re.M)
                    native_marker=re.findall(r"^ENGINE7_NATIVE_V2 (exercised|legacy_dll)\s*$",log.read_text(encoding="utf-8",errors="replace"),re.M)
                    native_v2=len(native_marker)==1 and native_marker[0]=="exercised"
                    draw_marker=re.findall(r"^ENGINE7_NATIVE_DRAW (exercised|missing)\s*$",log.read_text(encoding="utf-8",errors="replace"),re.M)
                    native_draw=draw_marker==["exercised"] and len(marker)==1 and int(marker[0][0])>=403
                    draw_required=opt.require_native and (ROOT/"native/engine7_draw_stream.hpp").is_file()
                    success=(native_draw or not draw_required) and run["exit"]==0 and not run["errors"] and len(marker)==1 and int(marker[0][0])>=247 and int(marker[0][1])==0 and len(native_marker)==1 and (native_v2 or not opt.require_native)
                    result={"run":run,"checks":int(marker[0][0]) if marker else 0,"complete":success,"native_schema2_verified":success and native_v2,"native_schema2_required":opt.require_native,"native_draw_verified":success and native_draw,"native_draw_required":draw_required,"native_schema2_status":native_marker[0] if len(native_marker)==1 else "missing","gpu_verified":False,"production_activated":False}
                elif opt.cmd=="engine7-fallback-trace":
                    result=engine7_fallback_trace(opt,folder);success=result["complete"]
                elif opt.cmd=="engine7-map-lifecycle":
                    run,log=godot_run(ROOT,folder,"map_lifecycle","engine7_map_lifecycle_probe.gd",args=("--dev-maps",),rendered=True,timeout=120)
                    data=isolated_evidence(ROOT,log,"engine7_map_lifecycle_probe.json")
                    if len(json.dumps(data).encode())>32768 or data.get("fps_certified") is not False:
                        raise ValueError("invalid map lifecycle evidence")
                    write_json(folder/"map_lifecycle.json",data)
                    samples=data.get("samples",[])
                    success=run["exit"]==0 and not run["errors"] and data.get("complete") and data.get("final_released") and len(samples)==28 and len({(x["cycle"],x["location"],x["practice"]) for x in samples})==28 and all(x["previous_released"] and x["fallbacks"]==0 for x in samples) and all(samples[i]["checksum"]==samples[i+14]["checksum"] for i in range(14))
                    result={"run":run,"lifecycle":data,"complete":success,"map_lifecycle_verified":success,"fps_certified":False,"production_activated":bool(success and data.get("production_activated"))}
                elif opt.cmd=="engine7-lifecycle":
                    run,log=godot_run(ROOT,folder,"lifecycle","engine7_lifecycle_probe.gd",rendered=True,timeout=120)
                    data=isolated_evidence(ROOT,log,"engine7_lifecycle_probe.json")
                    if len(json.dumps(data).encode())>32768 or data.get("fps_certified") is not False:
                        raise ValueError("invalid lifecycle evidence")
                    write_json(folder/"lifecycle.json",data)
                    samples=data.get("samples",[])
                    success=run["exit"]==0 and not run["errors"] and data.get("complete") and [(x["cycle"],x["count"]) for x in samples]==[(c,n) for c in range(3) for n in (1000,2000,5000)] and all(x["owners_released"] and x["layers_released"] and x["fallbacks"]==0 for x in samples) and all(samples[i]["released"]==samples[i+3]["released"] for i in range(3,6)) and all(x["released"]==x["baseline"] for x in samples if x["cycle"]>0)
                    result={"run":run,"lifecycle":data,"complete":success,"lifecycle_verified":success,"fps_certified":False,"production_activated":False}
                elif opt.cmd=="engine7-live-scale":
                    run,log=godot_run(ROOT,folder,"live_scale","engine7_live_scale_probe.gd",rendered=True,timeout=120)
                    data=isolated_evidence(ROOT,log,"engine7_live_scale_probe.json")
                    if len(json.dumps(data).encode())>32768 or data.get("fps_certified") is not False:
                        raise ValueError("invalid live scale evidence")
                    write_json(folder/"live_scale.json",data)
                    success=run["exit"]==0 and not run["errors"] and data.get("complete") and [x["count"] for x in data["samples"]]==[1000,2000,5000] and all(x["matched"] and x["reference"]["checksums"]==x["candidate"]["checksums"] and x["candidate"]["fallbacks"]==0 for x in data["samples"])
                    result={"run":run,"workload":data,"complete":success,"matched_ticks_verified":success,"fps_certified":False,"production_activated":False}
                elif opt.cmd=="engine7-mixed-scale":
                    run,log=godot_run(ROOT,folder,"mixed_scale","engine7_mixed_scale_probe.gd",args=tuple((["--engine7-matched-profile"] if opt.profile else [])+(["--engine7-precision-diagnostic"] if opt.precision else [])),rendered=True,timeout=150 if opt.profile or opt.precision else 120)
                    data=isolated_evidence(ROOT,log,"engine7_mixed_scale_probe.json")
                    if len(json.dumps(data).encode())>32768 or data.get("images_saved")!=0 or data.get("fps_certified") is not False:
                        raise ValueError("invalid mixed scale evidence")
                    write_json(folder/"mixed_scale.json",data)
                    success=run["exit"]==0 and not run["errors"] and data.get("complete") and [(x["count"],x["case"]) for x in data["samples"]]==[(n,c) for n in (1000,2000,5000) for c in ("initial","active")] and all(x["exact"] and x["admitted"] and x["reference_bodies"]==x["count"] for x in data["samples"])
                    result={"run":run,"raster":data,"complete":success,"mixed_scale_verified":success,"fps_certified":False,"production_activated":False}
                elif opt.cmd=="engine7-packed-scale":
                    run,log=godot_run(ROOT,folder,"packed_scale","engine7_packed_scale_probe.gd",rendered=True,timeout=90)
                    data=isolated_evidence(ROOT,log,"engine7_packed_scale_probe.json")
                    if len(json.dumps(data).encode())>32768 or data.get("images_saved")!=0 or data.get("fps_certified") is not False:
                        raise ValueError("invalid packed scale evidence")
                    write_json(folder/"packed_scale.json",data)
                    expected=["shots_1000","shots_move_1000","shots_2000","shots_move_2000","shots_5000","shots_move_5000","protected_mages"]
                    success=run["exit"]==0 and not run["errors"] and data.get("complete") and [x.get("case") for x in data["samples"]]==expected and all(x["exact"] and x["source_runs"]>512 and x["packed_pages"]<x["source_runs"] for x in data["samples"])
                    result={"run":run,"raster":data,"complete":success,"packed_scale_verified":success,"fps_certified":False,"production_activated":False}
                elif opt.cmd=="engine7-campaign-route":
                    run,log=godot_run(ROOT,folder,"campaign_route","engine7_campaign_route_probe.gd",args=("--dev-maps","--engine6-renderer") if opt.reference else ("--dev-maps",),rendered=True,timeout=90)
                    data=isolated_evidence(ROOT,log,"engine7_campaign_route_probe.json")
                    write_json(folder/"campaign_route.json",data)
                    success=run["exit"]==0 and not run["errors"] and data.get("complete") and len(data.get("samples",[]))==14 and len({(x["location"],x["practice"]) for x in data["samples"]})==14 and data.get("reference_mode")==opt.reference and all((x["accepted"]==0 and x["fallbacks"]==0) if opt.reference else (x["accepted"]>=4 and x["fallbacks"]==0) for x in data["samples"])
                    result={"run":run,"route":data,"complete":success,"default_verified":success and not opt.reference,"rollback_verified":success and opt.reference,"fps_certified":False}
                elif opt.cmd=="engine7-composition-gpu":
                    run,log=godot_run(ROOT,folder,"composition_gpu","engine7_composition_gpu_probe.gd",rendered=True,timeout=90)
                    data=isolated_evidence(ROOT,log,"engine7_composition_gpu_probe.json")
                    if len(json.dumps(data).encode())>32768 or data.get("images_saved")!=0 or data.get("fps_certified") is not False:
                        raise ValueError("invalid Engine 7 composition evidence")
                    write_json(folder/"composition_gpu.json",data)
                    expected=["initial"]+["mixed"]*4+["culled","restored","zoom","fallback_restore","late_restore","continuity_restore","all_layers","all_layers_zoom","fall","grave","individual_windup","individual_mixed"]
                    success=run["exit"]==0 and not run["errors"] and data.get("complete") and [x.get("case") for x in data["samples"]]==expected and all(x["exact"] and x["reference_repeat"] and x["candidate_repeat"] for x in data["samples"])
                    result={"run":run,"raster":data,"complete":success,"composition_verified":success,"fps_certified":False,"production_activated":False}
                elif opt.cmd=="engine7-air-gpu":
                    run,log=godot_run(ROOT,folder,"air_gpu","engine7_air_gpu_probe.gd",args=("--engine7-packed-topology",) if opt.packed else (),rendered=True,timeout=90)
                    data=isolated_evidence(ROOT,log,"engine7_air_gpu_probe.json")
                    if len(json.dumps(data).encode())>32768 or data.get("images_saved")!=0 or data.get("fps_certified") is not False:
                        raise ValueError("invalid Engine 7 air evidence")
                    write_json(folder/"air_gpu.json",data)
                    expected=["slow"]*4+["slow_cull","slow_zoom","slow_expired"]+["stun"]*2+["stun_zoom","stun_expired"]+["heal_windup"]+["heal_beam"]*2+["heal_beam_zoom","heal_beam_cull"]+["heal_burst"]*2+["heal_zoom","heal_expired","priest_windup"]+["priest_flight"]*4+["priest_zoom"]+["sweep"]*2+["sweep_zoom"]+["fall"]*2+["fall_zoom","fall_expired"]+["mage"]*2+["mage_zoom","mage_progress"]+["escape"]*2+["escape_zoom"]+["weapon_mixed"]*2+["weapon_zoom","sword_warning","sword_warning_zoom","sword_dash","sword_dash_zoom","knight_dash","knight_dash_zoom","knight_thrust","knight_thrust_release","knight_whirl","knight_spin_entry","knight_spin","knight_spin_zoom","ally_warning","ally_dash"]
                    success=run["exit"]==0 and not run["errors"] and data.get("complete") and [x.get("case") for x in data["samples"]]==expected and all(x["exact"] and x["reference_repeat"] and x["candidate_repeat"] for x in data["samples"])
                    result={"run":run,"raster":data,"complete":success,"gpu_verified":success,"default_air_gpu_verified":success,"all_air_gpu_resident":False,"fps_certified":False,"production_activated":False}
                elif opt.cmd=="engine7-underlay-gpu":
                    run,log=godot_run(ROOT,folder,"underlay_gpu","engine7_underlay_gpu_probe.gd",args=("--engine7-packed-topology",) if opt.packed else (),rendered=True,timeout=60)
                    data=isolated_evidence(ROOT,log,"engine7_underlay_gpu_probe.json")
                    if len(json.dumps(data).encode())>32768 or data.get("images_saved")!=0 or data.get("fps_certified") is not False:
                        raise ValueError("invalid Engine 7 underlay evidence")
                    write_json(folder/"underlay_gpu.json",data)
                    expected=["threat"]*4+["threat_cull","threat_zoom","threat_low","threat_high","threat_off","threat_reacquire","threat_pulse"]+["mixed"]*2+["shield_envelope_move","shield_envelope_cross","shield_off","mixed_cull"]+["arc_move"]*4+["arc_zoom","unbatched","batched_restore"]+["ghost"]*4+["ghost_zoom"]+["rise"]*4+["rise_zoom","rise_progress"]
                    success=run["exit"]==0 and not run["errors"] and data.get("complete") and [x.get("case") for x in data["samples"]]==expected and all(x["exact"] and x["reference_repeat"] and x["candidate_repeat"] and x["gpu_mode"]==(x["case"] not in {"unbatched"}) for i,x in enumerate(data["samples"]))
                    result={"run":run,"raster":data,"complete":success,"gpu_verified":success,"default_underlay_gpu_verified":success,"all_underlay_gpu_resident":False,"fps_certified":False,"production_activated":False}
                elif opt.cmd=="engine7-ring-gpu":
                    run,log=godot_run(ROOT,folder,"ring_gpu","engine7_ring_gpu_probe.gd",rendered=True,timeout=60)
                    data=isolated_evidence(ROOT,log,"engine7_ring_gpu_probe.json")
                    if len(json.dumps(data).encode())>32768 or data.get("images_saved")!=0 or data.get("fps_certified") is not False:
                        raise ValueError("invalid Engine 7 ring evidence")
                    write_json(folder/"ring_gpu.json",data)
                    expected=["idle"]+["moving"]*4+["culled","restored","zoom","fall","grave","rise","revived"]
                    success=run["exit"]==0 and not run["errors"] and data.get("complete") and [x.get("case") for x in data["samples"]]==expected and all(x["exact"] and x["reference_repeat"] and x["candidate_repeat"] for x in data["samples"])
                    result={"run":run,"raster":data,"complete":success,"gpu_verified":success,"fps_certified":False,"production_activated":False}
                elif opt.cmd=="engine7-warning-gpu":
                    run,log=godot_run(ROOT,folder,"warning_gpu","engine7_warning_gpu_probe.gd",args=("--engine7-packed-topology",) if opt.packed else (),rendered=True,timeout=60)
                    data=isolated_evidence(ROOT,log,"engine7_warning_gpu_probe.json")
                    if len(json.dumps(data).encode())>32768 or data.get("images_saved")!=0 or data.get("fps_certified") is not False:
                        raise ValueError("invalid Engine 7 warning evidence")
                    write_json(folder/"warning_gpu.json",data)
                    expected=["initial","fraction","same_selection","limit_one","limit_zero","outside","restored","zoom","locked","locked_fraction","locked_zoom","priest","priest_fraction","priest_target_cull","priest_zoom"]
                    success=run["exit"]==0 and not run["errors"] and data.get("complete") and [x.get("case") for x in data["samples"]]==expected and all(x["exact"] and x["reference_repeat"] and x["candidate_repeat"] for x in data["samples"])
                    result={"run":run,"raster":data,"complete":success,"gpu_verified":success,"default_cast_gpu_verified":success,"fps_certified":False,"production_activated":False}
                elif opt.cmd=="engine7-projectile-gpu":
                    run,log=godot_run(ROOT,folder,"projectile_gpu","engine7_projectile_gpu_probe.gd",args=("--engine7-packed-topology",) if opt.packed else (),rendered=True,timeout=60)
                    data=isolated_evidence(ROOT,log,"engine7_projectile_gpu_probe.json")
                    if len(json.dumps(data).encode())>32768 or data.get("images_saved")!=0 or data.get("fps_certified") is not False:
                        raise ValueError("invalid Engine 7 projectile evidence")
                    write_json(folder/"projectile_gpu.json",data)
                    expected=["shells"]*4+["advanced","culled","restored","zoom"]+["trace_line"]*4+["trace_cull","trace_zoom","after_trace"]+["arrow_shell"]*2+["mage_shell"]*2+["high_row"]
                    success=run["exit"]==0 and not run["errors"] and data.get("complete") and [x.get("case") for x in data["samples"]]==expected and all(x["exact"] and x["reference_repeat"] and x["candidate_repeat"] for x in data["samples"])
                    result={"run":run,"raster":data,"complete":success,"gpu_verified":success,"fps_certified":False,"production_activated":False}
                elif opt.cmd=="engine7-info-gpu":
                    run,log=godot_run(ROOT,folder,"resident_info","engine7_info_resident_gpu_probe.gd",rendered=True,timeout=60)
                    data=isolated_evidence(ROOT,log,"engine7_info_resident_gpu_probe.json")
                    if len(json.dumps(data).encode())>32768 or data.get("images_saved")!=0 or data.get("fps_certified") is not False:
                        raise ValueError("invalid Engine 7 information evidence")
                    write_json(folder/"resident_info.json",data)
                    expected=["cooldown"]*4+["advance","culled","restored","zoom"]+["mixed_damage"]*4+["empty"]+["danger"]*4+["moving_hit"]*5+["moving_hit_zoom"]
                    success=run["exit"]==0 and not run["errors"] and data.get("complete") and [x.get("case") for x in data["samples"]]==expected and all(x["exact"] and x["reference_repeat"] and x["candidate_repeat"] for x in data["samples"]) and all(x.get("variant_rows",0)>0 for x in data["samples"] if x["case"].startswith("moving_hit"))
                    result={"run":run,"raster":data,"complete":success,"gpu_verified":success,"fps_certified":False,"production_activated":False}
                elif opt.cmd=="engine7-mixed-gpu":
                    run,log=godot_run(ROOT,folder,"mixed_body","engine7_mixed_body_gpu_probe.gd",rendered=True,timeout=60)
                    data=isolated_evidence(ROOT,log,"engine7_mixed_body_gpu_probe.json")
                    if len(json.dumps(data).encode())>32768 or data.get("images_saved")!=0 or data.get("fps_certified") is not False:
                        raise ValueError("invalid Engine 7 mixed evidence")
                    write_json(folder/"mixed_body.json",data)
                    expected=["mixed_idle"]*3+["mixed_move"]*4+["mixed_depth"]+["depth_crossing"]*6+["hit","fall","midfall","grave","raise","midrise"]+["mage_windup"]*2+["giant_strike"]*2+["knight_dash"]*2
                    success=run["exit"]==0 and not run["errors"] and data.get("complete") and [x.get("case") for x in data["samples"]]==expected and all(x["exact"] and x["reference_repeat"] and x["candidate_repeat"] and x["draws_reference"]>0 and x["draws_gpu"]>0 for x in data["samples"])
                    result={"run":run,"raster":data,"complete":success,"gpu_verified":success,"fps_certified":False,"production_activated":False}
                elif opt.cmd=="engine7-gpu":
                    run,log=godot_run(ROOT,folder,"body_gpu","engine7_body_gpu_probe.gd",rendered=True,timeout=45)
                    data=isolated_evidence(ROOT,log,"engine7_body_gpu_probe.json")
                    if (len(json.dumps(data).encode())>32768 or data.get("images_saved")!=0 or data.get("fps_certified") is not False):
                        raise ValueError("invalid Engine 7 evidence")
                    write_json(folder/"body_gpu.json",data)
                    success=run["exit"]==0 and not run["errors"] and data["complete"] and data.get("source_schema")==2 and len(data["samples"])==19 and [x.get("case") for x in data["samples"]]==["base"]*12+["zoom","edge","restored","overlap","overlap","overlap_depth","overlap_depth"] and [x.get("depth_order") for x in data["samples"]]==[False]*17+[True]*2 and data["samples"][15]["reference_sha256"]!=data["samples"][17]["reference_sha256"] and data["samples"][16]["reference_sha256"]!=data["samples"][18]["reference_sha256"] and all(x["exact"] and x["reference_repeat"] and x.get("candidate_repeat") and x["draws_reference"]>0 and x["draws_gpu"]>0 for x in data["samples"])
                    result={"run":run,"raster":data,"complete":success,"gpu_verified":success,"fps_certified":False,"production_activated":False}
                elif opt.cmd=="work":
                    current=work_evidence.inputs(ROOT)
                    cached,reason=find_work_cache(opt.stage,opt.ticks,current) if opt.reuse else (None,"fresh requested")
                    if cached is not None:
                        result=cached
                    else:
                        result=run_work(folder,opt.stage,opt.ticks,before=current)
                        result["cache_miss_reason"]=reason
                elif opt.cmd=="work-replay":
                    ref=load_json(record_path(opt.evidence))
                    row=work_evidence.validate(work_evidence.unpack(ref))
                    if play_mode() and row["ticks"]>120:raise ValueError("concurrent play: replay exceeds 120 ticks")
                    result=run_work(folder,row["label"],row["ticks"],ref)
                    success=result["comparison"]["matched"] and result["repeatable"] is not False
                elif opt.cmd=="simulate":
                    data,run=simulate(ROOT,folder,"forward",opt.stage,opt.ticks)
                    result=accel_summary(data,run)
                    result["concurrent_play"]=play_mode()
                    if play_mode():
                        result.pop("effective_speedup",None)
                        result["timing_certified"]=False
                    if opt.repeat:
                        other,second=simulate(ROOT,folder,"reverse",opt.stage,opt.ticks,True)
                        result["repeat"]=matched_accel([("A",data),("B",other)])
                        result["repeat_run"]=second
                        success=all(r["matched"] for r in result["repeat"])
                elif opt.cmd in ("compare-builds","compare-switch"):
                    result=compare_builds(opt,folder) if opt.cmd=="compare-builds" else compare_switch(opt,folder)
                    success=result["complete"] and result["decision"]!="regression"
                elif opt.cmd=="dense-match":
                    result=dense_matched(opt,folder);success=result["decision"]=="within_limits"
                elif opt.cmd=="attribute":
                    result=attribute(opt,folder)
                elif opt.cmd=="dense":
                    result=collect_dense(folder,opt.resolution)
                elif opt.cmd=="dense-revisions":
                    result=dense_revision_sweep(opt,folder);success=result["complete"]
                elif opt.cmd in ("live","profile"):
                    result=collect_rendered(opt,folder,opt.cmd=="profile")
                    success=opt.cmd=="profile" or not (result["floor_failures"] or result["admission_failures"])
                elif opt.cmd in ("verify","finalize"):
                    if opt.cmd=="finalize":opt.level="full"
                    result=verify(opt,folder);success=result["complete"]
                else:
                    result=execute([sys.executable,"tools/deploy_native.py","--timeout","180"],folder/"build.log")
                    success=result["exit"]==0
        response={"schema":SCHEMA,"command":opt.cmd,"success":success,"elapsed_seconds":round(time.perf_counter()-start,3),"result":result}
    except (RuntimeError,ValueError,OSError,KeyError,subprocess.SubprocessError) as e:
        success=False;response={"schema":SCHEMA,"command":opt.cmd,"success":False,"elapsed_seconds":round(time.perf_counter()-start,3),"error":str(e)}
    if folder:
        response["evidence"]=relative(folder)
        write_json(folder/"result.json",response)
    print(json.dumps(response,ensure_ascii=True,separators=(",",":")),flush=True)
    return int(not success)

if __name__=="__main__":raise SystemExit(main())

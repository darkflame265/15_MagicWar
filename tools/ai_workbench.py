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
from contextlib import contextmanager, nullcontext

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

def simulate(project,folder,name,stage,ticks,reverse=False):
    args=["--dev-maps",f"--stage={stage}",f"--ticks={ticks}"]
    if reverse:args.append("--reverse-first")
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
    with subprocess.Popen(["git","archive","--format=tar",revision,"--",*paths],cwd=ROOT,
                          stdout=subprocess.PIPE,creationflags=FLAGS) as child:
        try:
            count,size=extract_tar_stream(child.stdout,target)
        except BaseException:
            if child.poll() is None:child.kill()
            child.wait();raise
        finally:
            child.stdout.close()
        if child.wait()!=0:raise RuntimeError("git archive failed")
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

def render_visit(project,folder,name,stage,reverse,extra=()):
    from run_engine6_fixed_trace import validate_row,NvmlSampler
    args=["--dev-maps",f"--stage={stage}"]+(["--reverse-first"] if reverse else [])+list(extra)
    with NvmlSampler() as monitor:
        run,log=godot_run(project,folder,name,"engine6_ai_fixed_render.gd",args,True,180)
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

def compare_switch(opt,folder):
    # Explicit, allowlisted diagnostic switches; never mutate live settings.
    before=digest(ROOT/DLL)
    inputs={name:digest(ROOT/name) for name in ("tests/engine6_ai_fixed_render.gd","ui/skill_bar/battle_skill_bar.gd")}
    visits=[];runs=[];ids=set()
    for i,mode in enumerate("ABBA"):
        flag=f"--{opt.switch}="+("on" if mode=="B" else "off")
        data,run=render_visit(ROOT,folder,f"{i+1}_{mode}",opt.stage,i%2==1,(flag,))
        visits.append((mode,data));runs.append(run);ids.add(data["native_build"])
    if len(ids)!=1 or digest(ROOT/DLL)!=before or any(digest(ROOT/name)!=h for name,h in inputs.items()):
        raise ValueError("build or diagnostic input changed during switch comparison")
    rows=matched_render(visits)
    complete=all(r["matched"] and r["decision"]!="inconclusive" for r in rows)
    regression=any(r["decision"]=="regression" for r in rows)
    return {"mode":"fixed_render_switch","switch":opt.switch,"sequence":"ABBA","native_build":ids.pop(),"source_sha256":inputs,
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
        args=["--dev-maps",f"--stage={opt.stage}",f"--seconds={opt.seconds}"]
    else:
        script="engine6_ai_live.gd";filename="engine6_live_fps.json"
        args=["--dev-maps","--live-only",f"--stage={opt.stage}"]
        flag={2:None,6:"--long-live",12:"--endurance-live",30:"--extended-live"}[opt.seconds]
        if flag:args.append(flag)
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
        result["floor_failures"]=[r["label"] for r in rows if r["frame"]["mean_ms"]>2]
        result["target_failures"]=[r["label"] for r in rows if r["frame"]["mean_ms"]>1000/650]
        result["full_live_sample"]=opt.stage=="all" and opt.seconds==30
        if result["full_live_sample"]:
            from check_engine6_performance import live_target_check
            result["floor_failures"]=live_target_check(data,500)
            result["target_failures"]=live_target_check(data,650)
        result["decision"]="floor_missed" if result["floor_failures"] else ("target_missed" if result["target_failures"] else "sample_targets_met")
    return result

def collect_dense(folder):
    run,log=godot_run(ROOT,folder,"dense1000","engine6_bounded_gpu_scale.gd",("--dev-maps","--batch-1000"),True,45)
    if run["exit"] or run["errors"]:raise RuntimeError(f"dense collection failed: {run}")
    data=isolated_evidence(ROOT,log,"engine6_bounded_gpu_batch.json")
    if len(data)!=1:raise ValueError("invalid dense coverage")
    r=data[0]
    if r["units"]!=1000 or not r["active"] or not r["batch"] or not r["raised"] or not r["raise_complete"] or r["shots"]<10 or r["physics_ticks"]<350 or r["engine6"]["legacy_ai_ticks"]!=0:
        raise ValueError("incomplete active dense workload")
    if r["min_presented"]!=1000 or r["max_culled"]!=0:raise ValueError("dense roster not fully visible")
    f=r["metrics"]["frame_interval"]
    if any(not math.isfinite(f[k]) or f[k]<=0 for k in ("mean_ms","p99_ms","max_ms")):
        raise ValueError("invalid dense frame statistics")
    write_json(folder/"dense1000.json",data)
    return {"mode":"active_dense_sample","units":1000,"mean_fps":1000/f["mean_ms"],"p99_ms":f["p99_ms"],"max_ms":f["max_ms"],
            "ticks":r["physics_ticks"],"all_visible":True,"revived":True,"run":run,"p99_target_met":f["p99_ms"]<=16.67,
            "release_certified":False,"matched_ab":False}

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

def main():
    parser=argparse.ArgumentParser(description=__doc__)
    sub=parser.add_subparsers(dest="cmd",required=True)
    sub.add_parser("status")
    p=sub.add_parser("inspect");p.add_argument("term");p.add_argument("--limit",type=int,default=20)
    p=sub.add_parser("plan");p.add_argument("--base",default="HEAD")
    p=sub.add_parser("simulate");p.add_argument("--stage",choices=(*STAGES,"all"),default="all");p.add_argument("--ticks",type=int,choices=range(60,3601),metavar="60..3600",default=600);p.add_argument("--repeat",action="store_true")
    p=sub.add_parser("compare-builds");p.add_argument("--reference",required=True);p.add_argument("--candidate",default="HEAD");p.add_argument("--stage",choices=(*STAGES,"all"),default="hall");p.add_argument("--ticks",type=int,choices=range(60,3601),metavar="60..3600",default=600);p.add_argument("--rendered",action="store_true",help="requires explicit rendered test permission")
    p=sub.add_parser("compare-switch");p.add_argument("--switch",choices=("hud-outer","pose-optimizations"),required=True);p.add_argument("--stage",choices=(*STAGES,"all"),default="hall");p.add_argument("--rendered",action="store_true",required=True)
    p=sub.add_parser("verify");p.add_argument("--level",choices=("quick","full"),default="quick");p.add_argument("--base",default="HEAD");p.add_argument("--case",action="append")
    p=sub.add_parser("diagnose");p.add_argument("evidence")
    p=sub.add_parser("history");p.add_argument("--query",default="")
    sub.add_parser("metrics")
    p=sub.add_parser("dense");p.add_argument("--rendered",action="store_true",required=True)
    for command,seconds in (("live",(2,6,12,30)),("profile",(2,6,8,12))):
        p=sub.add_parser(command)
        p.add_argument("--stage",choices=(*STAGES,"all"),default="hall")
        p.add_argument("--seconds",type=int,choices=seconds,default=6)
        p.add_argument("--rendered",action="store_true",required=True)

    sub.add_parser("build",help="explicit native deploy via existing guarded tool")
    sub.add_parser("finalize",help="full headless gate only; never stages/pushes unrelated changes")
    opt=parser.parse_args();start=time.perf_counter();folder=None
    success=True
    try:
        if opt.cmd=="status":
            result={"head":git("rev-parse","HEAD"),"dirty":git("status","--short").splitlines(),"dll_sha256":digest(ROOT/DLL),"contract":"PERFORMANCE_CONTRACT.md","knowledge":relative(KNOWLEDGE),"work_state":[x for x in (ROOT/"WORK_STATE.md").read_text(encoding="utf-8-sig").splitlines() if x.startswith("- Performance contract")]}
        elif opt.cmd=="inspect":
            if not 1<=opt.limit<=100 or not opt.term or "\n" in opt.term:raise ValueError("invalid search")
            cmd=["git","grep","-n","-I","-F","-e",opt.term,"--","native","battlefield","combat","player","systems","ui","tests","tools"]
            q=subprocess.run(cmd,cwd=ROOT,stdout=subprocess.PIPE,stderr=subprocess.PIPE,creationflags=FLAGS)
            if q.returncode not in (0,1):raise ValueError("git grep failed")
            lines=q.stdout.decode("utf-8",errors="replace").splitlines()
            result={"matches":len(lines),"shown":[x[:500] for x in lines[:opt.limit]],"tracked_only":True}
        elif opt.cmd=="plan":result=plan(changed(opt.base))
        elif opt.cmd=="diagnose":result=diagnose(record_path(opt.evidence))
        elif opt.cmd=="history":
            rows=load_json(KNOWLEDGE)["experiments"];q=opt.query.casefold()
            result={"experiments":[r for r in rows if q in json.dumps(r,ensure_ascii=False).casefold()]}
        elif opt.cmd=="metrics":result=metrics()
        else:
            with execution_lock():
                folder=new_run(opt.cmd)
                if opt.cmd=="simulate":
                    data,run=simulate(ROOT,folder,"forward",opt.stage,opt.ticks)
                    result=accel_summary(data,run)
                    if opt.repeat:
                        other,second=simulate(ROOT,folder,"reverse",opt.stage,opt.ticks,True)
                        result["repeat"]=matched_accel([("A",data),("B",other)])
                        result["repeat_run"]=second
                        success=all(r["matched"] for r in result["repeat"])
                elif opt.cmd in ("compare-builds","compare-switch"):
                    result=compare_builds(opt,folder) if opt.cmd=="compare-builds" else compare_switch(opt,folder)
                    success=result["complete"] and result["decision"]!="regression"
                elif opt.cmd=="dense":
                    result=collect_dense(folder)
                elif opt.cmd in ("live","profile"):
                    result=collect_rendered(opt,folder,opt.cmd=="profile")
                    success=opt.cmd=="profile" or not result["floor_failures"]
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

"""MagicWar's local WanGP image-edit bridge; never automatically imports art.

The installed WanGP Python API is used only for an explicitly requested run.
Planning/status are CPU-only; generation is disabled if local weights are missing.
"""
import argparse
import json
import os
import subprocess
import sys
from pathlib import Path
from art_job import ROOT, verified_manifest, sha, read_json, write_json
from robe_direction_profiles import POLYGONS as EXTRA_ROBE_DIRECTIONS

MODEL = "flux2_klein_4b"
INSTALL = Path(r"C:\AI\WanGP\app")
REQUIRED = {
    "transformer": ("flux-2-klein-4b_quanto_bf16_int8.safetensors",),
    "text_encoder": ("qwen3_quanto_bf16_int8.safetensors",),
    "vae": ("flux2_vae.safetensors",),
}

def status(install):
    install = Path(install).resolve()
    definition = install / "defaults" / (MODEL + ".json")
    config = install / "wgp_config.json"
    api = install / "shared/api.py"
    pythons = sorted(p for p in (install.parent/"environments").glob("*/Scripts/python.exe") if p.is_file())
    files = {}
    roots = []
    if config.is_file():
        data = read_json(config)
        for name in data.get("checkpoints_paths", ["ckpts", "."]):
            if isinstance(name, str):
                p = (install/name).resolve()
                if p.is_dir() and p not in roots:
                    roots.append(p)
    # WanGP's configured paths may include the app itself; scan only known
    # checkpoint locations, not all unrelated projects or output trees.
    for component,names in REQUIRED.items():
        hits = []
        for root in roots:
            for name in names:
                for rel in (name, "Qwen3/"+name, "ckpts/"+name, "ckpts/Qwen3/"+name):
                    p=root/rel
                    if p.is_file() and p.stat().st_size>0:
                        hits.append(str(p))
        files[component]=sorted(set(hits))
    installed = definition.is_file() and api.is_file() and config.is_file()
    return {"provider":"WanGP","install":str(install),"model":MODEL,
            "api_present":installed,"python_candidates":[str(p) for p in pythons],
            "weight_files":files,"missing_components":[k for k,v in files.items() if not v],
            "ready_for_runtime_probe":installed and len(pythons)==1 and all(files.values()),
            "runtime_probe_performed_by_status":False,
            "note":"Conservative local-file check only; WanGP runtime availability checks still required."}

def environment_inputs(job,manifest,crops=(),create=False):
    from PIL import Image
    unit=manifest['kind']=='unit'
    prefix='art/units/' if unit else 'art/environment/'
    refs=[r for r in manifest['references'] if r['path'].startswith(prefix)]
    if unit and (len([r for r in refs if '/civilians/' in r['path']])<2 or not any('/troops/' in r['path'] for r in refs)):
        raise ValueError('unit portraits require two civilians and a troop reference')
    if len(refs)<2 or (crops and len(crops)!=len(refs)):
        raise ValueError("two environment references; one crop per reference if requested")
    inputs=[]
    for i,r in enumerate(refs):
        if not crops:
            inputs.append({"file":r["attachment"],"sha256":r["attachment_sha256"]})
            continue
        box=crops[i]
        if len(box) not in (3,4) or any(type(v) is not int for v in box):raise ValueError("crop requires integer x,y,width[,height]")
        x,y,w=box[:3]
        h=box[3] if len(box)==4 else w
        with Image.open(job/r["attachment"]) as im:
            if min(x,y)<0 or min(w,h)<64 or x+w>im.width or y+h>im.height:raise ValueError("crop outside approved reference")
            expected=im.convert("RGBA").crop((x,y,x+w,y+h))
        name=f"unit_crop_{i:02}.png" if unit else f"environment_crop_{i:02}.png"
        path=job/name
        if create:
            with path.open("xb") as out:expected.save(out,format="PNG")
        with Image.open(path) as actual:
            if actual.size!=expected.size or actual.convert("RGBA").tobytes()!=expected.tobytes():raise ValueError("crop pixels differ from approved reference")
        inputs.append({"file":name,"sha256":sha(path)})
    return inputs


def environment_resolution(m):
    w,h=m.get("size",[m["cell"],m["cell"]])
    if "size" in m and (not m["opaque"] or max(w,h)>2304 or min(w,h)<256 or w*h>1800000 or w%16 or h%16):raise ValueError("unsupported bounded opaque ground resolution")
    return f"{w}x{h}"


def prepare_request(root,job,seed=1731,focus=False,masked=False,upper=False,layout=False,effort=False,effort_strength=0.75,cast_reference=False,cloth_strength=1.0,environment_crops=()):
    job=Path(job).resolve()
    m=verified_manifest(root,job)
    if m["kind"] in ('environment','unit'):
        if m['kind']=='unit' and (m['opaque'] or 'size' in m):raise ValueError('transparent unit portraits only')
        if any((focus,masked,upper,layout,effort,cast_reference)) or effort_strength!=0.75 or cloth_strength!=1.0 or m["frames"]!=1 or m["cell"] not in (768,1024) or not 0<=seed<2**32:
            raise ValueError("environment pilot requires one 768/1024 square asset, no player edit modes")
        inputs=environment_inputs(job,m,environment_crops,create=True)
        prompt=("Create ONE new independent MagicWar environment asset. Use attached existing assets ONLY as exact references for painted materials, camera, proportions, lighting and brushwork. Do not copy their layout, decoration or objects. "+m["action"]+". No UI, text, labels, reference board or collage. "+("Opaque, fully painted ground, no margin." if m["opaque"] else "One isolated object, fully visible with generous padding, uniform neutral gray background for alpha cleanup."))
        request={"schema":9,"provider":"WanGP","job":m["job"],"model":MODEL,"manifest_sha256":sha(job/"manifest.json"),"inputs":inputs,"settings":{"model_type":MODEL,"prompt":prompt,"image_mode":1,"video_prompt_type":"KI","image_refs":[str(job/r["file"]) for r in inputs],"seed":seed,"batch_size":1,"repeat_generation":1,"resolution":environment_resolution(m),"num_inference_steps":4,"prompt_enhancer":""}}
        if m['kind']=='unit':
            request['settings']['prompt']='Paint one original full-body fantasy miniature combatant for a unit inspection portrait. Use attached player for lighting, two villagers for adult proportions, last soldier for pose and equipment. '+m['action']+'. One isolated figure, boots to helmet visible with generous margin, solid neutral gray background. No letters, collage, frame or UI.'
        if environment_crops:request["crops"]=[list(box) for box in environment_crops]
        write_json(job/"local_request.json",request)
        return request
    if environment_crops:raise ValueError("environment crops require an environment job")
    if m["kind"]!="player" or m["frames"]!=1:
        raise ValueError("pilot: use a one-frame player art job")
    if effort_strength not in (0.75,1.0) or (not effort and effort_strength!=0.75):raise ValueError("invalid effort strength")
    extra_robe = m["direction"] in EXTRA_ROBE_DIRECTIONS
    if cloth_strength not in (0.75,1.0) or (cloth_strength!=1.0 and (not masked or not (extra_robe or m["direction"]=="southeast"))):
        raise ValueError("reduced cloth strength requires a supported non-east masked robe edit")
    if sum((focus,masked,upper,layout,effort,cast_reference))>1:raise ValueError("choose one edit mode")
    masked=masked or upper or effort
    if (focus or upper or effort or layout or cast_reference) and m["direction"]!="east":
        raise ValueError("focused trial currently restricted to east")
    if masked and m["direction"] not in ("east","southeast") and not extra_robe:raise ValueError("no reviewed robe mask for this direction")
    if not 0<=seed<2**32:
        raise ValueError("fixed seed required")
    references=[next(r for r in m["references"] if r["attachment"]==name)
                for name in (("direction.png",) if focus else ("direction.png","reference_00.png"))]
    inputs=[{"file":r["attachment"],"sha256":r["attachment_sha256"]} for r in references]
    prompt=("Edit image 1, the exact existing game sprite. Image 2 is the canonical identity and painting reference only. "
            "Output ONE isolated sprite at the same right/left facing camera angle and body scale as image 1, "
            "with the same hood, face opening, eye, gold trim, blue shoulder cape, chest ornament, hands and feet. "
            "Preserve material, lighting, colors and proportions. Do not invent ornaments, enlarge the hood or redraw the design. "
            "Only change this action: "+m["action"]+". Keep the same center and padding. "
            "Plain neutral solid background, no ground, shadows, text or magic effects. "
            "Never output an atlas, comparison panel or dashboard.")
    if focus:
        prompt=("Edit this exact east-facing game sprite: "+m["action"]+". Keep its exact right-facing side view, hood profile, gold trim, blue mantle, chest emblem, face opening, body proportions and painted lighting. Only the requested pose changes. Isolated sprite on a uniform neutral gray background, no shadow, no text.")
    request={"schema":1,"provider":"WanGP","job":m["job"],"model":MODEL,
             "manifest_sha256":sha(job/"manifest.json"),"inputs":inputs,
             "settings":{"model_type":MODEL,"prompt":prompt,"image_mode":1,
                         "video_prompt_type":"KI","image_refs":[str(job/r["file"]) for r in inputs],
                         "seed":seed,"batch_size":1,"repeat_generation":1,
                         "resolution":"768x768","num_inference_steps":4,"prompt_enhancer":""}}
    if masked:
        from masked_sprite import prepare_media
        prepare_media(job,"effort" if effort else "upper" if upper else "robe_"+m["direction"] if m["direction"]!="east" else "robe")
        request["schema"]=5 if effort else 3 if upper else 8 if extra_robe else (7 if cloth_strength!=1.0 else 6) if m["direction"]=="southeast" else 2
        request["inputs"]=[{"file":name,"sha256":sha(job/name)} for name in ("direction.png","masked_guide.png","edit_mask.png")]
        request["settings"].pop("image_refs")
        request["settings"].update(image_mode=2,video_prompt_type="VAG",image_guide=str(job/"masked_guide.png"),
                                   image_mask=str(job/"edit_mask.png"),model_mode=0,denoising_strength=1.0,
                                   masking_strength=1.0,mask_expand=0,
                                   prompt="Redraw ONLY the selected trailing lower left robe: "+m["action"]+
                                   ". Preserve the exact existing muted navy cloth, gold trim, right profile and all protected regions. Hovering mage, no walking or running, no new limbs. Uniform gray background.")
    if request["schema"] in (6,7):
        request["settings"]["prompt"]=("Redraw only the trailing lower left cloak of this exact southeast-facing hovering mage. "+m["action"]+
          ". Preserve the canonical three-quarter southeast angle, both hands, front gold panel, hood and original dark navy painted cloth. No new limbs, no shadow, same neutral gray background.")
    if request["schema"]==8:
        request["settings"]["prompt"]=("Redraw ONLY the selected lower outer robe panels of this exact "+m["direction"]+"-facing hovering mage. "+m["action"]+". Preserve the original camera angle, hood, hands, feet, central ornaments, navy fabric and gold edging. No new limbs, no cast or walking pose, no shadow. Uniform neutral gray background.")
    if request["schema"] in (7,8):
        request["settings"]["denoising_strength"]=cloth_strength
    if upper:
        request["settings"]["prompt"]=("Redraw the selected hood, shoulders and upper torso in a coherent new pose: "+m["action"]+
        ". Exact existing right-facing side view, muted dark navy painted cloth, broad gold hood border, narrow dark face opening and tiny golden eye, blue shoulder mantle, original chest emblem and hand placement. Preserve lower robe and feet. Hovering mage, no walking, running, new limbs or ornaments. Uniform gray background.")
    if effort:
        request["settings"]["denoising_strength"]=effort_strength
        request["settings"]["prompt"]=("Edit only the masked rear hood, shoulder cloth and trailing robe in this exact east-facing hovering mage. "+m["action"]+
        ". The narrow dark face and gold front hood edge remain unchanged. Match the existing subdued navy painted fabric and broad gold edging; no new limbs, ornaments, stride, or camera change. Keep the original canvas and uniform gray background.")
    if layout:
        from pose_layout import prepare_layout
        prepare_layout(job)
        request["schema"]=4
        names=("direction.png","pose_layout.png")
        request["inputs"]=[{"file":n,"sha256":sha(job/n)} for n in names]
        request["settings"]["image_refs"]=[str(job/n) for n in names]
        request["settings"]["prompt"]=("Image 1 is the ONLY final character identity, painting, material, lighting and camera reference. Image 2 is a rough diagram of the requested forward-leaning pose, NOT an art style or costume reference. Paint one new sprite using the original exact hood, narrow face opening, tiny eye, gold ornaments and original dark navy robe design, but follow the head and shoulders leading forward in the diagram. Keep the feet under the hovering body, no running or new limbs. "+m["action"]+". Preserve the original canvas scale, no text, uniform neutral gray background.")
    if cast_reference:
        names=("direction.png","casting.png")
        request["inputs"]=[{"file":n,"sha256":sha(job/n)} for n in names]
        request["settings"]["image_refs"]=[str(job/n) for n in names]
        request["settings"]["prompt"]=("Image 1 is the exact idle east-facing game sprite. Image 2 is the same character's approved east-facing casting pose: use it only to understand the original sleeve, shoulder and arm construction, not as the requested action. Create ONE new movement anticipation pose. "+m["action"]+". Match the original dark navy gold-bordered hood, extremely narrow dark face opening with tiny gold eye, blue mantle and small gold chest clasp. The hands stay tucked near the chest, never extend a casting hand. Same side view, scale and painted shading. Hovering mage, feet together, no spell effects, no ground shadow, uniform neutral gray background.")
    write_json(job/"local_request.json",request)
    return request

def read_request(root,job):
    job=Path(job).resolve()
    m=verified_manifest(root,job)
    q=read_json(job/"local_request.json")
    if q.get("schema")==9:
        inputs=environment_inputs(job,m,q.get("crops",[]))
        if m['kind'] not in ('environment','unit') or (m['kind']=='unit' and (m['opaque'] or 'size' in m)) or m["frames"]!=1 or m["cell"] not in (768,1024) or len(inputs)<2 or q["job"]!=m["job"] or q["model"]!=MODEL or q["manifest_sha256"]!=sha(job/"manifest.json") or q["inputs"]!=inputs:
            raise ValueError("stale environment reference request")
        for r in inputs:
            if sha(job/r["file"])!=r["sha256"]:raise ValueError("environment reference changed")
        settings=q["settings"]
        expected={"model_type":MODEL,"image_mode":1,"video_prompt_type":"KI","image_refs":[str(job/r["file"]) for r in inputs],"batch_size":1,"repeat_generation":1,"resolution":environment_resolution(m),"num_inference_steps":4,"prompt_enhancer":""}
        if set(settings)!=set(expected)|{"seed","prompt"} or any(settings[k]!=v for k,v in expected.items()) or not isinstance(settings["prompt"],str) or not settings["prompt"].strip() or not 0<=settings["seed"]<2**32:
            raise ValueError("environment settings changed")
        return q
    if q.get("schema") in (2,3,5,6,7,8):
        from masked_sprite import verify_media
        directions = EXTRA_ROBE_DIRECTIONS if q["schema"]==8 else ("southeast",) if q["schema"] in (6,7) else ("east",)
        if q["job"]!=m["job"] or q["model"]!=MODEL or q["manifest_sha256"]!=sha(job/"manifest.json") or m["kind"]!="player" or m["frames"]!=1 or m["direction"] not in directions:
            raise ValueError("invalid masked job")
        names=["direction.png","masked_guide.png","edit_mask.png"]
        if q["inputs"]!=[{"file":n,"sha256":sha(job/n)} for n in names]:
            raise ValueError("masked input changed")
        verify_media(job,"robe_"+m["direction"] if q["schema"] in (6,7,8) else "effort" if q["schema"]==5 else "upper" if q["schema"]==3 else "robe")
        s=q["settings"]
        if q["schema"] in (5,8) and s.get("denoising_strength") not in (0.75,1.0):raise ValueError("invalid edit strength")
        if q["schema"]==7 and s.get("denoising_strength")!=0.75:raise ValueError("invalid reduced cloth strength")
        expected={"model_type":MODEL,"image_mode":2,"video_prompt_type":"VAG","image_guide":str(job/"masked_guide.png"),
                  "image_mask":str(job/"edit_mask.png"),"model_mode":0,"denoising_strength":s["denoising_strength"] if q["schema"] in (5,7,8) else 1.0,"masking_strength":1.0,
                  "mask_expand":0,"batch_size":1,"repeat_generation":1,"resolution":"768x768","num_inference_steps":4,"prompt_enhancer":""}
        if set(s)!=set(expected)|{"seed","prompt"} or any(s[k]!=v for k,v in expected.items()) or not 0<=s["seed"]<2**32 or not isinstance(s["prompt"],str) or not s["prompt"].strip():
            raise ValueError("masked settings changed")
        return q
    layout=q.get("schema")==4
    if layout:
        from pose_layout import verify_layout
        if m["kind"]!="player" or m["direction"]!="east":
            raise ValueError("layout trial requires east player")
        verify_layout(job)
    if (q["schema"] not in (1,4) or q["job"]!=m["job"] or q["model"]!=MODEL or
        q["manifest_sha256"]!=sha(job/"manifest.json") or m["frames"]!=1 or
        [r["file"] for r in q["inputs"]] not in ((["direction.png","pose_layout.png"],) if layout else (["direction.png","reference_00.png"],["direction.png"],["direction.png","casting.png"]))):
        raise ValueError("stale or incompatible request")
    if (len(q["inputs"])==1 or q["inputs"][-1]["file"]=="casting.png") and m["direction"]!="east":
        raise ValueError("focused trial currently restricted to east")
    for r in q["inputs"]:
        if sha(job/r["file"])!=r["sha256"]:
            raise ValueError("reference changed")
    s=q["settings"]
    allowed={"model_type","prompt","image_mode","video_prompt_type","image_refs","seed",
             "batch_size","repeat_generation","resolution","num_inference_steps","prompt_enhancer"}
    if set(s)!=allowed or not isinstance(s["prompt"],str) or not s["prompt"].strip():
        raise ValueError("unexpected or missing pilot settings")
    if (s["model_type"]!=MODEL or s["image_refs"]!=[str(job/r["file"]) for r in q["inputs"]] or
        s["video_prompt_type"]!="KI" or s["image_mode"]!=1 or s["batch_size"]!=1 or
        s["repeat_generation"]!=1 or s["resolution"]!="768x768" or s["num_inference_steps"]!=4 or
        s["prompt_enhancer"]!="" or not 0<=s["seed"]<2**32):
        raise ValueError("pilot settings or input binding changed")
    return q

def build_settings(session,request):
    response=session.get_model_schema(MODEL)
    schema=response.get("metadata",{}) if isinstance(response,dict) else {}
    if not schema or "image" not in schema.get("main_output",[]):
        raise ValueError("model is not a supported image output")
    roles=schema.get("media_inputs",{}).get("image",[])
    if request["schema"] in (2,3,5,6,7,8):
        if not isinstance(roles,dict) or not roles.get("mask",False) or not schema.get("capabilities",{}).get("inpainting",False):
            raise ValueError("model does not declare inpainting support")
    elif not isinstance(roles,dict) or not roles.get("reference",False) or (len(request["inputs"])>1 and not roles.get("multiple_references",False)):
        raise ValueError("model does not declare ordered multiple reference support")
    availability=session.get_model_availability(MODEL)
    if not availability.get("available"):
        raise ValueError("WanGP reports missing or partial model files")
    settings=session.get_default_settings(MODEL)
    settings.update(request["settings"])
    return settings

def worker(root,job,install):
    job=Path(job).resolve()
    q=read_request(root,job)
    if not status(install)["ready_for_runtime_probe"]:
        raise ValueError("missing local WanGP model/dependencies; no download or generation")
    sys.path.insert(0,str(Path(root)/"tools"))
    from run_quiet import play_mode
    if play_mode():
        raise ValueError("concurrent play: local generation prohibited")
    # Use installed Python API, no browser automation or cloud API.
    os.environ["HF_HUB_OFFLINE"]="1"
    os.environ["TRANSFORMERS_OFFLINE"]="1"
    os.environ["HF_DATASETS_OFFLINE"]="1"
    install=Path(install).resolve()
    sys.path.insert(0,str(install))
    out=job/"local_output"
    out.mkdir(exist_ok=False)
    session=None
    report={"provider":"WanGP","job":q["job"],"request_sha256":sha(job/"local_request.json"),
            "reference_inputs":q["inputs"],"success":False,"visual_approved":False}
    try:
        from shared.api import init
        config=read_json(install/"wgp_config.json")
        config["image_output_codec"]="png"
        config["checkpoints_paths"]=[str((install/p).resolve()) for p in config.get("checkpoints_paths",["ckpts","."])]
        config_dir=job/"local_config"
        config_dir.mkdir(exist_ok=False)
        write_json(config_dir/"wgp_config.json",config)
        session=init(root=install,config_path=config_dir/"wgp_config.json",output_dir=out,cli_args=["--offline","--attention","sdpa","--profile","5"],
                     console_output=True,console_isatty=False)
        settings=build_settings(session,q)
        result=session.run_task(settings)
        report["errors"]=[str(e) for e in result.errors]
        files=[]
        for name in result.generated_files:
            p=Path(name)
            p=(out/p).resolve() if not p.is_absolute() else p.resolve()
            if not p.is_relative_to(out) or not p.is_file():
                raise ValueError("output outside isolated job directory or missing")
            files.append({"path":str(p),"sha256":sha(p)})
        report["outputs"]=files
        report["success"]=bool(result.success and files)
    except Exception as e:
        report["errors"]=[str(e)]
    finally:
        try:
            if session is not None:session.close()
        finally:
            write_json(job/"local_result.json",report)
    print(json.dumps(report,ensure_ascii=True))
    return int(not report["success"])

def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("--install",type=Path,default=INSTALL)
    sub=p.add_subparsers(dest="command",required=True)
    sub.add_parser("status")
    q=sub.add_parser("prepare");q.add_argument("job",type=Path);q.add_argument("--seed",type=int,default=1731);q.add_argument("--focus",action="store_true");q.add_argument("--masked",action="store_true");q.add_argument("--upper",action="store_true");q.add_argument("--layout",action="store_true");q.add_argument("--effort",action="store_true");q.add_argument("--effort-strength",type=float,choices=[0.75,1.0],default=0.75);q.add_argument("--cast-reference",action="store_true");q.add_argument("--cloth-strength",type=float,choices=[0.75,1.0],default=1.0);q.add_argument("--environment-crop",nargs="+",type=int,action="append",default=[],metavar="N")
    q=sub.add_parser("run");q.add_argument("job",type=Path);q.add_argument("--generate",action="store_true",required=True)
    q=sub.add_parser("_worker");q.add_argument("job",type=Path)
    a=p.parse_args()
    if a.command=="status":
        print(json.dumps(status(a.install),indent=2));return 0
    if a.command=="prepare":
        print(json.dumps(prepare_request(ROOT,a.job,a.seed,a.focus,a.masked,a.upper,a.layout,a.effort,a.effort_strength,a.cast_reference,a.cloth_strength,a.environment_crop),indent=2));return 0
    if a.command=="_worker":
        return worker(ROOT,a.job,a.install)
    read_request(ROOT,a.job)
    info=status(a.install)
    if not info["ready_for_runtime_probe"]:
        print(json.dumps(info,indent=2));return 2
    sys.path.insert(0,str(ROOT/"tools"))
    from run_quiet import play_mode
    if play_mode():
        raise ValueError("concurrent play: local generation prohibited")
    try:
        result=subprocess.run([info["python_candidates"][0],"-B",str(Path(__file__).resolve()),
                               "--install",str(a.install.resolve()),"_worker",str(a.job.resolve())],
                              cwd=str(ROOT),timeout=240,
                              creationflags=getattr(subprocess,"BELOW_NORMAL_PRIORITY_CLASS",0))
        return result.returncode
    except subprocess.TimeoutExpired:
        print("LOCAL_GENERATION_TIMEOUT: no approval; retain all candidate evidence")
        return 124

if __name__=="__main__":
    raise SystemExit(main())

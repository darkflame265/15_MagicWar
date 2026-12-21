"""Persistent reference and review gate for generated MagicWar art.

This records evidence and enforces technical checks, not artistic equivalence.
No generation API, uploads, or automatic visual approval.
"""
import argparse
import hashlib
import json
import re
from pathlib import Path
from PIL import Image, ImageDraw
if __package__:
    from . import troop_review
else:
    import troop_review

ROOT=Path(__file__).resolve().parents[2]
ATLAS="art/units/player/archmage_gold_atlas.webp"
CONCEPT="art/concepts/magicwar_battlefield_concept.png"
DIRECTIONS=("east","southeast","south","southwest","west","northwest","north","northeast")
CHECKS=("identity_and_equipment","paint_material_light","camera_and_proportion",
        "alpha_and_pivot","motion_and_game_scale")

def sha(path):
    return hashlib.sha256(Path(path).read_bytes()).hexdigest()

def project_path(root,path):
    root=Path(root).resolve()
    p=(root/path).resolve()
    if not p.is_relative_to(root/"art"):
        raise ValueError("reference and target must be in project art/")
    return p

def write_json(path,data):
    with Path(path).open("x",encoding="utf-8") as f:
        json.dump(data,f,ensure_ascii=False,indent=2)

def read_json(path):
    return json.loads(Path(path).read_text(encoding="utf-8"))

def prepare(root,job_id,kind,target,action,references=(),direction=None,cell=192,frames=1,opaque=False,size=None):
    root=Path(root).resolve()
    if not re.fullmatch(r"[a-zA-Z0-9_-]{1,80}",job_id):
        raise ValueError("invalid job id")
    target=project_path(root,target)
    if target.suffix.lower()!=".webp":
        raise ValueError("target must be WebP")
    if kind not in ("player","unit","environment") or not action.strip() or cell<32 or cell>4096 or not 1<=frames<=32:
        raise ValueError("invalid job spec")
    if size is not None and (kind!="environment" or not opaque or frames!=1 or len(size)!=2 or any(type(v) is not int or v<256 or v>4096 for v in size)):
        raise ValueError("rectangular size only for one opaque environment ground asset")
    if kind=="player" and (not target.is_relative_to(root/"art/units/player") or target==root/ATLAS):
        raise ValueError("player jobs must preserve the canonical atlas and use a new player asset")
    if kind=="player" and (direction not in DIRECTIONS or cell!=192 or frames>4 or opaque):
        raise ValueError("player jobs require one direction, 192px cells, 1-4 frames, transparent")
    if kind!="player" and not references:
        raise ValueError("provide approved subject-specific reference(s)")
    if kind=="environment" and len(set(references))<2:
        raise ValueError("environment requires two approved matching references")
    field_sheet = troop_review.standard(target.relative_to(root).as_posix(), cell)
    if field_sheet:
        if kind!='unit' or opaque or frames<20 or frames%5:
            raise ValueError('standard troop atlas needs five directions, idle, both steps and an action')
        references=[*troop_review.REFERENCES,*references]
    guides=["AGENTS.md","art/style_guide.md"]
    if kind=="player":guides.append("art/units/player/animation_guide.md")
    elif kind=="unit":guides.append("art/unit_proportion_guide.md")
    else:guides.append("art/environment_style_guide.md")
    guides=[{"path":p,"sha256":sha(root/p)} for p in guides]
    refs=[]
    for rel in dict.fromkeys([ATLAS,CONCEPT,*references]):
        p=project_path(root,rel)
        with Image.open(p) as im: im.verify()
        refs.append({"path":p.relative_to(root).as_posix(),"sha256":sha(p)})
    folder=root/".design/ai_art/jobs"/job_id
    folder.mkdir(parents=True,exist_ok=False)
    for i,ref in enumerate(refs):
        name=f"reference_{i:02}.png"
        with Image.open(root/ref["path"]) as im:im.convert("RGBA").save(folder/name)
        ref["attachment"]=name
        ref["attachment_sha256"]=sha(folder/name)
    if kind=="player":
        i=DIRECTIONS.index(direction)
        with Image.open(root/ATLAS) as im:
            x,y=i%4*192,i//4*192
            im.crop((x,y,x+192,y+192)).convert("RGBA").save(folder/"direction.png")
            im.crop((x,y+384,x+192,y+576)).convert("RGBA").save(folder/"casting.png")
        for name in ("direction.png","casting.png"):
            refs.append({"path":ATLAS,"sha256":sha(root/ATLAS),"attachment":name,"attachment_sha256":sha(folder/name)})
    manifest={"schema":1,"job":job_id,"kind":kind,"target":target.relative_to(root).as_posix(),
              "action":action,"direction":direction,"cell":cell,"frames":frames,"opaque":opaque,
              "guides":guides,"references":refs}
    if field_sheet:manifest['columns']=5
    if size is not None:manifest["size"]=list(size)
    write_json(folder/"manifest.json",manifest)
    prompt=(f"MagicWar production asset: {action}. Kind: {kind}; direction: {direction or 'as specified'}. "+
            (f"One opaque ground image, {size[0]}x{size[1]} pixels. " if size else f"Make {frames} independently authored frame(s) in one horizontal row, {cell}px square final cells. ")+
            "Use the ACTUAL attached approved originals, not textual resemblance. Match existing camera, proportions, "
            "palette, painted material, lighting, edge quality, equipment and ornament. Preserve identity; change only the requested pose. "
            "No redesign, no new ornament, no mechanical warp used as authored frame, no labels or extra effects. "
            +("Transparent background, no baked floor shadow. " if not opaque else "Opaque ground/background as specified. ")
            +"Reference_00 is the style atlas; reference_01 is battlefield scale/composition; other references establish subject identity. "
            +("direction.png is the exact same-direction idle anchor; casting.png is the approved cast anchor. " if kind=="player" else "")
            +"Never generate unless actual reference attachments are accepted by the generator. Keep the original anchor in every edit; "
            "previous approved frames are secondary references only. Align uniform scale and pivot, preserve clear silhouette at actual game size.")
    if field_sheet:
        prompt=prompt.replace('in one horizontal row','in five columns (S, SE, E, NE, N), rows idle, left, right, action(s)')
    (folder/"prompt.txt").write_text(prompt,encoding="utf-8")
    return folder

def verified_manifest(root,folder):
    root=Path(root).resolve()
    folder=Path(folder).resolve()
    if not folder.is_relative_to(root/".design/ai_art/jobs"):
        raise ValueError("job folder outside project jobs")
    m=read_json(folder/"manifest.json")
    if m.get("schema")!=1 or m["job"]!=folder.name:raise ValueError("invalid job manifest")
    for item in m["guides"]+m["references"]:
        p=(root/item["path"]).resolve()
        if not p.is_relative_to(root) or sha(p)!=item["sha256"]:
            raise ValueError("reference/guide changed; prepare new job: "+item["path"])
        if "attachment" in item and sha(folder/item["attachment"])!=item["attachment_sha256"]:
            raise ValueError("prepared attachment changed")
    return m

def pack_references(root,folder):
    """Make one attachable PNG, retaining every reference's exact RGBA pixels."""
    folder=Path(folder).resolve()
    m=verified_manifest(root,folder)
    if m["kind"]!="player":
        raise ValueError("single-sheet handoff currently supports player jobs; use individual PNGs otherwise")
    out=folder/"reference_sheet.png"
    meta=folder/"reference_sheet.json"
    if out.exists() or meta.exists():
        raise FileExistsError("reference sheet already exists; verify it instead")
    images={}
    for ref in m["references"]:
        name=ref["attachment"]
        with Image.open(folder/name) as im:
            images[name]=im.convert("RGBA")
    # Canonical atlas and directional crops in the first row, battlefield beneath.
    top=["reference_00.png","direction.png","casting.png"]
    rows=[top,[name for name in images if name not in top]]
    labels={"reference_00.png":"A - canonical atlas (identity, paint, camera)",
            "direction.png":"B - exact idle direction",
            "casting.png":"C - exact cast direction",
            "reference_01.png":"D - battlefield scale only"}
    pad=16
    label_height=24
    widths=[sum(images[n].width+pad for n in row)+pad for row in rows]
    heights=[max(images[n].height for n in row)+label_height+pad for row in rows]
    size=(max(widths),sum(heights)+pad)
    if max(size)>4096:
        raise ValueError("references exceed sheet limit; attach separate original PNGs")
    sheet=Image.new("RGBA",size,(45,49,58,255))
    draw=ImageDraw.Draw(sheet)
    entries=[]
    y=pad
    for row,height in zip(rows,heights):
        x=pad
        for name in row:
            im=images[name]
            draw.text((x,y),labels.get(name,name),fill=(245,245,245,255))
            rect=(x,y+label_height,x+im.width,y+label_height+im.height)
            # No mask, resize, flattening, or conversion of the source alpha.
            sheet.paste(im,rect[:2])
            entries.append({"attachment":name,"rect":list(rect),"rgba_sha256":hashlib.sha256(im.tobytes()).hexdigest()})
            x+=im.width+pad
        y+=height
    sheet.save(out)
    write_json(meta,{"schema":1,"job":m["job"],"manifest_sha256":sha(folder/"manifest.json"),
                     "sheet_sha256":sha(out),"size":list(size),"entries":entries})
    verify_reference_sheet(root,folder)
    return out

def verify_reference_sheet(root,folder,received=None):
    """Check pixels in a local or returned attachment; not generator acceptance."""
    folder=Path(folder).resolve()
    m=verified_manifest(root,folder)
    meta=read_json(folder/"reference_sheet.json")
    sheet=folder/"reference_sheet.png"
    if (meta.get("schema")!=1 or meta["job"]!=m["job"] or
        meta["manifest_sha256"]!=sha(folder/"manifest.json") or meta["sheet_sha256"]!=sha(sheet)):
        raise ValueError("reference sheet manifest changed")
    expected={r["attachment"] for r in m["references"]}
    names=[e["attachment"] for e in meta["entries"]]
    if set(names)!=expected or len(names)!=len(expected):
        raise ValueError("reference sheet missing or duplicate reference")
    selected=Path(received).resolve(strict=True) if received else sheet
    with Image.open(selected) as im:
        pixels=im.convert("RGBA")
    if list(pixels.size)!=meta["size"]:
        raise ValueError("reference sheet dimensions changed")
    for entry in meta["entries"]:
        with Image.open(folder/entry["attachment"]) as im:
            original=im.convert("RGBA")
        crop=pixels.crop(tuple(entry["rect"]))
        if (crop.size!=original.size or crop.tobytes()!=original.tobytes() or
            hashlib.sha256(crop.tobytes()).hexdigest()!=entry["rgba_sha256"]):
            raise ValueError("reference pixels changed: "+entry["attachment"])
    return {"job":m["job"],"file":str(selected),"sha256":sha(selected),"references":len(names),
            "exact_reference_pixels":True,"generator_acceptance_verified":False}

def export_handoff(root,folder,focus=False):
    """Expose only the image(s) to attach, never job metadata or drafts."""
    root=Path(root).resolve()
    folder=Path(folder).resolve()
    m=verified_manifest(root,folder)
    if focus:
        if m["kind"]!="player":
            raise ValueError("direction focus is only available for player jobs")
        # Supplement to the full reference already attached in the chat.
        names=["direction.png"]
    elif m["kind"]=="player":
        if not (folder/"reference_sheet.png").exists():
            pack_references(root,folder)
        verify_reference_sheet(root,folder)
        names=["reference_sheet.png"]
    else:
        names=[r["attachment"] for r in m["references"]]
    base=root/".design/ai_art/handoff"
    destination=base/(m["job"]+("-focus" if focus else ""))
    if base.resolve()!=base or destination.resolve()!=destination:
        raise ValueError("handoff directory must not be redirected")
    destination.mkdir(parents=True,exist_ok=True)
    # Do not remove user files or silently replace modified copies.
    if any(p.name not in names or not p.is_file() or p.is_symlink() for p in destination.iterdir()):
        raise ValueError("handoff folder contains unexpected files; use a new job")
    for name in names:
        src=folder/name
        dst=destination/name
        if dst.exists():
            if sha(dst)!=sha(src):
                raise ValueError("handoff file changed: "+name)
        else:
            with dst.open("xb") as out:
                out.write(src.read_bytes())
    return destination

def inspect(root,folder,source):
    folder=Path(folder).resolve()
    m=verified_manifest(root,folder)
    source=Path(source).resolve(strict=True)
    with Image.open(source) as im:
        if getattr(im,"n_frames",1)!=1:raise ValueError("single image required")
        image=im.convert("RGBA")
    cell,n=m["cell"],m["frames"]
    width,height=m.get("size",[cell,cell])
    errors=[]
    columns=m.get('columns',n)
    if image.size!=(width*columns,height*(n//columns)):errors.append("wrong grid dimensions; normalize before review")
    rows=[]
    seen=set()
    if not errors:
        for i in range(n):
            x,y=(i%columns)*width,(i//columns)*height
            frame=image.crop((x,y,x+width,y+height))
            alpha=frame.getchannel("A")
            box=alpha.point(lambda x:255 if x>=128 else 0).getbbox()
            if box is None:errors.append(f"frame {i}: empty")
            elif not m["opaque"]:
                if min(box[0],box[1],cell-box[2],cell-box[3])<2:errors.append(f"frame {i}: opaque silhouette clips margin")
                if any(alpha.crop(r).getbbox() for r in [(0,0,cell,1),(0,cell-1,cell,cell),(0,0,1,cell),(cell-1,0,cell,cell)]):errors.append(f"frame {i}: nontransparent cell edge")
            elif alpha.getextrema()!=(255,255):errors.append(f"frame {i}: expected opaque ground")
            digest=hashlib.sha256(frame.tobytes()).hexdigest()
            if digest in seen:errors.append(f"frame {i}: duplicate pixels")
            seen.add(digest)
            rows.append({"frame":i,"bbox_alpha128":box,"rgba_sha256":digest})
    # Same pixel scale for player frames: compare original 192px crop plus candidate,
    # on light/dark backgrounds and at representative 54px world size.
    ref_file="direction.png" if m["kind"]=="player" else m["references"][-1]["attachment"]
    with Image.open(folder/ref_file) as im:reference=im.convert("RGBA")
    if m["kind"]!="player":reference.thumbnail((cell,cell),Image.Resampling.LANCZOS)
    preview_cell=min(cell,384)
    if max(width,height)>384 or image.size!=(width*n,height):
        image_preview=image.copy()
        image_preview.thumbnail((preview_cell*n,preview_cell))
        reference.thumbnail((preview_cell,preview_cell))
    else:image_preview=image
    w=max(550,preview_cell+image_preview.width+36)
    h=2*(preview_cell+36)+100
    w=max(w,80+n*62+10)
    board=Image.new("RGB",(w,h),"#20242c")
    d=ImageDraw.Draw(board)
    d.text((10,8),"Approved reference | Candidate (dark / light / game-scale)",fill="white")
    for index,bg in enumerate(("#292e36","#c0c4cc")):
        y=30+index*(preview_cell+36)
        d.rectangle((8,y,w-8,y+preview_cell),fill=bg)
        board.paste(reference,(10,y),reference)
        board.paste(image_preview,(preview_cell+24,y),image_preview)
    y=30+2*(preview_cell+36)
    small=reference.resize((54,54),Image.Resampling.LANCZOS)
    board.paste(small,(10,y),small)
    if image.size==(width*n,height):
        for i in range(n):
            mini=image.crop((i*width,0,(i+1)*width,height));mini.thumbnail((54,54),Image.Resampling.LANCZOS)
            board.paste(mini,(80+i*62,y),mini)
    board_path=folder/"comparison.png"
    report_path=folder/"inspection.json"
    if board_path.exists() or report_path.exists():raise FileExistsError("new candidate requires new job")
    comparison=None
    if not errors and 'columns' in m:
        board,comparison=troop_review.review(folder,m,image,errors)
    board.save(board_path)
    report={"source":str(source),"source_sha256":sha(source),"manifest_sha256":sha(folder/"manifest.json"),
            "comparison_sha256":sha(board_path),"size":list(image.size),"frames":rows,"errors":errors,
            "technical_pass":not errors,"visual_approval":False}
    if comparison is not None:report['troop_review']=comparison
    write_json(report_path,report)
    return report

def required_checks(m,i):
    if troop_review.standard(m['target'],m['cell']):
        if m.get('columns')!=5 or not i.get('troop_review'):
            raise ValueError('missing troop direction / mixed formation evidence')
        return {*CHECKS,'mixed_formation_and_gait'}
    return set(CHECKS)

def approve(root,folder,delivery,visual,reviewer):
    folder=Path(folder).resolve()
    m=verified_manifest(root,folder)
    i=read_json(folder/"inspection.json")
    if not i["technical_pass"] or i["errors"]:raise ValueError("technical review failed")
    if i["manifest_sha256"]!=sha(folder/"manifest.json") or i["comparison_sha256"]!=sha(folder/"comparison.png") or i["source_sha256"]!=sha(i["source"]):
        raise ValueError("review evidence changed")
    if not delivery.strip() or not reviewer.strip() or set(visual)!=required_checks(m,i) or any(not str(v).strip() for v in visual.values()):
        raise ValueError("actual reference delivery evidence and all visual checks required")
    receipt={"schema":1,"job":m["job"],"target":m["target"],"source_sha256":i["source_sha256"],
             "manifest_sha256":i["manifest_sha256"],"inspection_sha256":sha(folder/"inspection.json"),
             "reference_delivery_attestation":delivery,"visual_review_attestation":visual,"reviewer":reviewer}
    write_json(folder/"approval.json",receipt)
    return folder/"approval.json"

def verify_receipt(root,receipt,source,target):
    root=Path(root).resolve()
    receipt=Path(receipt).resolve()
    if receipt.name!="approval.json":raise ValueError("expected approval.json")
    folder=receipt.parent
    m=verified_manifest(root,folder)
    a=read_json(receipt)
    i=read_json(folder/"inspection.json")
    if (a.get("schema")!=1 or a["job"]!=m["job"] or a["target"]!=m["target"] or
        a["manifest_sha256"]!=sha(folder/"manifest.json") or a["inspection_sha256"]!=sha(folder/"inspection.json") or
        i["comparison_sha256"]!=sha(folder/"comparison.png") or not i["technical_pass"] or i["errors"] or
        a["source_sha256"]!=sha(source) or a["source_sha256"]!=i["source_sha256"] or
        project_path(root,target).relative_to(root).as_posix()!=a["target"] or
        not a["reference_delivery_attestation"].strip() or not a["reviewer"].strip() or
        set(a["visual_review_attestation"])!=required_checks(m,i) or any(not str(v).strip() for v in a["visual_review_attestation"].values())):
        raise ValueError("approval no longer matches source, destination or evidence")
    return a

def main():
    p=argparse.ArgumentParser(description=__doc__)
    sub=p.add_subparsers(dest="cmd",required=True)
    q=sub.add_parser("prepare")
    q.add_argument("job")
    q.add_argument("--kind",required=True,choices=["player","unit","environment"])
    q.add_argument("--target",required=True)
    q.add_argument("--action",required=True)
    q.add_argument("--reference",action="append",default=[])
    q.add_argument("--direction",choices=DIRECTIONS)
    q.add_argument("--cell",type=int,default=192)
    q.add_argument("--frames",type=int,default=1)
    q.add_argument("--opaque",action="store_true")
    q.add_argument("--size",nargs=2,type=int,metavar=("WIDTH","HEIGHT"))
    q=sub.add_parser("pack");q.add_argument("job",type=Path)
    q=sub.add_parser("handoff");q.add_argument("job",type=Path);q.add_argument("--focus",action="store_true")
    q=sub.add_parser("verify-pack");q.add_argument("job",type=Path);q.add_argument("--received",type=Path)
    q=sub.add_parser("inspect");q.add_argument("job",type=Path);q.add_argument("source",type=Path)
    q=sub.add_parser("approve");q.add_argument("job",type=Path);q.add_argument("--delivery",required=True);q.add_argument("--visual-json",required=True,type=Path);q.add_argument("--reviewer",required=True)
    a=p.parse_args()
    if a.cmd=="prepare":
        print(prepare(ROOT,a.job,a.kind,a.target,a.action,a.reference,a.direction,a.cell,a.frames,a.opaque,a.size))
    elif a.cmd=="handoff":
        print(export_handoff(ROOT,a.job,a.focus))
    elif a.cmd=="pack":
        print(pack_references(ROOT,a.job))
    elif a.cmd=="verify-pack":
        print(json.dumps(verify_reference_sheet(ROOT,a.job,a.received),ensure_ascii=False))
    elif a.cmd=="inspect":
        result=inspect(ROOT,a.job,a.source);print(json.dumps(result,ensure_ascii=False));return int(not result["technical_pass"])
    else:print(approve(ROOT,a.job,a.delivery,read_json(a.visual_json),a.reviewer))
    return 0

if __name__=="__main__":raise SystemExit(main())

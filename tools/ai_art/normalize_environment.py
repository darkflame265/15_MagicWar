"""Conservative alpha cleanup for one generated environment prop.
No stretching, invented pixels, or automatic approval. Original and receipt stay intact.
"""
import argparse
from pathlib import Path
import numpy as np
from PIL import Image
from art_job import ROOT,verified_manifest,read_json,sha,write_json
from normalize_sprite import matte
from local_art import read_request


def normalize(root,job):
    job=Path(job).resolve()
    m=verified_manifest(root,job)
    if m["kind"]!="environment" or m["opaque"] or m["frames"]!=1 or "size" in m:raise ValueError("one transparent prop required")
    request=read_request(root,job)
    receipt=read_json(job/"local_result.json")
    if not receipt["success"] or len(receipt["outputs"])!=1 or receipt["job"]!=m["job"] or receipt["request_sha256"]!=sha(job/"local_request.json") or receipt["reference_inputs"]!=request["inputs"]:raise ValueError("valid generation receipt required")
    source=Path(receipt["outputs"][0]["path"]).resolve(strict=True)
    if not source.is_relative_to(job/"local_output") or sha(source)!=receipt["outputs"][0]["sha256"]:raise ValueError("candidate changed")
    with Image.open(source) as im:rgb=im.convert("RGB")
    w,h=rgb.size
    if min(w,h)<192 or max(w,h)>2048:raise ValueError("unsupported source geometry")
    pixels=np.asarray(rgb,dtype=np.float32)
    border=np.concatenate((pixels[:8].reshape(-1,3),pixels[-8:].reshape(-1,3),pixels[:,:8].reshape(-1,3),pixels[:,-8:].reshape(-1,3)))
    bg=np.median(border,axis=0)
    if np.quantile(np.linalg.norm(border-bg,axis=1),.99)>12 or np.max(np.linalg.norm(border-bg,axis=1))>30:raise ValueError("nonuniform or clipped background")
    side=max(w,h)
    square=Image.new("RGB",(side,side),tuple(np.rint(bg).astype(int)))
    offset=((side-w)//2,(side-h)//2)
    square.paste(rgb,offset)
    rgba,report=matte(square)
    # Keep original uniform proportions, center and padding. Only downsample;
    # smaller sources are centered inside the target, never upscaled.
    cell=m["cell"]
    if side>cell:rgba=rgba.resize((cell,cell),Image.Resampling.LANCZOS)
    elif side<cell:
        out=Image.new("RGBA",(cell,cell));out.paste(rgba,((cell-side)//2,(cell-side)//2));rgba=out
    box=rgba.getchannel("A").point(lambda a:255 if a>=128 else 0).getbbox()
    if not box or min(box[0],box[1],cell-box[2],cell-box[3])<2:raise ValueError("foreground clips canvas")
    path=job/"aligned_candidate.png"
    with path.open("xb") as f:rgba.save(f,format="PNG")
    write_json(job/"environment_normalization.json",dict(report,source_sha256=sha(source),source_size=[w,h],square_padding=list(offset),output_size=list(rgba.size),output_bbox=list(box),output_sha256=sha(path),visual_approved=False))
    return path

if __name__=="__main__":
    p=argparse.ArgumentParser(description=__doc__);p.add_argument("job",type=Path);a=p.parse_args();print(normalize(ROOT,a.job))

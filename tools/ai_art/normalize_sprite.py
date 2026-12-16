"""Conservative cleanup of generated single-sprite candidates.

Flat background only. No pose synthesis, silhouette-fit resizing or art approval.
Canvas pivot stays at (96,98); optional translation requires an explicit review.
"""
import argparse
from pathlib import Path
import json
import numpy as np
from scipy import ndimage as ndi
from PIL import Image
from art_job import ROOT,sha,verified_manifest,read_json,write_json

def matte(image):
    rgb=np.asarray(image.convert("RGB"),dtype=np.float32)
    h,w=rgb.shape[:2]
    if h!=w or h<192 or h>2048:
        raise ValueError("expected a single square sprite")
    border=np.concatenate((rgb[:8].reshape(-1,3),rgb[-8:].reshape(-1,3),
                           rgb[:,:8].reshape(-1,3),rgb[:,-8:].reshape(-1,3)))
    bg=np.median(border,axis=0)
    distance=np.linalg.norm(rgb-bg,axis=2)
    noise=float(np.quantile(np.linalg.norm(border-bg,axis=1),.99))
    if noise>12 or float(np.max(np.linalg.norm(border-bg,axis=1)))>30:
        raise ValueError("nonuniform or clipped background")
    lo=max(8.,noise+4.)
    hi=max(26.,lo+15.)
    # Exclude exterior background; preserve enclosed cloth details.
    core=distance>=hi
    labels,count=ndi.label(core)
    sizes=np.bincount(labels.ravel());sizes[0]=0
    if not count:raise ValueError("no foreground")
    biggest=int(sizes.argmax())
    if sizes[biggest]<h*w*.04 or sizes[biggest]>h*w*.78:
        raise ValueError("implausible foreground area")
    if sizes.sum()-sizes[biggest]>max(16,sizes[biggest]*.025):
        raise ValueError("multiple significant foreground components")
    core=ndi.binary_fill_holes(labels==biggest)
    # Only allow a narrow antialias fringe adjacent to the actual silhouette.
    fringe=ndi.binary_dilation(core,iterations=max(2,round(w/192)))
    exterior=ndi.binary_propagation(np.pad(np.ones((h-2,w-2),dtype=bool),1,constant_values=False)==False,
                                    mask=(distance<lo))
    opaque=core & ~exterior
    if not opaque.any():raise ValueError("empty matte")
    _,indices=ndi.distance_transform_edt(~opaque,return_indices=True)
    nearest=rgb[indices[0],indices[1]]
    delta=nearest-bg
    fraction=np.clip(np.sum((rgb-bg)*delta,axis=2)/np.maximum(np.sum(delta*delta,axis=2),1),0,1)
    alpha=np.where(opaque,1.,np.where(fringe & ~exterior & (distance>=lo),fraction,0.))
    # Decontaminate only edge pixels; do not recolor the opaque sprite.
    corrected=np.clip((rgb-bg*(1-alpha[...,None]))/np.maximum(alpha[...,None],1e-4),0,255)
    rgba=np.dstack((corrected,np.rint(alpha*255))).astype(np.uint8)
    rgba[rgba[:,:,3]==0,:3]=0
    result=Image.fromarray(rgba,"RGBA")
    box=result.getchannel("A").point(lambda a:255 if a>=128 else 0).getbbox()
    if not box or min(box[0],box[1],w-box[2],h-box[3])<max(2,w//96):
        raise ValueError("sprite clips source margin")
    return result,{"background_rgb":bg.tolist(),"border_noise_p99":noise,"source_bbox":list(box)}

def align(image,offset=(0,0)):
    if image.width!=image.height or image.width<192:
        raise ValueError("invalid source canvas")
    if len(offset)!=2 or any(not isinstance(v,int) or abs(v)>12 for v in offset):
        raise ValueError("translation must be explicitly bounded to 12 pixels")
    out=image.resize((192,192),Image.Resampling.LANCZOS)
    if offset!=(0,0):
        original_box=out.getchannel("A").getbbox()
        if not original_box or not (0<=original_box[0]+offset[0] and original_box[2]+offset[0]<=192 and 0<=original_box[1]+offset[1] and original_box[3]+offset[1]<=192):
            raise ValueError("translation would crop visible pixels")
        moved=Image.new("RGBA",(192,192))
        moved.paste(out,offset)
        out=moved
    a=out.getchannel("A")
    bbox=a.point(lambda x:255 if x>=128 else 0).getbbox()
    if not bbox or min(bbox[0],bbox[1],192-bbox[2],192-bbox[3])<2 or any(a.crop(r).getbbox() for r in ((0,0,192,1),(0,191,192,192),(0,0,1,192),(191,0,192,192))):
        raise ValueError("aligned sprite clips margin")
    return out,list(bbox)

def normalize(root,job,offset=(0,0)):
    job=Path(job).resolve()
    m=verified_manifest(root,job)
    if m["kind"]!="player" or m["frames"]!=1:raise ValueError("single player frame required")
    receipt=read_json(job/"local_result.json")
    if not receipt["success"] or len(receipt["outputs"])!=1 or receipt["job"]!=m["job"] or receipt["request_sha256"]!=sha(job/"local_request.json"):
        raise ValueError("successful local generation receipt required")
    source=Path(receipt["outputs"][0]["path"]).resolve(strict=True)
    if not source.is_relative_to(job/"local_output") or sha(source)!=receipt["outputs"][0]["sha256"]:
        raise ValueError("candidate changed")
    with Image.open(source) as im:
        im=im.convert("RGBA")
    if im.getchannel("A").getextrema()[0]==255:
        rgba,stats=matte(im)
    else:
        rgba,stats=im,{"existing_alpha":True}
    frame,bbox=align(rgba,offset)
    mask_stats=None
    schema=read_json(job/"local_request.json").get("schema")
    if schema in (2,3,5,6,7,8):
        from local_art import read_request
        from masked_sprite import preserve,clean_detached_fringe
        read_request(root,job)
        if offset!=(0,0):raise ValueError("masked edit must preserve exact canvas alignment")
        profile="robe_"+m["direction"] if schema in (6,7,8) else "effort" if schema==5 else "upper" if schema==3 else "robe"
        with Image.open(job/"direction.png") as original:
            frame,mask_stats=preserve(original,frame,profile)
            frame,fringe_stats=clean_detached_fringe(original,frame,profile)
            mask_stats["profile"]=profile
            mask_stats.update(fringe_stats)
        frame,bbox=align(frame)
        if mask_stats["protected_changed"] or not mask_stats["editable_changed"]:
            raise ValueError("masked preservation failed or no change")
    with Image.open(job/"direction.png") as ref:
        baseline=ref.convert("RGBA").getchannel("A").point(lambda x:255 if x>=128 else 0).getbbox()
    if not baseline:raise ValueError("missing original silhouette")
    # Reject unexpected scale jumps, never resize individual silhouette to fit.
    height=bbox[3]-bbox[1];ref_height=baseline[3]-baseline[1]
    if not .80<=height/ref_height<=1.16:
        raise ValueError("silhouette height differs beyond review range")
    output=job/"aligned_candidate.png"
    if output.exists() or (job/"normalization.json").exists():
        raise FileExistsError("preserve existing candidate; new job for retry")
    frame.save(output)
    info={"source_sha256":sha(source),"output_sha256":sha(output),"canvas":[192,192],
          "pivot":[96,98],"translation":list(offset),"bbox":bbox,"reference_bbox":list(baseline),
          "uniform_canvas_resize":True,"matte":stats,"masked_preservation":mask_stats,"visual_approved":False}
    write_json(job/"normalization.json",info)
    return info

if __name__=="__main__":
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("job",type=Path)
    p.add_argument("--offset",nargs=2,type=int,default=[0,0])
    a=p.parse_args()
    print(json.dumps(normalize(ROOT,a.job,tuple(a.offset))))

"""Verify approved glide stills and create a lossless technical preview, not runtime approval."""
import argparse
import hashlib
import json
from pathlib import Path
from PIL import Image
from art_job import verify_receipt

ROOT = Path(__file__).resolve().parents[2]
DIRECTIONS = "east southeast south southwest west northwest north northeast".split()


def sha(p):
    return hashlib.sha256(p.read_bytes()).hexdigest()


def rgba(p):
    with Image.open(p) as im:
        if im.size != (192, 192) or getattr(im, "n_frames", 1) != 1:
            raise ValueError(f"Invalid still: {p}")
        return im.convert("RGBA")


def build(direction, jobs, output, root=ROOT):
    if direction not in DIRECTIONS or len(jobs) != 3 or len({p.resolve() for p in jobs}) != 3:
        raise ValueError("Three distinct approved glide jobs required in playback order")
    frames, panels, records = [], [], []
    original, mask = None, None
    for i, job in enumerate(jobs, 1):
        source = job / Path(json.loads((job / "inspection.json").read_text(encoding="utf-8"))["source"]).name
        receipt = job / "approval.json"
        target = f"art/units/player/archmage_glide_{direction}_{i:02}.webp"
        verify_receipt(root, receipt, source, target)
        ref = rgba(job / "direction.png").tobytes()
        with Image.open(job / "edit_mask.png") as im:
            if im.size != (768, 768):
                raise ValueError("Invalid mask size")
            edit = im.convert("L").resize((192, 192), Image.Resampling.NEAREST).tobytes()
        if original is None:
            original, mask = ref, edit
        elif ref != original or edit != mask:
            raise ValueError("Mixed canonical reference or mask")
        still = rgba(root / target)
        pixels = still.tobytes()
        if pixels != rgba(source).tobytes():
            raise ValueError("Imported frame differs from approved source")
        if any(not m and pixels[k*4:k*4+4] != original[k*4:k*4+4] for k,m in enumerate(mask)):
            raise ValueError("Protected pixels changed")
        frames.append(still)
        panel = Image.new("RGB", (384, 246))
        for x, bg in ((0, 32), (192, 220)):
            layer = Image.new("RGBA", (192, 192), (bg,bg,bg,255))
            layer.alpha_composite(still)
            panel.paste(layer.convert("RGB"), (x,0))
            panel.paste((bg,bg,bg), (x,192,x+192,246))
            panel.paste(layer.convert("RGB").resize((54,54), Image.Resampling.LANCZOS), (x+69,192))
        panels.append(panel)
        records.append({"path":target,"sha256":sha(root/target),"job":job.name,
                        "approval_sha256":sha(receipt),"duration_ms":90})
    transitions = []
    for i,a in enumerate(frames):
        b = frames[(i+1)%3]
        pa,pb = a.tobytes(),b.tobytes()
        changed = sum(pa[k:k+4] != pb[k:k+4] and bool(pa[k+3] or pb[k+3]) for k in range(0,len(pa),4))
        if not changed:
            raise ValueError("Duplicate visible frame, including loop seam")
        # A file-level difference is not enough: check both contrasting
        # backgrounds at the intended 54px display size, including wraparound.
        counts = {}
        for label, x in (("dark", 69), ("light", 261)):
            region = (x, 192, x+54, 246)
            ga = panels[i].crop(region).tobytes()
            gb = panels[(i+1)%3].crop(region).tobytes()
            counts[label+"_changed_54"] = sum(
                max(abs(ga[k+c]-gb[k+c]) for c in range(3)) >= 8
                for k in range(0,len(ga),3))
        if not any(counts.values()):
            raise ValueError("Indistinguishable 54px frame transition, including loop seam")
        transitions.append({"from":i+1,"to":(i+1)%3+1,"changed_pixels":changed,**counts})
    output.mkdir(parents=True, exist_ok=False)
    preview = output / "glide_preview.png"
    panels[0].save(preview,save_all=True,append_images=panels[1:],duration=[90]*3,loop=0,disposal=0,blend=0)
    with Image.open(preview) as im:
        if im.n_frames != 3 or im.info.get("loop") != 0:
            raise ValueError("Preview count or loop mismatch")
        for i,panel in enumerate(panels):
            im.seek(i)
            if im.info.get("duration") != 90 or im.convert("RGB").tobytes() != panel.tobytes():
                raise ValueError("Preview timing or pixel mismatch")
    sheet = Image.new("RGB",(384*3,246))
    for i,panel in enumerate(panels):
        sheet.paste(panel,(384*i,0))
    sheet.save(output/"comparison.png")
    result = {"schema":1,"direction":direction,"clip":"glide","frames":records,
              "duration_ms":270,"protected_pixels":mask.count(0),"transitions":transitions,
              "preview_sha256":sha(preview),"comparison_sha256":sha(output/"comparison.png"),
              "still_receipts_verified":True,"timing_file_verified":True,
              "game_scale_distinctness_checked":True,
              "temporal_visual_review":False,"runtime_verified":False}
    (output/"sequence_review.json").write_text(json.dumps(result,indent=2)+"\n",encoding="utf-8")
    return result


if __name__ == "__main__":
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("direction",choices=DIRECTIONS)
    p.add_argument("jobs",type=Path,nargs=3)
    p.add_argument("--output",type=Path,required=True)
    a = p.parse_args()
    print(json.dumps(build(a.direction,a.jobs,a.output),indent=2))

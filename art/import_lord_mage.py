"""Install a reviewed four-pose Lord Mage transparent sprite sheet.
Run from project root: python art/import_lord_mage.py <png> --apply
"""
from pathlib import Path
from PIL import Image
from tempfile import TemporaryDirectory
import argparse
import hashlib
from convert_atlas_to_webp import convert

ROOT = Path(__file__).resolve().parents[1]
DEST = ROOT / "art/units/bosses/lord_mage.webp"
CELL = 384

def prepare(source, phase2=False):
    im = Image.open(source).convert("RGBA")
    w,h = im.size
    grid = (2,2) if .95 <= w/h <= 1.05 and min(w,h)>=768 else (4,1) if 3.7 <= w/h <= 4.3 and w>=1024 and h>=256 else None
    if grid is None:
        raise ValueError("Expected a 2x2 or 4x1 grid of square cells")
    if im.getchannel("A").getextrema()[0] > 16:
        raise ValueError("Real transparent background required")
    atlas = Image.new("RGBA",(CELL*4,CELL))
    for i in range(4):
        cols,rows=grid
        x,y=i%cols,i//cols
        cell = im.crop((round(x*w/cols),round(y*h/rows),round((x+1)*w/cols),round((y+1)*h/rows)))
        # The approved awakening sheet includes wide, translucent energy effects.
        # Ignore near-transparent background noise; preserve the four actual poses.
        if phase2:
            cell.putalpha(cell.getchannel("A").point(lambda a: a if a>16 else 0))
        b = cell.getchannel("A").point(lambda a:255 if a>32 else 0).getbbox()
        if b is None:
            raise ValueError(f"Empty pose {i+1}")
        x0,y0,x1,y1=b
        if (not phase2 and min(x0,y0,cell.width-x1,cell.height-y1)<2) or y1-y0<180:
            raise ValueError(f"Clipped or undersized pose {i+1}")
        crop=cell.crop(cell.getchannel("A").getbbox() if phase2 else b)
        if crop.width/crop.height>(1.8 if i==3 else 1.2) or crop.width/crop.height<.25:
            raise ValueError(f"Unexpected silhouette {i+1}")
        if i == 0:
            base_scale = min(304/crop.height,340/crop.width,1.0)
        scale=min(base_scale,304/crop.height,340/crop.width)
        sprite=crop.resize((round(crop.width*scale),round(crop.height*scale)),Image.Resampling.LANCZOS)
        atlas.paste(sprite,(i*CELL+(CELL-sprite.width)//2,320-sprite.height))
    for i in range(4):
        if atlas.crop((i*CELL,0,(i+1)*CELL,CELL)).getchannel("A").getbbox() is None:
            raise ValueError(f"Empty packed pose {i+1}")
    return atlas

def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("source",type=Path);p.add_argument("--apply",action="store_true");p.add_argument("--miniature",action="store_true");p.add_argument("--phase2",action="store_true")
    args=p.parse_args()
    dest=DEST.with_name("lord_mage_miniature.webp") if args.miniature else DEST
    if args.phase2:
        dest=DEST.with_name("lord_mage_phase2_miniature.webp")
    if args.phase2 and args.apply and dest.exists():
        raise FileExistsError(f"Refusing to replace existing phase two atlas: {dest}")
    atlas=prepare(args.source, phase2=args.phase2)
    preview=ROOT/(".godot/lord_mage_phase2_candidate.png" if args.phase2 else ".godot/lord_mage_candidate.png")
    preview.parent.mkdir(parents=True,exist_ok=True);atlas.save(preview)
    if args.apply:
        DEST.parent.mkdir(parents=True,exist_ok=True)
        archive=ROOT/".design/ai_art/sources";archive.mkdir(parents=True,exist_ok=True)
        data=args.source.read_bytes()
        (archive/(hashlib.sha256(data).hexdigest()+args.source.suffix.lower())).write_bytes(data)
        convert(preview,dest)
    print("Lord Mage atlas:",atlas.size,"installed:",args.apply)

if __name__=="__main__":
    main()

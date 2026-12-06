"""Import the approved 4x4 grimoire sheet without touching existing boss art."""
import argparse, hashlib, sys
from pathlib import Path
from PIL import Image, ImageChops, ImageFilter
ROOT=Path(__file__).resolve().parents[1]
sys.path.insert(0,str(ROOT/"art"))
from convert_atlas_to_webp import convert

def main():
    parser=argparse.ArgumentParser()
    parser.add_argument("source",type=Path)
    parser.add_argument("--dry-run",action="store_true")
    args=parser.parse_args()
    source=args.source.resolve()
    raw=source.read_bytes()
    im=Image.open(source).convert("RGBA")
    w,h=im.size
    if abs(w/h-1)>0.04 or min(w,h)<768:
        raise ValueError("Expected a square 4x4 sheet")
    atlas=Image.new("RGBA",(1024,1024))
    cells=[]
    for i in range(16):
        x,y=i%4,i//4
        cell=im.crop((x*w//4,y*h//4,(x+1)*w//4,(y+1)*h//4))
        alpha=cell.getchannel("A")
        core=alpha.point(lambda a:255 if a>=210 else 0)
        box=core.getbbox()
        if not box or core.histogram()[255]<400:
            raise ValueError(f"Missing book {i}")
        if box[0]<=1 or box[1]<=1 or box[2]>=cell.width-1 or box[3]>=cell.height-1:
            raise ValueError(f"Possible clipped book or opaque background {i}: {box}")
        alpha=ImageChops.multiply(alpha.point(lambda a:0 if a<=155 else min(255,round((a-155)*255/100))),core.filter(ImageFilter.MaxFilter(5)))
        cell.putalpha(alpha)
        box=alpha.getbbox()
        cells.append(cell.crop(box))
    scale=min(224/max(c.width for c in cells),180/max(c.height for c in cells))
    for i,cell in enumerate(cells):
        cell=cell.resize((round(cell.width*scale),round(cell.height*scale)),Image.Resampling.LANCZOS)
        frame=Image.new("RGBA",(256,256))
        frame.alpha_composite(cell,((256-cell.width)//2,200-cell.height))
        atlas.paste(frame,(i%4*256,i//4*256))
        print(i,frame.getchannel("A").getbbox())
    if args.dry_run:
        return
    target=ROOT/"art/units/bosses/animation/lord_grimoire.webp"
    if target.exists():
        raise FileExistsError(target)
    archive=ROOT/".design/ai_art/sources"
    archive.mkdir(parents=True,exist_ok=True)
    original=archive/(hashlib.sha256(raw).hexdigest()+".png")
    if not original.exists():
        original.write_bytes(raw)
    aligned=ROOT/".design/lord_grimoire_aligned.png"
    atlas.save(aligned)
    convert(aligned,target)
    print(target,hashlib.sha256(target.read_bytes()).hexdigest())
if __name__=="__main__":
    main()

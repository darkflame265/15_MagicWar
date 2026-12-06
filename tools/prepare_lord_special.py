"""Prepare a 4x4 source: first eight awakening, last eight death frames."""
import argparse
import hashlib
import sys
from pathlib import Path
from PIL import Image, ImageFilter, ImageChops
sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "art"))
from convert_atlas_to_webp import convert

def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("source", type=Path)
    args = parser.parse_args()
    root = Path(__file__).resolve().parents[1]
    source = args.source.resolve()
    im = Image.open(source).convert("RGBA")
    w, h = im.size
    if abs(w/h-1)>0.03 or min(w,h)<1000:
        raise ValueError("Expected square 4x4 source")
    targets = [root/"art/units/bosses/animation"/f"lord_{key}.webp" for key in ("awakening","death")]
    if any(p.exists() for p in targets):
        raise FileExistsError("Refusing to overwrite existing special atlas")
    raw = source.read_bytes()
    archive = root/".design/ai_art/sources"
    archive.mkdir(parents=True,exist_ok=True)
    original = archive/(hashlib.sha256(raw).hexdigest()+".png")
    if not original.exists():
        original.write_bytes(raw)
    outputs = [Image.new("RGBA",(1536,768)) for _ in range(2)]
    scale = 320/(h/4)
    for i in range(16):
        col,row=i%4,i//4
        cell=im.crop((col*w//4,row*h//4,(col+1)*w//4,(row+1)*h//4))
        a=cell.getchannel("A")
        core=a.point(lambda v:255 if v>=185 else 0)
        box=core.getbbox()
        if not box or core.histogram()[255]<1000:
            raise ValueError(f"Missing subject in frame {i}")
        a=ImageChops.multiply(a.point(lambda v:0 if v<=25 else min(255,round((v-25)*255/227))),core.filter(ImageFilter.MaxFilter(5)))
        cell.putalpha(a)
        cell=cell.resize((round(cell.width*scale),round(cell.height*scale)),Image.Resampling.LANCZOS)
        # Keep common scale and horizontal cell center; preserve collapse height.
        frame=Image.new("RGBA",(384,384))
        frame.alpha_composite(cell,(round(192-cell.width/2),round(320-box[3]*scale)))
        bounds=frame.getchannel("A").getbbox()
        if not bounds or bounds[0]<=0 or bounds[2]>=384 or bounds[1]<=0 or bounds[3]>=384:
            raise ValueError(f"Clipped frame {i}: {bounds}")
        outputs[i//8].paste(frame,((i%4)*384,((i%8)//4)*384))
        print(i,bounds)
    for target,atlas in zip(targets,outputs):
        target.parent.mkdir(parents=True,exist_ok=True)
        aligned=root/".design"/(target.stem+"_aligned.png")
        atlas.save(aligned)
        convert(aligned,target)
        print(target,hashlib.sha256(target.read_bytes()).hexdigest())

if __name__=="__main__":
    main()
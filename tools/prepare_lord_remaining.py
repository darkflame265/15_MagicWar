"""Import remaining boss animation sheets from the downloaded ZIP or extracted directory."""
import argparse, hashlib, io, zipfile, sys
from pathlib import Path
from PIL import Image, ImageFilter, ImageChops
ROOT=Path(__file__).resolve().parents[1]
sys.path.insert(0,str(ROOT/"art"))
from convert_atlas_to_webp import convert
SPECS={"lord_utility_phase1":(5,4,17),"lord_utility_phase2":(5,4,17),"lord_patterns_phase1":(4,3,12),"lord_patterns_phase2":(4,3,12)}
def main():
    ap=argparse.ArgumentParser()
    ap.add_argument("source",type=Path)
    ap.add_argument("--dry-run",action="store_true")
    args=ap.parse_args()
    source=args.source
    prepared=[]
    for name,(cols,rows,count) in SPECS.items():
        target=ROOT/"art/units/bosses/animation"/(name+".webp")
        if target.exists():
            print(f"Preserving existing {target}")
            continue
        if source.is_dir():
            raw=(source/(name+".png")).read_bytes()
        else:
            with zipfile.ZipFile(source) as z:
                raw=z.read(name+".png")
        im=Image.open(io.BytesIO(raw)).convert("RGBA")
        w,h=im.size
        # Already aligned sheets in the ZIP must not be resized or alpha-cleaned again.
        if (w,h)==(cols*384,rows*384):
            for i in range(cols*rows):
                x,y=i%cols,i//cols
                a=im.crop((x*384,y*384,(x+1)*384,(y+1)*384)).getchannel("A")
                box=a.getbbox()
                if i<count:
                    if not box or box[0]<=0 or box[1]<=0 or box[2]>=384 or box[3]>=384 or a.point(lambda v:255 if v>=185 else 0).histogram()[255]<500:
                        raise ValueError(f"{name}: invalid aligned frame {i}: {box}")
                elif box:
                    raise ValueError(f"{name}: unused cell {i} is not empty")
            prepared.append((name,target,raw,im))
            print(f"Validated aligned {name}: {count} frames")
            continue
        if abs(w/h-cols/rows)>0.08:
            raise ValueError(f"{name}: unexpected aspect ratio {im.size}")
        atlas=Image.new("RGBA",(cols*384,rows*384))
        scale=306/(h/rows)
        for i in range(count):
            x,y=i%cols,i//cols
            cell=im.crop((x*w//cols,y*h//rows,(x+1)*w//cols,(y+1)*h//rows))
            a=cell.getchannel("A")
            core=a.point(lambda v:255 if v>=185 else 0)
            box=core.getbbox()
            if not box or core.histogram()[255]<500:
                raise ValueError(f"{name} missing frame {i}")
            clean=ImageChops.multiply(a.point(lambda v:0 if v<=25 else min(255,round((v-25)*255/227))),core.filter(ImageFilter.MaxFilter(5)))
            cell.putalpha(clean)
            cell=cell.resize((round(cell.width*scale),round(cell.height*scale)),Image.Resampling.LANCZOS)
            frame=Image.new("RGBA",(384,384))
            frame.alpha_composite(cell,(round(192-(box[0]+box[2])*scale/2),round(320-box[3]*scale)))
            bounds=frame.getchannel("A").getbbox()
            if not bounds or bounds[0]<=0 or bounds[1]<=0 or bounds[2]>=384 or bounds[3]>=384:
                raise ValueError(f"{name} clipped frame {i}: {bounds}")
            atlas.paste(frame,(x*384,y*384))
        prepared.append((name,target,raw,atlas))
    if args.dry_run:
        print(f'Validated {len(prepared)} new atlas files; no writes')
        return
    for name,target,raw,atlas in prepared:
        archive=ROOT/".design/ai_art/sources"
        archive.mkdir(parents=True,exist_ok=True)
        original=archive/(hashlib.sha256(raw).hexdigest()+".png")
        if not original.exists(): original.write_bytes(raw)
        aligned=ROOT/".design"/(name+"_aligned.png")
        atlas.save(aligned)
        target.parent.mkdir(parents=True,exist_ok=True)
        convert(aligned,target)
        print(target,hashlib.sha256(target.read_bytes()).hexdigest())
if __name__=="__main__":
    main()

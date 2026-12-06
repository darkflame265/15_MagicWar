"""Import eight authored aura grimoire sheets from one ZIP."""
import argparse, hashlib, io, zipfile
from pathlib import Path
from PIL import Image
ROOT=Path(__file__).resolve().parents[1]
NAMES=("aimed","convergence","ring","beam","sanctuary","blades","cross","walls")
def main():
    ap=argparse.ArgumentParser()
    ap.add_argument("source",type=Path)
    ap.add_argument("--dry-run",action="store_true")
    args=ap.parse_args()
    prepared=[]
    with zipfile.ZipFile(args.source) as z:
        for name in NAMES:
            stem="lord_grimoire_aura_"+name
            raw=z.read(stem+".png")
            im=Image.open(io.BytesIO(raw)).convert("RGBA")
            if im.size!=(1536,1152):
                raise ValueError(f"{stem}: expected aligned 1536x1152, got {im.size}")
            for i in range(12):
                x,y=i%4*384,i//4*384
                a=im.crop((x,y,x+384,y+384)).getchannel("A")
                b=a.getbbox()
                if not b or min(b[0],b[1],384-b[2],384-b[3])<2 or sum(a.histogram()[128:])<1000:
                    raise ValueError(f"{stem}: invalid or clipped frame {i}: {b}")
            dest=ROOT/"art/units/bosses/animation"/(stem+".webp")
            if dest.exists():
                if Image.open(dest).convert("RGBA").tobytes()!=im.tobytes():
                    raise FileExistsError(dest)
                print("Already imported",dest)
                continue
            prepared.append((dest,raw,im))
            print("Validated",stem)
    if args.dry_run:
        return
    archive=ROOT/".design/ai_art/sources"
    archive.mkdir(parents=True,exist_ok=True)
    for dest,raw,im in prepared:
        original=archive/(hashlib.sha256(raw).hexdigest()+".png")
        if not original.exists(): original.write_bytes(raw)
        temp=dest.with_suffix(".tmp.webp")
        im.save(temp,lossless=True,exact=True,method=6)
        if Image.open(temp).convert("RGBA").tobytes()!=im.tobytes():
            temp.unlink()
            raise ValueError("Lossless check failed")
        temp.rename(dest)
        print(dest, dest.stat().st_size)
if __name__=="__main__":
    main()

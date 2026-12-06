"""Validate and install a new 3-column x 4-row resident rear sprite sheet.

Only rear columns 3..5 of residents.webp are replaced. A dry run is the
default; --apply explicitly installs the reviewed candidate.
"""
import argparse
import hashlib
from pathlib import Path
from tempfile import TemporaryDirectory
from PIL import Image
from convert_atlas_to_webp import convert

ROOT = Path(__file__).resolve().parents[1]
ASSETS = ROOT / "art/units/civilians"
CELL = 192
SIZE = (10 * CELL, 4 * CELL)
CANONICAL = (1152, 1536)


def bounds(im):
    return im.getchannel("A").point(lambda a: 255 if a > 32 else 0).getbbox()


def normalize_source(im):
    im = im.convert("RGBA")
    w, h = im.size
    if w < 768 or h < 1024 or abs(w / h - .75) > .012:
        raise ValueError("Rear sheet must be at least 768x1024, aspect 3:4, 3 columns x 4 rows")
    if im.getchannel("A").getextrema()[0] > 16:
        raise ValueError("Rear sheet must have real transparent background")
    return im.resize(CANONICAL, Image.Resampling.LANCZOS) if im.size != CANONICAL else im


def build_rear_frames(source, reference):
    source = normalize_source(source)
    if reference.size != SIZE:
        raise ValueError("Unexpected resident atlas dimensions")
    result = {}
    for row in range(4):
        cells = [source.crop((c*384, row*384, (c+1)*384, (row+1)*384)) for c in range(3)]
        boxes = [bounds(im) for im in cells]
        if any(b is None for b in boxes):
            raise ValueError(f"Missing rear sprite in row {row+1}")
        for c,b in enumerate(boxes):
            x0,y0,x1,y1 = b
            if min(x0,y0,384-x1,384-y1) < 3:
                raise ValueError(f"Clipped or touching cell in row {row+1}, column {c+1}")
            if y1-y0 < 160 or not .25 <= (x1-x0)/(y1-y0) <= .88:
                raise ValueError(f"Incomplete or disproportionate rear sprite in row {row+1}, column {c+1}")
        front = reference.crop((0,row*CELL,CELL,(row+1)*CELL))
        f = bounds(front)
        target_height = f[3]-f[1]
        idle_height = boxes[0][3]-boxes[0][1]
        scale = target_height / idle_height
        if scale > 1:
            raise ValueError("Native rear artwork is too small")
        for c,(im,b) in enumerate(zip(cells,boxes)):
            height = b[3]-b[1]
            if not .88 <= height/idle_height <= 1.12:
                raise ValueError(f"Inconsistent rear walk height in row {row+1}, column {c+1}")
            if not .72 <= (b[2]-b[0])/(boxes[0][2]-boxes[0][0]) <= 1.30:
                raise ValueError(f"Inconsistent rear walk width in row {row+1}, column {c+1}")
            # One scale per person, rather than enlarging every remaining fragment.
            crop = im.crop(b)
            w,h = max(1,round(crop.width*scale)),max(1,round(crop.height*scale))
            if w > 172 or h > 166:
                raise ValueError("Rear sprite exceeds resident cell safe bounds")
            sprite = crop.resize((w,h), Image.Resampling.LANCZOS)
            # Same visual ground anchor as the existing front idle frame.
            y = f[3]-h
            if y < 0:
                raise ValueError("Rear sprite exceeds top of cell")
            q = Image.new("RGBA",(CELL,CELL))
            q.paste(sprite,((CELL-w)//2,y))
            result[row,c+3] = q
    return result


def compose(source, reference):
    out = reference.copy()
    for (r,c),im in build_rear_frames(source,reference).items():
        out.paste(im,(c*CELL,r*CELL))
    for r in range(4):
        for c in (0,1,2,6,7,8,9):
            box=(c*CELL,r*CELL,(c+1)*CELL,(r+1)*CELL)
            if out.crop(box).tobytes()!=reference.crop(box).tobytes():
                raise AssertionError("Non-rear frame changed")
    return out


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source",type=Path)
    parser.add_argument("--apply",action="store_true")
    args=parser.parse_args()
    with Image.open(args.source) as im:
        source=normalize_source(im)
    dest=ASSETS/"residents.webp"
    reference=Image.open(dest).convert("RGBA")
    result=compose(source,reference)
    preview=ROOT/".godot/life_art/residents_rear_candidate.png"
    preview.parent.mkdir(parents=True,exist_ok=True)
    result.save(preview)
    print("Validated 12 rear cells; preserved 28 other cells exactly:",preview)
    if not args.apply:
        return
    archive=ROOT/".design/ai_art/sources"
    archive.mkdir(parents=True,exist_ok=True)
    for path in (args.source,dest,ASSETS/"source/life_rears.png"):
        data=path.read_bytes()
        backup=archive/(hashlib.sha256(data).hexdigest()+path.suffix.lower())
        if not backup.exists():
            backup.write_bytes(data)
    # Stage both assets before replacing; the existing import metadata is untouched.
    with TemporaryDirectory(dir=ASSETS) as temp:
        temp=Path(temp)
        png=temp/"residents.png"
        webp=temp/"residents.webp"
        rear=temp/"life_rears.png"
        result.save(png)
        source.save(rear)
        convert(png,webp)
        rear.replace(ASSETS/"source/life_rears.png")
        webp.replace(dest)
    print("Installed rear source and lossless resident atlas. Existing .import UID retained.")


if __name__ == "__main__":
    main()

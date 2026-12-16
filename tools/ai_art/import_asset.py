"""Explicitly import a selected image into MagicWar; no automatic overwrites."""
import argparse
import hashlib
import json
import shutil
import sys
from pathlib import Path
from tempfile import TemporaryDirectory
from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "art"))
from convert_atlas_to_webp import convert

def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()

def import_asset(source, target, force=False, root=ROOT):
    source = Path(source).expanduser().resolve(strict=True)
    root = Path(root).resolve()
    art = (root / "art").resolve()
    dest = (root / target).resolve()
    if not dest.is_relative_to(art) or dest.suffix.lower() != ".webp":
        raise ValueError("Destination must be a WebP inside project art/")
    if dest.exists() and not force:
        raise FileExistsError(dest)
    if source == dest:
        raise ValueError("Source and destination must differ")
    with Image.open(source) as im:
        if getattr(im, "n_frames", 1) != 1:
            raise ValueError("Expected a single image")
        pixels = im.convert("RGBA")
    source_hash = digest(source)
    archive = root / ".design" / "ai_art" / "sources" / (source_hash + source.suffix.lower())
    archive.parent.mkdir(parents=True, exist_ok=True)
    if not archive.exists():
        shutil.copyfile(source, archive)
    if digest(archive) != source_hash:
        raise ValueError("Source archive hash mismatch")
    dest.parent.mkdir(parents=True, exist_ok=True)
    with TemporaryDirectory() as temp:
        png = Path(temp) / "source.png"
        pixels.save(png)
        convert(png, dest)
    print(json.dumps({"source":str(source),"source_sha256":source_hash,
                      "destination":str(dest),"webp_sha256":digest(dest),
                      "size":list(pixels.size)},ensure_ascii=True))

def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--inbox",type=Path,default=Path.home()/"Downloads"/"MagicWarInbox")
    sub = parser.add_subparsers(dest="action",required=True)
    sub.add_parser("list")
    cmd = sub.add_parser("import")
    cmd.add_argument("source",type=Path)
    cmd.add_argument("target")
    cmd.add_argument("--replace",action="store_true")
    cmd.add_argument("--review",required=True,type=Path,help="matching art_job approval.json")
    args = parser.parse_args()
    if args.action == "list":
        for p in sorted((p for p in args.inbox.iterdir() if p.is_file() and p.suffix.lower() in {".png", ".jpg", ".jpeg", ".webp", ".gif", ".avif", ".image"}) if args.inbox.is_dir() else [],key=lambda p:p.stat().st_mtime,reverse=True):
            print(p, p.stat().st_size)
    else:
        from art_job import verify_receipt
        verify_receipt(ROOT,args.review,args.source,args.target)
        import_asset(args.source,args.target,args.replace)

if __name__ == "__main__":
    main()

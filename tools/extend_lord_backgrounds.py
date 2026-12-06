"""Extend the narrow lord arena background edges without resampling the original."""
from pathlib import Path
from PIL import Image, ImageOps
import math

ROOT = Path(__file__).resolve().parents[1]
for name in (
    "art/environment/lord_gate/approach_road.webp",
    "art/environment/lord_hall/hall_floor.webp",
    "art/environment/lord_hall/hall_background.webp",
):
    src = ROOT / name
    im = Image.open(src).convert("RGB")
    w, h = im.size
    pad = math.ceil(w / 30)
    dst = src.with_name(src.stem + "_wide.webp")
    out = Image.new("RGB", (w + 2 * pad, h))
    out.paste(ImageOps.mirror(im.crop((0, 0, pad, h))), (0, 0))
    out.paste(im, (pad, 0))
    out.paste(ImageOps.mirror(im.crop((w-pad, 0, w, h))), (pad+w, 0))
    out.save(dst, format="WEBP", lossless=True, method=6)
    with Image.open(dst) as check:
        assert check.crop((pad, 0, pad+w, h)).convert("RGB").tobytes() == im.tobytes()

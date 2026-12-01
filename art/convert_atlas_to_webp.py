"""Write a lossless WebP atlas only after verifying a pixel-exact RGBA round trip."""

import argparse
from pathlib import Path
from tempfile import NamedTemporaryFile

from PIL import Image


def convert(source: Path, destination: Path) -> None:
    if source.suffix.lower() != ".png" or destination.suffix.lower() != ".webp":
        raise ValueError("Expected a PNG source and a WebP destination")

    with Image.open(source) as original:
        if original.format != "PNG" or original.n_frames != 1:
            raise ValueError("Expected a single-frame PNG atlas")
        pixels = original.convert("RGBA")

    with NamedTemporaryFile(dir=destination.parent, suffix=".webp", delete=False) as handle:
        staged = Path(handle.name)

    try:
        pixels.save(staged, format="WEBP", lossless=True, exact=True, method=6)
        with Image.open(staged) as decoded:
            if decoded.size != pixels.size or decoded.convert("RGBA").tobytes() != pixels.tobytes():
                raise ValueError("WebP round trip changed RGBA pixels")
        staged.replace(destination)
    finally:
        staged.unlink(missing_ok=True)

    print(f"{destination} | {pixels.width}x{pixels.height} | "
          f"{source.stat().st_size:,} -> {destination.stat().st_size:,} bytes | RGBA identical")


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source", type=Path)
    parser.add_argument("destination", type=Path)
    arguments = parser.parse_args()
    convert(arguments.source, arguments.destination)


if __name__ == "__main__":
    main()

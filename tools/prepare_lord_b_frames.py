"""Align the approved Lord Mage design B pose sheets into 384px runtime rows.

Each source is a 1536x1024 transparent sheet: two rows of four poses in
384x512 slots. All sheets use one uniform scale; feet keep their row-relative
height (airborne poses stay lifted) and the bottom-band centroid is centred.
Run from project root: python -B tools/prepare_lord_b_frames.py <src_dir> <out_dir>
"""
from pathlib import Path
import sys
import numpy as np
from PIL import Image

CELL = 384
GROUND = 320
SCALE = 0.70
SHEETS = {"lord_phase1": "p1_poses_01.png", "lord_phase2": "p2_poses_01.png",
          "lord_awakening": "awaken_01.png", "lord_death": "death_01.png"}


def slots(sheet: Image.Image):
    if sheet.size != (1536, 1024):
        raise ValueError(f"unexpected sheet size {sheet.size}")
    for i in range(8):
        x, y = (i % 4) * 384, (i // 4) * 512
        cell = sheet.crop((x, y, x + 384, y + 512))
        alpha = np.array(cell.getchannel("A"))
        solid = alpha > 40
        if solid[0].any() or solid[-1].any() or solid[:, 0].any() or solid[:, -1].any():
            raise ValueError(f"pose {i} touches its slot edge")
        rows = np.where(solid.any(axis=1))[0]
        if rows.size == 0:
            raise ValueError(f"empty pose {i}")
        yield i, cell, solid, int(rows[-1])


def align(path: Path) -> Image.Image:
    sheet = Image.open(path).convert("RGBA")
    poses = list(slots(sheet))
    ground = [max(b for i, _, _, b in poses if i // 4 == r) for r in (0, 1)]
    out = Image.new("RGBA", (CELL * 8, CELL))
    for i, cell, solid, bottom in poses:
        band = solid[max(0, bottom - 40):bottom + 1]
        xs = np.where(band)[1]
        anchor_x = float(xs.mean())
        lift = (ground[i // 4] - bottom) * SCALE
        scaled = cell.resize((round(384 * SCALE), round(512 * SCALE)), Image.Resampling.LANCZOS)
        ox = round(i * CELL + CELL / 2 - anchor_x * SCALE)
        oy = round(GROUND - lift - bottom * SCALE)
        frame = Image.new("RGBA", (CELL * 8, CELL))
        frame.alpha_composite(scaled, (ox, oy)) if ox >= 0 and oy >= 0 else frame.paste(scaled, (ox, oy), scaled)
        box = frame.crop((i * CELL, 0, (i + 1) * CELL, CELL))
        # Anything spilling outside the frame's own cell is a layout failure.
        total = np.array(frame.getchannel("A")).astype(np.int64).sum()
        inside = np.array(box.getchannel("A")).astype(np.int64).sum()
        if total != inside:
            raise ValueError(f"{path.name} pose {i} exceeds its 384px cell")
        out.alpha_composite(box, (i * CELL, 0))
    # Zero RGB under full transparency for lossless exact WebP round trips.
    data = np.array(out)
    data[data[:, :, 3] == 0] = 0
    return Image.fromarray(data, "RGBA")


def main() -> None:
    src, dst = Path(sys.argv[1]), Path(sys.argv[2])
    dst.mkdir(parents=True, exist_ok=True)
    for name, file in SHEETS.items():
        atlas = align(src / file)
        atlas.save(dst / f"{name}.png")
        print(name, atlas.size)


if __name__ == "__main__":
    main()

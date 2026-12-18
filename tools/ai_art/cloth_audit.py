"""Read-only cloth/animation diagnostics. Metrics never authorize art import."""
import argparse
import hashlib
import json
from pathlib import Path

import numpy as np
from PIL import Image
from scipy import ndimage as ndi


def load(path):
    with Image.open(path) as image:
        if image.size != (192, 192):
            raise ValueError(f"Expected aligned 192px sprite: {path}")
        return np.array(image.convert("RGBA"))


def digest(path):
    return hashlib.sha256(Path(path).read_bytes()).hexdigest()


def game_pixels(pixels, background):
    image = Image.new("RGBA", (192, 192), (*background, 255))
    image.alpha_composite(Image.fromarray(pixels))
    return np.asarray(image.convert("RGB").resize((54, 54), Image.Resampling.LANCZOS), dtype=np.int16)


def transition(a, b):
    # Ignore invisible RGB; assess two contrasting backgrounds at game scale.
    p = a.astype(np.int32)
    q = b.astype(np.int32)
    delta = np.any(p[:, :, :3] * p[:, :, 3:] != q[:, :, :3] * q[:, :, 3:], axis=2)
    delta |= a[:, :, 3] != b[:, :, 3]
    result = {"visible_changed_192": int(delta.sum())}
    for label, bg in (("dark", (32, 32, 32)), ("light", (220, 220, 220))):
        diff = np.abs(game_pixels(a, bg) - game_pixels(b, bg))
        result[label + "_changed_54"] = int((diff.max(axis=2) >= 8).sum())
        result[label + "_mean_abs_54"] = round(float(diff.mean()), 4)
    return result


def silhouette(a, b, editable):
    x = a[:, :, 3] >= 128
    y = b[:, :, 3] >= 128
    if not x.any() or not y.any():
        raise ValueError("Empty opaque silhouette")
    outside = ndi.distance_transform_edt(~x)
    added = y & ~x
    removed = x & ~y
    # Warm paint proxy, not a semantic gold/material detector.
    def warm(p, opaque):
        v = p.astype(np.int16)
        return int((opaque & editable & (v[:, :, 0] - v[:, :, 2] >= 28)).sum())
    return {
        "protected_rgba_changed": int((np.any(a != b, axis=2) & ~editable).sum()),
        "opaque_added": int(added.sum()),
        "opaque_removed": int(removed.sum()),
        "max_outward_px": round(float(outside[y].max()), 3),
        "added_beyond_5px": int((added & (outside > 5)).sum()),
        "editable_warm_pixels_delta": warm(b, y) - warm(a, x),
        **transition(a, b),
    }


def audit(jobs):
    if not jobs:
        raise ValueError("At least one job is required")
    first = Path(jobs[0])
    original = load(first / "direction.png")
    canonical_hash = digest(first / "direction.png")
    mask_hash = digest(first / "edit_mask.png")
    with Image.open(first / "edit_mask.png") as mask:
        if mask.size != (768, 768):
            raise ValueError("Expected canonical 768px mask")
        editable = np.asarray(mask.convert("L").resize((192, 192), Image.Resampling.NEAREST)) > 0
    records = []
    candidates = []
    for folder in map(Path, jobs):
        if digest(folder / "direction.png") != canonical_hash or digest(folder / "edit_mask.png") != mask_hash:
            raise ValueError(f"Mixed direction or mask: {folder}")
        path = folder / "aligned_candidate.png"
        candidate = load(path)
        candidate_hash = digest(path)
        review_path = folder / "local_visual_review.json"
        review = json.loads(review_path.read_text(encoding="utf-8")) if review_path.exists() else {}
        # Do not associate stale reviews with edited candidate pixels.
        state = "unreviewed"
        if review.get("aligned_sha256") == candidate_hash:
            if review.get("visual_approved") is True:
                state = "recorded_approved"
            elif review.get("visual_approved") is False:
                state = "recorded_rejected"
        records.append({"job": folder.name, "candidate_sha256": candidate_hash,
                        "historical_review": state, **silhouette(original, candidate, editable)})
        candidates.append(candidate)
    pairs = [{"from": records[i]["job"], "to": records[j]["job"],
              **transition(candidates[i], candidates[j])}
             for i in range(len(candidates)) for j in range(i+1, len(candidates))]
    return {"schema": 1, "diagnostic_only": True, "canonical_sha256": canonical_hash,
            "mask_sha256": mask_hash, "candidates": records, "pairwise": pairs}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("jobs", nargs="+", type=Path)
    parser.add_argument("--output", type=Path)
    args = parser.parse_args()
    result = json.dumps(audit(args.jobs), indent=2) + "\n"
    if args.output:
        with args.output.open("x", encoding="utf-8") as out:
            out.write(result)
    print(result, end="")


if __name__ == "__main__":
    main()

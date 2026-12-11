"""Conservative, read-only tracked art reference inventory. No asset deletion.

An unreferenced candidate is NOT proof of dead content: runtime path composition,
UIDs, native callbacks, external tools, and future authoring can still matter.
"""
from collections import Counter
import argparse
import json
from pathlib import Path
import re
import subprocess

ROOT = Path(__file__).resolve().parents[1]
ASSET_SUFFIXES = {".png", ".webp", ".jpg", ".jpeg", ".svg", ".wav", ".ogg", ".mp3", ".ttf", ".otf"}
TEXT_SUFFIXES = {".gd", ".tscn", ".tres", ".gdshader", ".gdshaderinc", ".cpp", ".hpp", ".h", ".json", ".godot", ".py", ".md"}
RUNTIME_ROOTS = {"battlefield", "combat", "player", "ui", "systems", "native"}
PATH_LITERAL = re.compile(r"""["']res://(art/[^"'\r\n]*)["']""")
UID_LITERAL = re.compile(r"uid://[a-z0-9]+")


def tracked(root):
    return [s for s in subprocess.check_output(["git", "ls-files", "-z"], cwd=root).decode("utf-8").split("\0") if s]


def classify(root, paths):
    assets = sorted(p for p in paths if p.startswith("art/") and Path(p).suffix.lower() in ASSET_SUFFIXES and (root/p).is_file())
    asset_set = set(assets)
    uids = {}
    for asset in assets:
        meta = root/(asset+".import")
        if meta.is_file():
            match = re.search(r'^uid="(uid://[a-z0-9]+)"', meta.read_text(encoding="utf-8-sig", errors="replace"), re.M)
            if match:
                uids.setdefault(match[1], []).append(asset)
    hits = {asset: {"runtime":set(), "dynamic":set(), "other":set()} for asset in assets}
    for name in paths:
        path = root/name
        if Path(name).suffix.lower() not in TEXT_SUFFIXES or not path.is_file():
            continue
        # Historical reports contain inventory dumps, not runtime dependencies.
        if name.startswith(("report/", ".design/", "performance_reports/", "build/")):
            continue
        runtime = name.split("/")[0] in RUNTIME_ROOTS or name == "project.godot" or name.startswith("tools/benchmarks/")
        source = path.read_text(encoding="utf-8-sig", errors="replace")
        exact = set(PATH_LITERAL.findall(source))
        direct = exact & asset_set
        for uid in UID_LITERAL.findall(source):
            direct.update(uids.get(uid, ()))
        for asset in direct:
            hits[asset]["runtime" if runtime else "other"].add(name)
        for prefix in exact - asset_set:
            if runtime and prefix.endswith("/"):
                for asset in assets:
                    if asset.startswith(prefix):
                        hits[asset]["dynamic"].add(name)
        # Non-res paths in baking scripts or documentation are evidence too,
        # but basename-only matches never establish runtime liveness.
        if not runtime:
            for asset in assets:
                if Path(asset).name in source:
                    hits[asset]["other"].add(name)
    rows = []
    for asset in assets:
        hit = hits[asset]
        state = "runtime_literal_or_uid" if hit["runtime"] else ("dynamic_prefix_review" if hit["dynamic"] else ("authoring_or_test_review" if hit["other"] else "no_static_evidence_review"))
        rows.append({"path":asset,"bytes":(root/asset).stat().st_size,"state":state,
                     **{k:sorted(v) for k,v in hit.items()}})
    return rows


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--json", type=Path, help="optional inventory output, no deletion")
    opts=parser.parse_args()
    rows=classify(ROOT,tracked(ROOT))
    counts=Counter(r["state"] for r in rows)
    sizes=Counter()
    for row in rows:
        sizes[row["state"]]+=row["bytes"]
    print(json.dumps({"counts":counts,"bytes":sizes,"largest_review_candidates":sorted((r for r in rows if r["state"]=="no_static_evidence_review"),key=lambda r:-r["bytes"])[:12]},indent=2))
    if opts.json:
        opts.json.write_text(json.dumps(rows,indent=2)+"\n",encoding="utf-8")


if __name__=="__main__":
    main()

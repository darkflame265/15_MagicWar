"""MagicWar local storage audit and reversible generated-output maintenance.

Default is read-only. Only explicit --prune-ignored-cache or --archive-known
changes files. Never delete artwork, Git history, live saves or source files.
"""
import argparse
import hashlib
from collections import defaultdict
import json
import os
from pathlib import Path
import re
import struct
import subprocess

ROOT = Path(__file__).resolve().parents[1]
SOURCE_ONLY = ("art/concepts", "art/units/civilians/source")
# Retained authoring/rollback assets, not the active district ground.
EXCLUDED_FILES = ("art/environment/village_a/village_ground.webp",
                  "art/environment/village_a/village_buildings_extra_source.png",
                  "art/units/troops/bake_miniature_atlas.gd")
EXCLUDED = ("performance_reports", "build", "report", "tests", ".design", "tools/benchmarks", *SOURCE_ONLY)
ARCHIVE_DIRS = (
    "build/engine6_final_20261211",  # known contaminated PCK
    "build/engine6_batch_20261211",
    "build/engine6_resident_20261211",
    "build/engine6_shared_20261211",
    "performance_reports/test_user_data",
)


def tracked_paths(root):
    return set(subprocess.check_output(["git", "ls-files", "-z"], cwd=root).decode("utf-8").split("\0"))


def inventory(root):
    result = defaultdict(lambda: {"bytes": 0, "files": 0})
    for directory, dirs, files in os.walk(root, followlinks=False):
        for name in files:
            path = Path(directory, name)
            relative = path.relative_to(root)
            group = relative.parts[0] if len(relative.parts) > 1 else "(root)"
            result[group]["bytes"] += path.stat().st_size
            result[group]["files"] += 1
    return dict(result)


def pck_entries(path):
    # Godot 4.7 PCK format v4, unencrypted directory, external PCK only.
    length = path.stat().st_size
    with path.open("rb") as stream:
        header = stream.read(40)
        magic, version, major, minor, patch, flags, base, directory = struct.unpack("<4sIIIIIQQ", header)
        if magic != b"GDPC" or version != 4 or flags != 2 or not 40 <= directory < length:
            raise ValueError("unsupported PCK header")
        stream.seek(directory)
        count, = struct.unpack("<I", stream.read(4))
        if count > 1000000:
            raise ValueError("invalid directory count")
        rows = []
        for _ in range(count):
            size, = struct.unpack("<I", stream.read(4))
            if not 1 <= size <= 65536:
                raise ValueError("invalid PCK path length")
            name = stream.read(size).rstrip(b"\0").decode("utf-8")
            offset, payload, digest, entry_flags = struct.unpack("<QQ16sI", stream.read(36))
            if base + offset + payload > directory:
                raise ValueError("invalid PCK data range")
            rows.append({"name": name.removeprefix("res://"), "bytes": payload})
        return rows


def excluded_path(name):
    return (any(name == p or name.startswith(p + "/") for p in EXCLUDED)
            or any(name in (p, p + ".import", p + ".uid", p + ".remap")
                   or (p.endswith(".gd") and name == p[:-3] + ".gdc")
                   for p in EXCLUDED_FILES))


def pack_summary(path, root=ROOT):
    rows = pck_entries(path)
    # Direct forbidden paths, plus imported files mapped from forbidden
    # .import entries, including stale diagnostics with hashed names.
    excluded = [row for row in rows if excluded_path(row["name"])]
    excluded_names = set()
    for row in excluded:
        name = row["name"]
        if name.endswith(".import"):
            source = name.removesuffix(".import")
            if source not in EXCLUDED_FILES:
                excluded_names.add(Path(source).name)
    # PCK imports use basename + a 32-digit hash; for direct excluded
    # source paths, count any corresponding imported blobs too.
    imported = [row for row in rows if row["name"].startswith(".godot/imported/")
                and re.sub(r"-[0-9a-f]{32}\.(ctex|sample|md5)$", "", Path(row["name"]).name) in excluded_names]
    exact_imports = set()
    for source in EXCLUDED_FILES:
        meta = root / (source + ".import")
        if meta.is_file():
            exact_imports.update(re.findall(r'res://(\.godot/imported/[^"\s]+)', meta.read_text(encoding="utf-8-sig", errors="replace")))
    excluded += imported
    excluded += [row for row in rows if row["name"] in exact_imports and row not in excluded]
    return {"path": str(path), "bytes": path.stat().st_size, "entries": len(rows),
            "excluded_entries": len(excluded), "excluded_bytes": sum(r["bytes"] for r in excluded),
            "excluded_examples": [r["name"] for r in excluded[:10]]}


def cache_candidates(root):
    safe, protected = set(), set()
    cache = root / ".godot/imported"
    for folder, dirs, files in os.walk(root, followlinks=False):
        dirs[:] = [d for d in dirs if d not in {".godot", ".git"}]
        for name in files:
            if not name.endswith(".import"):
                continue
            path = Path(folder, name)
            rel = path.relative_to(root).as_posix()
            names = re.findall(r'res://\.godot/imported/([^"\s/]+)', path.read_text(encoding="utf-8-sig", errors="replace"))
            ignored = any(rel.startswith(p + "/") and (root / p / ".gdignore").is_file()
                          for p in ("performance_reports", *SOURCE_ONLY))
            bucket = safe if ignored else protected
            for name in names:
                if name.endswith((".ctex", ".sample")):
                    bucket.add(name)
                    bucket.add(Path(name).stem + ".md5")
    return [cache / name for name in sorted(safe - protected)
            if (cache / name).is_file() and not (cache / name).is_symlink()]


def retention_plan(root, tracked):
    """Only reproducible caches inside completed isolated runs.
    Keep screenshots, JSON/logs, DLLs, copied source and live project caches.
    """
    root = root.resolve()
    reports = root / "performance_reports"
    choices = []
    workbench = reports / "ai_workbench"
    if workbench.is_dir():
        for run in sorted(workbench.iterdir()):
            if not run.is_dir() or not (run / "result.json").is_file() or not (run / "manifest.json").is_file():
                continue
            try:
                manifest = json.loads((run / "manifest.json").read_text(encoding="utf-8"))
                result = json.loads((run / "result.json").read_text(encoding="utf-8"))
            except (OSError, ValueError):
                continue
            if result.get("command") == "compare-builds":
                projects = [manifest.get("isolated_project")]
            elif result.get("command") == "dense-revisions":
                projects = [x.get("project") for x in manifest.get("runs", [])]
            else:
                continue
            for name in projects:
                if not isinstance(name, str):
                    continue
                project = root / name
                if project.parent != run or not (project / "project.godot").is_file():
                    continue
                choices.append((project / ".godot/imported", {".ctex", ".sample", ".md5"}, "isolated_import"))
    data = reports / "test_user_data"
    if data.is_dir():
        for folder in sorted(data.glob("godot_*")):
            choices.append((folder / "Godot/app_userdata/15_MagicWar/shader_cache", {".cache"}, "isolated_shader"))
    rows = []
    for path, extensions, kind in choices:
        rel = path.relative_to(root).as_posix()
        if not path.is_dir() or path.resolve() != path or any(t == rel or t.startswith(rel + "/") for t in tracked):
            continue
        if any(x.is_symlink() or x.is_junction() for x in [path, *path.parents] if x != root):
            continue
        files = sorted(path.rglob("*"))
        if any(x.is_symlink() or x.is_junction() or (x.is_file() and x.suffix not in extensions) for x in files):
            continue
        h = hashlib.sha256()
        count = size = 0
        for x in files:
            if x.is_file():
                st = x.stat()
                h.update(json.dumps([x.relative_to(path).as_posix(), st.st_size, st.st_mtime_ns], separators=(",", ":")).encode())
                count += 1
                size += st.st_size
        if count:
            rows.append({"source": rel, "kind": kind, "files": count, "bytes": size, "inventory_sha256": h.hexdigest()})
    rows.sort(key=lambda r: r["source"])
    return {"schema": 1, "project": str(root), "entries": rows,
            "files": sum(r["files"] for r in rows), "bytes": sum(r["bytes"] for r in rows),
            "protected": ["all tracked files", "live project .godot", "all JSON/logs/screenshots",
                          "runtime source and DLL copies", "saves and historical evidence"]}


def archive_reviewed_retention(root, destination, tracked, reviewed):
    current = retention_plan(root, tracked)
    if current != reviewed or not current["entries"]:
        raise ValueError("retention inventory changed or empty; regenerate and review")
    return archive_generated(root, destination, tracked, [r["source"] for r in current["entries"]])


def archive_generated(root, destination, tracked, paths=ARCHIVE_DIRS):
    destination = destination.resolve()
    if destination == root or destination.is_relative_to(root) or destination.exists():
        raise ValueError("archive must be a new directory outside the project")
    candidates = []
    for rel in paths:
        path = root / rel
        if not path.exists():
            continue
        if path.is_symlink() or any(t == rel or t.startswith(rel + "/") for t in tracked):
            raise ValueError("refusing tracked or linked archive path: " + rel)
        if not path.resolve().is_relative_to(root):
            raise ValueError("archive source outside project")
        candidates.append((rel, sum(p.stat().st_size for p in path.rglob("*") if p.is_file())))
    destination.mkdir(parents=True)
    manifest = destination / "restore_manifest.json"
    records = [{"source": rel, "bytes": n, "moved": False} for rel, n in candidates]
    def save():
        manifest.write_text(json.dumps({"project": str(root), "entries": records}, indent=2), encoding="utf-8")
    save()
    for record in records:
        source = root / record["source"]
        target = destination / record["source"]
        target.parent.mkdir(parents=True, exist_ok=True)
        # Same-volume rename, never recursively delete or overwrite.
        source.rename(target)
        record["moved"] = True
        save()
    return records


def ensure_idle():
    from run_quiet import play_mode
    if play_mode():
        raise ValueError("concurrent play: storage maintenance prohibited")
    if os.name == "nt":
        result = subprocess.check_output(["tasklist", "/FO", "CSV", "/NH"], text=True, errors="replace")
        if re.search(r'"(?:Godot[^"]*|MagicWar[^"]*)\.exe"', result, re.I):
            raise ValueError("close Godot/MagicWar before cache or output maintenance")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--prune-ignored-cache", action="store_true")
    parser.add_argument("--archive-known", type=Path)
    parser.add_argument("--check-pack", type=Path)
    parser.add_argument("--retention-plan", type=Path, help="write reviewed cache-only inventory (no moves)")
    parser.add_argument("--archive-reviewed-plan", type=Path, help="apply unchanged cache inventory; requires --destination")
    parser.add_argument("--destination", type=Path, help="new same-volume archive outside project")
    opt = parser.parse_args()
    if bool(opt.archive_reviewed_plan) != bool(opt.destination):
        parser.error("--archive-reviewed-plan and --destination must be used together")
    if opt.archive_reviewed_plan and (opt.archive_known or opt.prune_ignored_cache or opt.retention_plan):
        parser.error("reviewed archive must run separately")
    tracked = tracked_paths(ROOT)
    if opt.retention_plan:
        plan = retention_plan(ROOT, tracked)
        with opt.retention_plan.open("x", encoding="utf-8") as f:
            json.dump(plan, f, indent=2)
        print(json.dumps({"plan": str(opt.retention_plan), "directories": len(plan["entries"]), "files": plan["files"], "bytes": plan["bytes"]}))
        return 0
    if opt.archive_reviewed_plan:
        ensure_idle()
        reviewed = json.loads(opt.archive_reviewed_plan.read_text(encoding="utf-8"))
        print("ARCHIVED", json.dumps(archive_reviewed_retention(ROOT, opt.destination, tracked, reviewed), indent=2))
        return 0
    before = inventory(ROOT)
    candidates = cache_candidates(ROOT)
    total = sum(p.stat().st_size for p in candidates)
    print(json.dumps({"before": before, "ignored_cache_bytes": total,
                      "ignored_cache_files": len(candidates)}, indent=2))
    if opt.check_pack:
        summary = pack_summary(opt.check_pack.resolve())
        print(json.dumps(summary, indent=2))
        if summary["excluded_entries"]:
            return 1
    if opt.prune_ignored_cache or opt.archive_known:
        ensure_idle()
    if opt.prune_ignored_cache:
        for path in candidates:
            if path.relative_to(ROOT).as_posix() in tracked:
                raise ValueError("tracked cache candidate")
        for path in candidates:
            path.unlink()
        print("PRUNED", total, "bytes of regenerable excluded image/audio import cache")
    if opt.archive_known:
        print("ARCHIVED", json.dumps(archive_generated(ROOT, opt.archive_known, tracked), indent=2))
    if opt.prune_ignored_cache or opt.archive_known:
        print("AFTER", json.dumps(inventory(ROOT), indent=2))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())

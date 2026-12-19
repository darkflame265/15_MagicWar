"""Read-only conservative Godot resource dependency closure, not dead-code proof."""
import argparse
from collections import Counter, defaultdict, deque
import json
from fnmatch import fnmatchcase
from pathlib import Path
import re

from audit_runtime_assets import tracked

ROOT = Path(__file__).resolve().parents[1]
CODE = {".gd", ".tscn", ".tres", ".gdshader", ".gdshaderinc", ".gdextension", ".godot", ".json"}
RESOURCE = CODE | {".webp", ".png", ".svg", ".wav", ".ogg", ".mp3", ".jpg", ".jpeg", ".ttf", ".otf", ".dll"}
IGNORED = ("report/", "performance_reports/", "build/", ".design/")
PATH = re.compile(r"res://([^\s\x22\x27<>]+)")
UID = re.compile(r"uid://[a-z0-9]+")
CLASS = re.compile(r"^\s*class_name\s+([A-Za-z_]\w*)", re.M)
TOKEN = re.compile(r"[A-Za-z_]\w*")


def closure(edges, roots):
    parents = {p: None for p in roots}
    queue = deque(sorted(roots))
    while queue:
        parent = queue.popleft()
        for child in sorted(edges[parent]):
            if child not in parents:
                parents[child] = parent
                queue.append(child)
    return parents


def inventory(root, paths):
    files = {p for p in paths if Path(p).suffix.lower() in RESOURCE
             and not p.startswith(IGNORED) and (root / p).is_file()}
    sources = {p: (root / p).read_text(encoding="utf-8-sig", errors="replace")
               for p in files if Path(p).suffix.lower() in CODE}
    classes, uids = defaultdict(set), defaultdict(set)
    for name in files:
        if name.endswith(".gd"):
            for cls in CLASS.findall(sources[name]):
                classes[cls].add(name)
        for suffix in (".uid", ".import"):
            meta = root / (name + suffix)
            if meta.is_file():
                # Only the resource UID, not dependency/imported path metadata.
                value = meta.read_text(encoding="utf-8-sig", errors="replace")
                match = (UID.fullmatch(value.strip()) if suffix == ".uid" else
                         re.search(r'^uid="(uid://[a-z0-9]+)"', value, re.M))
                if match:
                    uids[match[0] if suffix == ".uid" else match[1]].add(name)
        if name.endswith((".tscn", ".tres")):
            header = sources[name].splitlines()[0] if sources[name] else ""
            match = UID.search(header)
            if match:
                uids[match[0]].add(name)
    edges = defaultdict(set)
    missing = defaultdict(set)
    prefixes = defaultdict(set)
    for name, source in sources.items():
        for ref in PATH.findall(source):
            if ref in files:
                edges[name].add(ref)
            elif ref.endswith("/"):
                matches = {p for p in files if p.startswith(ref)}
                edges[name].update(matches)
                prefixes[name].add(ref)
            else:
                missing[name].add(ref)
        for uid in UID.findall(source):
            edges[name].update(uids.get(uid, ()))
        # Conservative lexical matching includes comments and strings; false
        # positives intentionally prevent unsafe removal.
        for token in set(TOKEN.findall(source)) & classes.keys():
            edges[name].update(classes[token])
        edges[name].discard(name)
    roots = {"project.godot"} & files
    roots.update(p for p in files if p.endswith(".gdextension"))
    runtime = closure(edges, roots)
    test = closure(edges, {p for p in sources if p.startswith("tests/")})
    dev = closure(edges, {p for p in sources if p.startswith(("tools/", "addons/magicwar/")) or
                          p.startswith("art/") and p.endswith(".gd")})
    rows = []
    for name in sorted(files):
        state = ("project_static_closure" if name in runtime else
                 "test_or_tool_closure" if name in test or name in dev else
                 "unresolved_review")
        chain = []
        if name in runtime:
            node = name
            while node is not None:
                chain.append(node)
                node = runtime[node]
            chain.reverse()
        rows.append({"path":name,"state":state,"bytes":(root/name).stat().st_size,
                     "runtime_chain":chain,"references":sorted(edges[name])})
    return {"roots":sorted(roots),"rows":rows,
            "literal_unresolved":{k:sorted(v) for k,v in sorted(missing.items())},
            "dynamic_prefixes":{k:sorted(v) for k,v in sorted(prefixes.items())}}


def export_conflicts(data, preset):
    # Current Windows preset uses one comma-separated exclude_filter.
    # Fail closed for ambiguous/missing config; do not silently accept.
    matches = re.findall(r'^exclude_filter="([^"]*)"', preset, re.M)
    if len(matches) != 1:
        raise ValueError("expected one export exclude_filter")
    patterns = [part.strip() for part in matches[0].split(",") if part.strip()]
    return sorted(r["path"] for r in data["rows"]
                  if r["state"] == "project_static_closure"
                  and any(fnmatchcase(r["path"], pattern) for pattern in patterns))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--json", type=Path)
    parser.add_argument("--check-export", action="store_true", help="fail if a project-closure resource matches the Windows exclude filter")
    args = parser.parse_args()
    data = inventory(ROOT, tracked(ROOT))
    rows = data["rows"]
    conflicts = export_conflicts(data, (ROOT/"export_presets.cfg").read_text(encoding="utf-8-sig")) if args.check_export else []
    counts = Counter(r["state"] for r in rows)
    print(json.dumps({"counts":counts, "export_conflicts":conflicts,
        "script_counts":Counter(r["state"] for r in rows if r["path"].endswith(".gd")),
        "unresolved_scripts":[r["path"] for r in rows if r["state"]=="unresolved_review" and r["path"].endswith(".gd")],
        "runtime_benchmark_refs":[r["path"] for r in rows if r["state"]=="project_static_closure" and r["path"].startswith("tools/benchmarks/")],
        "runtime_bake_ref":any(r["state"]=="project_static_closure" and r["path"].endswith("/bake_miniature_atlas.gd") for r in rows)},indent=2))
    if args.json:
        args.json.write_text(json.dumps(data,indent=2)+"\n",encoding="utf-8")
    return int(bool(conflicts))


if __name__ == "__main__":
    raise SystemExit(main())

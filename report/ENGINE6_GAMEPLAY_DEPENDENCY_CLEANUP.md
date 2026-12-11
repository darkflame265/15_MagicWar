# Engine 6 dependency cleanup during gameplay
Base 697cca4, 2026-12-11. Explicit gameplay mode remains active. No GPU/GUI, FPS or memory benchmarks, export, native compile, large suites or cache deletion.

## Applied
- Relocate the unchanged legacy profile catalog from tools/benchmarks to battlefield/diagnostics, preserving its existing local UID and updating arena, development menu and golden fixture references. Legacy modes remain intact; their shared code and fallbacks must not be removed on the basis of filenames.
- Keep standalone legion rendering benchmark scene/script/shader and miniature-atlas baking script in source, exclude them from future Windows exports. Exact bake script exclusion also checked for compiled GDScript/remap/UID by PCK audit. No new PCK made, no actual reduction measured.
- Add tools/audit_resource_dependencies.py: tracked resource graph from project.godot and GDExtension roots, literal paths, global class names, resource UIDs, directory prefixes, separate test/tool roots. Reports predecessor chain for project-reachable resources, unresolved literals and dynamic prefixes. Conservative lexical matching includes comments/strings and diagnostic paths; not evidence that a resource executes in normal gameplay, nor proof of dead assets. Dynamic composition, external tools, native behavior, untracked files, and engine-internal loads can escape it.
- --check-export rejects project-reachable resources matched by the current Windows exclusion filter. Integrated preflight before fresh rendered gate (not when reviewing historical evidence).

## Static snapshot
469 tracked resources: 287 project static closure, 148 test/tool closure only, 34 unresolved review. Among 272 GDScripts: 129 project closure, 143 test/tool closure, zero unresolved. No runtime path to remaining tools/benchmarks or miniature atlas baker in the static graph. Zero static export conflicts. Catalog chain: project.godot -> battlefield/arena.tscn -> battlefield/arena.gd -> battlefield/diagnostics/legacy_profile_catalog.gd.
- 34 unresolved resources include already excluded source art, retired hall/gate candidates, base camp assets, camp_scenery.tscn, root arena.tscn, and native build metadata. Do not delete these; graph is not a complete usage proof. Preserve fallback scenes and exact masks. Existing asset inventory additionally covers authoring script basename evidence.
- Only unresolved literal from project closure is performance_reports, a diagnostic output directory, not a missing resource.

## Verification
Legacy catalog golden 124/124; forest slice/project-context load 182/182; Python PCK/storage six tests, dependency graph fixture one test, static export check zero conflicts. No packaged execution or full route. Actual next export must pass PCK inspection and packaged smoke including diagnostic modes as applicable. Historical report references to old catalog location retained as evidence.

## Next
Continue incremental separation of diagnostic arena setup from normal campaign, with golden parity tests; keep native/legacy shared paths until explicit reachability and regression evidence. Inspect remaining art candidates against dynamic and authoring use before any further export exclusion. All pending shield, forest and village rendered experiments, stage lifetime checks, all-map 800 FPS gate and package validation remain deferred until user says gameplay ended.

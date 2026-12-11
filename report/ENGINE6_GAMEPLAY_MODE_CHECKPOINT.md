# Engine 6 concurrent gameplay checkpoint
Base abe9c1f, 2026-12-11. User explicitly requested DBD concurrent gameplay mode until they say gameplay has ended. No GUI, FPS/CPU/GPU/VRAM benchmark, export, native compile, stress suite, cache deletion, or bulk image conversion executed in this pass. Only source inspection, text inventory, and two serial below-normal-priority headless functional tests with isolated APPDATA; shared-machine impact cannot be guaranteed zero.

## Applied stage ownership
- VillageEntrance: replace permanent class preloads for entrance ground, structures, stable, roadside stall and replacement props with stage-owned texture refs. Retain the original texture paths, source sizes, draw order and exact mask shapes. Replacement table now stores paths and cell size, with stage-local texture/pixel/shape maps; static mask resources release after conversion. Existing shared VillageA prop/straw preloads intentionally remain; those shared files may still be cached elsewhere.
- LordGate: approach ground/gatehouse/oak leaf/footpath and the three scenery assets are loaded only on approach. Courtyard owns low wall and existing layered background; the intact fallback background loads at setup only if layered atlas loading fails. Hall loads its existing corridor, not approach assets. DoorLeaf receives the same stage-owned oak texture, preserves UV and geometry. Masks convert at setup; no persistent texture refs.
- New tests/engine6_stage_art_ownership_test.gd: direct lightweight stage fixture, checks cold cache, live refs, mask release, repeat entry and release, exact resource/index/geometry invariants. 81/81. Existing background_obstacles_test 26 PASS lines, zero failures, direct stage cases only (no --dev-maps full route). No rendered pixel or transition timing assertion. Shared old resources and unrelated local edits preserved.

## Existing performance evidence analysis (not new measurements)
From report/engine6_evidence/engine6_resource_lifecycle_gate.json, per display frame:
| Scope | Boss 1 ms | Boss 2 ms |
|---|---:|---:|
| Render server CPU | 0.83619 | 0.73878 |
| Render server GPU | 0.53415 | 0.52876 |
| Process CPU | 0.19210 | 0.16178 |
| Physics total | 0.11691 | 0.11825 |
| Native present | 0.05783 | 0.03264 |
| Lord visual sync | 0.04657 | 0.04501 |
| Lord shield CPU | 0.01986 | 0.03113 |
Scopes overlap; do not add. Target mean 1.25 ms; prior measured means 1.62295/1.54426 ms, need ~0.373/0.294 ms savings. Render-server submission remains primary; optimizing shield CPU alone cannot plausibly close the gap. Avoid repeating rejected ground crop, uniform-field and small-roster batch experiments. Forest split draw 0.23937 ms; village prop prepare 0.13534, actor prepare 0.11506 ms. Next matched boss test should replay identical physics tick, seed, boss phase, shot trace, player HP and interpolation/visual clock across render modes; report per-scope, draw calls, P99 and pixels; avoid using different peak bullet counts as evidence of speedup.

## Static dependency inventory
tools/audit_runtime_assets.py reads tracked source and metadata, exact res://art literal/UID references, literal directory prefixes, authoring/test evidence; ignores historic report dumps. 169 assets: 127 direct/UID (64.05 MiB), 15 dynamic prefix (21.75 MiB), 11 authoring/test (19.52 MiB), 16 no static evidence (12.69 MiB). Categories are conservative review labels, not proof of liveness or dead code. Dynamic composition, external authoring and native paths can evade scan. No asset deleted or excluded this pass. Largest review candidates include prior hall background, old approach ground, old courtyard, guard post and portcullis art. Check actual dependency closure and PCK smoke after game ends. Python fixture passes.

## Deferred until explicit user gameplay-ended message
1. All-map rendered FPS and actual RAM/VRAM/transition-tail measurement; verify new stage release in actual arena transitions and pixel parity, then matched boss render-server optimization.
2. Full route and larger regression suites; export/PCK verification of newly dynamic asset references (all_resources currently keeps them). No PCK generated this pass.
3. Continue source-only atlas and legacy dependency analysis; no destructive source cleanup without proof. No new story map/role. Current 800 FPS gate remains unmet, previous six comparison issues remain open.

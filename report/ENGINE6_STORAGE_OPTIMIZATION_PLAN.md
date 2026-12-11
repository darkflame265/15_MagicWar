# Engine 6 project storage, asset and refactoring audit
Base 5325b38; 2026-12-11. Logical file bytes, not NTFS allocated clusters. Source and unrelated local edits preserved.

## Storage findings and applied cleanup
Initial 8.274 GiB; at final measurement 2.706 GiB (67.30% smaller, before this report/commit). Reports 3871.50 MiB, builds 2763.28 MiB, Godot cache 1331.45 MiB (94% combined). Art 118.27 MiB; 137 WebP 112.92 MiB, 19 PNG 3.55 MiB (mostly source-only art and exact collision masks), 11 WAV 1.54 MiB. No mass image conversion, art deletion, save changes or history rewrite.
- Removed 748 regenerable imported-cache files (1111522652 bytes = 1.035 GiB) whose source metadata belonged to ignored reports or source-only directories, excluding any shared live import reference. No full .godot deletion. Old editor caches/generated source art preserved.
- Moved 4.660 GiB of obsolete checkpoints and historical test_user_data to C:/15_MagicWar_archive/storage_20261211, same volume. This reduces project folder, not physical disk consumption. Restore_manifest.json lists original locations. Existing raw evidence paths from previous logs now map to the archive. No overwrite or permanent deletion of these files. Retained root build and clean engine6_release_20261211. Do not distribute archived engine6_final_20261211 contaminated PCK.
- .gdignore and explicit export exclusions for art/concepts and art/units/civilians/source. Original PNGs kept for baking tools; runtime direct-reference search found none in these directories. Keep collision PNGs intact. Existing report/build exclusions retained.
- Re-exported Windows PCK only (not EXE) at build/storage_audit_20261211/MagicWar.pck. Old clean 136829188 -> 134426636 bytes (1.76% smaller); 629 entries and zero direct excluded entries or corresponding imported blobs detected. Historical contaminated 1681904308 bytes, excluded paths and matched imported entries 1354. PCK parser restricted to unencrypted external v4; orphan imported blobs with no mapped excluded path are not guaranteed detected. No packaged runtime smoke or manual play performed.
- tools/audit_project_storage.py is read-only by default, supports explicit prune/known-output archival, checks idle Godot/MagicWar, protects tracked paths, stores restoration manifest, and checks PCK contents. Four Python tests pass. No automatic deletion of old evidence.

## Runtime work
Village retained depth owner uses exact view-keyed visibility mask in existing native scenery_candidate_batch. Offscreen props avoid candidate scanning; same culling mask reused for display, invalidated on stage clear/view change. Existing test 9324/9324. Matched 180-tick alternating draw-loop, 640 measured frames/mode, identical checksum and clock. Village 696.96 -> 706.90 FPS, P99 3.160 -> 2.545 ms; sampled view had no offscreen props, so direct gain of culling not measured, only reuse. Keep exact path. Boss native body batch at current small roster rejected: phase1 338.54 -> 328.75, phase2 425.28 -> 414.95 FPS. No force-enable or threshold change. Both paired cases are not realtime FPS; no new all-map result. Campaign 503/503, boss projectile 123/123. No native rebuild.

## Unified priorities
1. P0 keep existing boss 800 FPS / matched active workload target; investigate renderer submission, shield effect commands, projectile buffers, native snapshot bridge. Preserve combat and art. Small roster batch not beneficial in this fixture.
2. P0 keep output/cache boundaries and PCK audit on each release; archive reproducible old runs after preserving evidence. Avoid deleting .git or design originals. Target active project under 3 GiB excluding intentional new assets, subject to actual content, archive is not freed disk.
3. P1 village actor/prop prep, forest depth common owner for general troops, cross-map FPS comparison; exact spatial and retained algorithms. Target existing per-map 800 FPS with comparable workload, not artificial caps.
4. P1 memory/asset audit: record stage-entry and repeated-route RAM/VRAM peaks, resource lifetimes, duplicate atlases, texture readback masks. Largest raw RGBA estimates giant skeleton 2560x3840 37.50 MiB, village floor 3840x2160 31.64 MiB (mipmaps extra), shared atlas 2048x2056 16.06 MiB; collision masks can be large decoded despite tiny disk bytes. Test BC/S3TC import on opaque backgrounds only, inspect pixel quality and GPU compatibility, keep CPU collision/alpha source exact. Do not mass shrink or disable mipmaps. Lazy load map-specific textures, release unused resources after transition; do not blindly remove preloads.
5. P1 asset policy: lossless WebP or PNG for alpha-sensitive art; evaluate lossless conversion only if smaller and exact pixels, preserve filenames/UID migration and reference tests; ordinary PNG total small. WAV only 1.54 MiB; no indiscriminate audio conversion. Long music Ogg only if measured gain, playback parity.
6. P2 dependency inventory of load/preload, scene ext_resource, dynamic paths, UID, native binding and art baking. Classify runtime, dev/test, source-only, obsolete candidate. Separate benchmark/tool resources only after runtime dependency closure (legacy_profile_catalog is imported by runtime). Do not delete based on grep alone.
7. P2 incremental refactoring: arena.gd 6332 lines, battalion_battle.gd 2757, village_a.gd 1491, native host 728, bullet simulation 1252. Split ownership into stage lifecycle, native adapter, render packets, HUD/input, effects; small PRs with parity checks. Retire legacy engine only after explicit functional/rendered/packaged coverage; retain specialists and fallbacks until equivalent. Code disk benefit small; maintenance/CPU benefits depend on actual execution.
8. P2 generic map/role/object registry and new-content fixture; automated FPS + memory + PCK regression gate. No new story content until approved milestone; new test map separate from campaign.
9. P3 full all-map normal and stress, packaged runtime startup/play, resource lifecycle and visual/audio regressions; approve story expansion. No claim 800 FPS, no destructive cleanup, no 100% dead-code proof.


## Stage-owned resource update
See ENGINE6_RESOURCE_LIFECYCLE.md. P1 memory ownership first slice applied: four village art textures stage-owned, three collision masks released after geometry; 75.33 MiB boss texture delta. PCK exact source-only exclusions reduced to 114.29 MiB. Continue other stage atlases and transition latency, dependency inventory, verified legacy cleanup. Boss FPS priority unchanged.


## Gameplay-mode resource ownership and dependency update
See ENGINE6_GAMEPLAY_MODE_CHECKPOINT.md and engine6_evidence/engine6_asset_reference_inventory.json. Stage art ownership extended to entrance/approach/courtyard/hall; actual memory and rendered transition measurements deferred. Static asset reference inventory tool added. No original art removed; full PCK verification and dependency closure remain pending.


## Gameplay-mode dependency cleanup
See ENGINE6_GAMEPLAY_DEPENDENCY_CLEANUP.md. Runtime legacy catalog moved to battlefield/diagnostics, standalone benchmarks and bake script excluded from future export. New static dependency graph and export conflict preflight; actual PCK/route verification deferred. No source deletion.


## Post-game validation checkpoint
Post-game stage ownership: three shared village prop textures and three masks now map-owned/transient. 31-path rendered lifecycle 11 setups; boss 203.35 MiB cumulative texture monitor reduction vs pinned control; new PCK 119832236 bytes, 620 entries, zero excluded, 33 required paths present. See ENGINE6_POST_GAME_VALIDATION.md; no global leak-free claim or bulk cleanup.


Resident atlas now held only across adjacent civilian stages, released on new session/noncivilian entry. Same-state gate 64 MiB renderer allocation reduction; 48 MiB raw atlas, rebuild 42.573 ms. Repeated visit texture spans reduced by ~64 MiB; no measured causal FPS gain. See ENGINE6_FIXED_TRACE_AND_ATLAS.md.

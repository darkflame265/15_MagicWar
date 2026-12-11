# Engine 6 stage-owned resources and export dependency checkpoint
Base a2c5fde, 2026-12-11.

## Applied
- Replace four VillageA texture class constants with instance-owned textures loaded during setup. Village entrance shares two needed textures; other inherited stages no longer pin these four. Preserve original art, texture resolution, draw commands and all collision geometry. Load the three collision masks only to generate the existing static exact polygon arrays; no permanent texture ownership for masks. Existing CPU image copies still live while the owning village needs occlusion. No claim that all asset preloads have been removed.
- Repeated forest, entrance, village, duel, forest, village, duel: seven selected paths cached 0/2/4/0/0/4/0. The paired eager-reference control at identical boss state loaded all seven and released them again. Texture monitor bytes 633950815 -> 554958627, 75.33 MiB less (12.46%); released state equals lazy baseline. Static memory monitor is not process RSS. No loading-latency claim; first entry now loads at stage setup and needs further transition-tail measurement.
- Exclude exact obsolete village_a/village_ground.webp and village_buildings_extra_source.png from Windows pack after direct path/UID and source-reference review. Keep tracked originals and baking paths. Active district ground and base_camp ground of same basename retained. Exact PCK blob audit uses import metadata to avoid same-basename false positive. Prior optimized PCK 134426636 bytes -> 119842080 bytes, 10.85% less (128.20 -> 114.29 MiB); zero excluded entries. No global texture compression or PNG conversion. Temporary packaged smoke with existing 4.7.2 executable template and copied current DLL: 180 headless frames, exit 0, no errors. Prior release DLL differed, so verified current copied DLL instead; did not modify historical release. Eight required resource remaps present. No packaged full campaign or GUI play.

## Rejected boss experiment
Per-field aura/ember uniform updates 1800 -> 948 writes, but same-state comparison 402.38 -> 398.34 FPS, P99 4.645 -> 4.948 ms. Exact shader uniform and simulation parity checks passed, but no performance improvement. Reverted production script, kept patch text in evidence JSON (not runtime). No boss FPS improvement claimed.

## Final rendered all-map checkpoint
RTX 3060 Ti, GL Compatibility, 2560x1440, uncapped/VSync off, 60Hz scripted physics, authored rosters/durable HP. 74 checks, zero failures; historical workload differs. No sampled frame above 16.67ms. Table:
| Map | FPS | P99 ms | Peak bullets |
|---|---:|---:|---:|
| forest | 638.85 | 2.953 | 0 |
| entrance | 834.40 | 2.267 | 2 |
| village | 612.36 | 3.829 | 2 |
| gate | 835.57 | 2.177 | 9 |
| courtyard | 869.42 | 1.994 | 16 |
| hall | 821.08 | 2.496 | 13 |
| boss1 | 616.16 | 3.919 | 108 |
| boss2 | 647.56 | 3.749 | 1265 |

Gate compared to prior depth checkpoint: 6 issues, not a pass. boss1: workload mismatch; review or rerun; boss2: workload mismatch; review or rerun; forest: workload mismatch; review or rerun; gate: workload mismatch; review or rerun; hall: mean_ms regression 6.1%; village: workload mismatch; review or rerun.
Collision-mask suite, campaign 503/503, village depth 9324/9324, storage audit 5/5 pass. Rendered lifecycle + all maps 74/74; earlier experimental 17/17. No manual visual/audio validation or native rebuild. Project remains approximately 2.734 GiB before commit; no destructive source cleanup.

## Next priorities
1. Boss 800 FPS: controlled identical active spell trace, render submission and shield draw calls; avoid repeating rejected uniform/roster/ground-crop experiments.
2. Village A actor preparation and forest depth split, exact retained common systems; continue per-map target.
3. Extend stage-owned texture loading to entrance/gate/boss-specific atlases and inspect CPU occlusion image ownership; measure transition P99 and RAM/VRAM with repeated route. Consider lossless CPU masks and selective VRAM compression only with parity.
4. Dependency inventory including dynamic path builders and native bindings, exclude verified source-only and obsolete art from pack before any deletion; keep authoring originals.
5. Incremental arena/legacy refactoring, content registry and extension fixture, automatic memory and package regression gates. Story expansion remains deferred.

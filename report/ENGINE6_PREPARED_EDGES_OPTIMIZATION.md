# Prepared footprint edge geometry
Base 3f073a6. Operation-first policy: one serial low-priority single-job native rebuild, bounded serial low-priority headless tests. No GPU/FPS, game detection, stress or export.

## Implementation
- Prepare exact native float length and axis once when FormationCover.add_footprint registers a closed immutable footprint, store one Vector4 per edge (16 bytes raw on this build, plus packed array allocation/metadata). Normal still derived by orthogonal operation. Reuse original circle kernel for degenerate edges and original capsule kernel for ordinary edges. No altered broadphase, radius, polygon containment, contact or scan order. Metadata lifetime follows cover; new footprint registration appends matching data. Do not mutate registered closed geometry in place; original registration invariants apply. New native API expects matching trusted arrays; existing public unprepared API preserved. Production prepared path default on with explicit diagnostic legacy switch, fallback if per-footprint array count mismatch. Inner shape-size mismatch fails closed. No new persistent result cache.
- Same template supplies counted and uncounted native sweep variants, counted variant records prepared use or original length calculation per segment visit. No counters in native uncounted kernel. Initialization calculations, extra memory reads, axis extraction and call overhead not measured by the fixed 240-tick counters. No claim that entire collision cost is removed.
- Diagnostic-only exact ordered (from,to,clearance) request repetition set, bounded 8192 entries then clear, reset on footprint addition. Counts native footprint sweep requests only; does not cache answers, nor establish static-link misses shareable across distinct graphs/terrain. Set persists for lifetime of cover until reset; fixtures use fresh cover or explicit clear. No lookups or inserts when ledger absent. Existing route result/static link caches unchanged.

## Results (240 measured ticks after warmup)
| Map | Original edge length calculations | Prepared uses | Repeated exact native sweep requests / total |
|---|---:|---:|---:|
| Forest | 8591 | 8591 | 4/1342 |
| Entrance | 10058 | 10058 | 35/1609 |
| Village A | 17225 | 17225 | 187/4274 |
| Boss1 | 0 | 0 | 0/133 |
| Boss2 | 510 | 510 | 0/162 |

All 36384 runtime edge length calculations in those measured scenarios replaced by prepared reads; axis normalization also reused for nondegenerate edges. Gate/courtyard/hall had no measured native sweeps. Segment/polygon/bounds counts unchanged. Exact repeat rate at most 4.38% in these maps; do not add general exact sweep-result caching without evidence of net benefit. Static link misses unchanged; investigate deterministic scheduling/fairness rather than blindly increasing cache memory. Not proof of cache performance on other workloads.

## Verification
- 2250 fixed visibility queries over 30 oblique/duplicate-vertex polygons, including boundary, stationary, repeated, varied clearance. 4531/4531 checks: original vs prepared profiled counts/results, uncounted prepared and script reference outputs, new footprint addition. 6782 length calculations -> 6782 prepared reads; 210 observed repeats; 150 initial edges + 4 new.
- Four whole-map probes (reference, candidate, independent canonical forward/reverse), each 180+242 checks; old detail/map/native/visual fields unchanged. New separate baseline, preserve original. compare_previous compares historical fields, compare_prepared permits only length/lookup substitution. Python 11/11. Original operation gate 2x82/82 and map gate 2x180/180 unchanged. Prior detail 1244/1244, route budget 1054/1054, civilian trace 22/22, village AI 18 pass lines, default route 96/96, boss contact 123/123. All final checks pass. Unseeded default gameplay test is functional rather than exact A/B; civilian timing can still vary with existing wall-clock budget.
- DLL rebuilt and committed with source; previous package unchanged. No actual FPS or timing claim, no allocation/VRAM measurement. Existing unrelated edits preserved.

## Next
1. Deterministic NPC scheduling: active movement replan fixture, compare shared allowance sizes/fairness and delayed starts, add bounded work accounting for initialization/geometry if useful. Keep candidate flags off until behavior and integrated validation; existing wall-clock scheduling remains production.
2. Boss ordered AA geometry/command retention, common village NPC/prop depth, forest. Resource lifetime/transition, registry and dependency cleanup. Final authorized rendered parity, stress, export and 800 FPS gate separate.

Baseline: report/engine6_evidence/engine6_prepared_edges_baseline.json
Evidence: report/engine6_evidence/engine6_prepared_edges_validation.json

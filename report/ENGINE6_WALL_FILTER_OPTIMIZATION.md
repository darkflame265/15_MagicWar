# Ordered projectile wall eligibility optimization
Base 7c47076. Operation-first policy: one bounded single-job low-priority native rebuild and short serial low-priority headless checks. No GPU/FPS tests, game detection, export, background work. Default enabled in BulletSimulation, not specific to boss or map; set_wall_filtering(false) retains reference for A/B. IndependentBattleHost uses a separate collision pipeline and is unchanged.

## Implementation
Original eligibility predicate centralized, no changed wall-team, projectile-kind or player-owned rules. Four categories: team 0 ordinary/player-owned, team 1 ordinary/boss kinds. Lazily build an ascending original-index list only for a category that occurs in the current advance, after wall data are built. Each list reused by subsequent bullets that tick. Clear/rebuild indices every tick as needed, reuse vector capacity. No persistent stale wall metadata, no altered HP or contact order. <=4 bullets, empty wall list, unsupported category fall back to original scan. Threshold 4 chosen as conservative category-count heuristic, not measured crossover. Does not skip dead walls or alter wall AABB or exact collision. Contact queue, sort, resolution unchanged. Memory capacity/lookup/push overhead and CPU time unmeasured. Count=false template removes all counters as before; new ordinary-path classification/lookup costs remain.

## Verified operation reductions (240 fixed measured native ticks)
| Metric | Boss 1 before | Boss 1 after | Boss 2 before | Boss 2 after |
|---|---:|---:|---:|---:|
| Wall candidates | 4621430 | 112750 | 6565185 | 117425 |
| Filter checks | 0 | 23870 | 0 | 23155 |
| Candidate + filter wall visits | 4621430 | 136620 | 6565185 | 140580 |
| Filter list builds | 0 | 434 | 0 | 421 |
| Filter index entries appended | 0 | 10670 | 0 | 9955 |
| Filter list queries | 0 | 84026 | 0 | 119367 |
| Wall segment tests | 44 | 44 | 16 | 16 |

Wall candidate + classification visit reductions 97.04% and 97.86%. Not total operations, time or FPS; list query/build/entry costs reported separately. Other 20 preexisting collision counters (including contact comparator calls, queue/resolution, removal, body candidates and tests) identical. Native command digests and original 40-counter map baseline unchanged across 8 scenarios; nonboss scripted pipeline still not active. 24-tick mixed test 7816 -> 4882+512 wall visits, 31.0% reduction; 2353 exact wall segment tests and queued/resolved contacts unchanged.

## Verification
- New engine6_wall_filter_test.gd 238/238: four categories x six wall teams, 8 bullets per case, expected wall HP/survivors, exact original parity; mixed 24-tick trace tests moving/reordered/empty/zero-HP walls, same-time finite-HP collisions, small/dense workloads, clear/reset, recorded damage/impacts/chain/shell/remaining buffers exactly equal.
- Whole-map native probe reference with --legacy-wall-scan exactly reproduces old baseline (explicitly extend old schema with four zero filter counters only). Candidate and independent canonical forward/reverse gate: 4 runs total (one old, one new, two new), 180+242 checks each, exact all existing map/visual digests and unchanged unrelated collision counters. New baseline stored separately, old baseline retained; compare_filter explicitly accepts only intended counters, rejects increased combined wall visits/unrelated changes. Python 10/10, new native baseline gate zero issues. Uninstrumented map gate 2x180/180, operation gate 2x82/82 unchanged. Existing boss contact 123/123, native diagnostic 109/109, shield area 13 pass lines, campaign 503/503. No failed final tests; actual rendered/pixel/FPS performance and full stress not verified. No changes to player shield rendering or native AI. Existing unrelated local edits preserved.
- DLL rebuilt and committed with source. Prior package unchanged.

## Next priorities
1. Touched-cell grid clearing: 1,152,000 clears in both boss phases vs 18,960 insertions; measure original vs candidate, preserve stable per-cell insertion and contact ties. Cover transitions between direct and grid modes, empty/reordered rosters, reset and edge coordinates. Keep shared BulletSimulation implementation.
2. Sparse grid traversal, then any remaining eligible-wall spatial filtering if measured work justifies setup and ordering overhead. Compare candidate counts, avoid combining different cost units.
3. Village route graph/cache/footprint work and fairness, then ordered boss AA geometry retention, common village/forest render depth, resource/transition and registry. Continue operation-first development; final authorized rendered/stress/package and 800 FPS check remain separate.

Reference: report/engine6_evidence/engine6_native_operation_baseline.json (preserved)
Current: report/engine6_evidence/engine6_native_wall_filter_baseline.json
Evidence: report/engine6_evidence/engine6_wall_filter_validation.json

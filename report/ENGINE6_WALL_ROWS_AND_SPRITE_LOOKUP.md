# Engine 6 wall-row and sprite lookup work reduction
2026-12-12. Local acceptance only; below-normal serial headless, no FPS or GPU tests, no changes to resurrection or stage progression.

## Wall row index (default ON)
Rejected union AABB candidate: exact fixed state, zero skipped walls on both bosses; removed candidate implementation, evidence retained. Replacement: per eligible category 40 y-row uint64 masks for 4..64 eligible walls, >=128 shots, valid finite bounds and width. Bits are eligible list slots, OR swept rows then enumerate ascending bits, preserve original exact AABB/capsule, contact order and shield policy. Clamped out-of-field rows conservative. >64 or small work uses existing list. Reuse existing swept min/max instead of recomputing per wall. No collision math or gameplay changed. Build counter includes per-wall finite validation, 40-row clears and row mask writes; query counter is row reads (not all CPU instructions, e.g. bit operations and coordinate conversion not counted separately).
| Map | Prior wall candidates | New | Build work | Row reads | Candidate + build + read proxy |
|---|---:|---:|---:|---:|---:|
| boss1 | 112750 | 11630 | 31464 | 2233 | 45327 |
| boss2 | 117425 | 2732 | 33304 | 2403 | 38439 |
The proxy sums distinct work categories, not cycles or guaranteed speedup. Exact 24-tick fixtures mixed teams/32, slot63/64, >64 fallback, reverse wall order, moving endpoints, high speed, shields, complete current/previous projectile buffer and damage/contact/effect state; 167/167. No new shield narrow-phase optimization.

## Common sprite lookup reuse (default ON)
Reuse find iterator on existing unit sprite instead of repeating unordered_map operator[] lookup. Missing IDs use original insert path. Culled, inactive, batched, sprite order, RID and render commands unchanged. API lookup counts, not hash probes or FPS. Same source binary A/B, two opposite map orders; all other deterministic counters and traces identical except wall candidate reductions.
| Map | Reference lookup API calls | Accepted |
|---|---:|---:|
| forest | 0 | 0 |
| entrance | 13440 | 6727 |
| village | 23304 | 12493 |
| gate | 92672 | 48050 |
| courtyard | 107944 | 59580 |
| hall | 128364 | 73986 |
| boss1 | 147840 | 73997 |
| boss2 | 147840 | 73997 |

## Validation
All final local gate tests passed: owner 129/129, campaign 662/662, sparse_grid 488/488, native_operations 124/124, row_span_stress 159/159, wall_rows 167/167, health_style 63/63, village 9385/9385, unit_fx 143/143, compact_buffer 430/430. Fixed work310/310 twice vs original and prior accepted reference. New cumulative ceiling preserves prior references; auxiliary counts equal in both orders. No GPU pixel or release certification. Health style cache, rect batching and lazy ring writes remain off. Retained overlay submission, shield collision, village alpha/outline and longer large-unit stress remain open.
Native DLL SHA256: c1c82df5dd76f595aaf39a57d83038d80393e2cec6a4bb4b0254a133b830c68c
Evidence under report/engine6_evidence: engine6_local_wall_rows_sprite.json, engine6_wall_rows_sprite_work.json, engine6_wall_rows_sprite_reference.json, engine6_wall_union_rejected.json, engine6_wall_row_test.json, engine6_wall_rows_sprite_aux.json, engine6_work_cost_accepted_wall_rows_v1.json. No commit/push/export.

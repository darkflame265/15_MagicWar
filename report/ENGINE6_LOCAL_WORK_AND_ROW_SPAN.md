# Engine 6 local fixed-work acceptance and occupied-row clipping
2026-12-12. User reports concurrent DBD and explicitly asks for performance work without FPS or repeated gameplay status reports. All current tests headless, below-normal and serial, builds one job; no GUI/FPS/GPU benchmarks, no user process/settings changes. Local functional acceptance, not GPU visual or release certification.

## Policy and tooling
New routine: python tools/run_engine6_local_gate.py --output performance_reports/local_work_next (fresh directory). Watchdog default90s per test, not a performance metric. Full local gate run passes. Original v1 reference unchanged. Added cumulative accepted ceiling after verifying previous compact-buffer accepted capture vs current: exact workload and only two decreases in row queries. New gate additionally compares future runs against this ceiling; verified current second run matches it exactly. No automatic baseline rewrite. Existing rendered release gate untouched; no new release result.

## C++ row extent optimization (default ON)
Compute exact occupied y extents for each team once after grid insertion, from existing row masks, only when sparse grid enabled and bullet count >=128. Clip query y range, retain existing x masks and row-major/cell/insertion order. No change to collision math, tie resolution, body candidates, contacts, damage, shield/terrain, bullet life or rendering. Small batches retain original traversal. Prepass reads included in grid_row_queries; span_queries count extra per-bullet clipping comparisons (max/min); not all machine instructions. No claim of whole-frame speedup. Reference diagnostic --legacy-row-span.
| Scenario | Original row queries | New incl. prepass | Prepass reads | Clipping query count | Skipped rows |
|---|---:|---:|---:|---:|---:|
| boss1 | 246476 | 121422 | 15653 | 81247 | 140707 |
| boss2 | 351071 | 235012 | 14280 | 115804 | 130339 |

## Bounded stress and capacity
- mixed_and_edge: 40 ticks, peak 799; row queries 33846->7892, cell visits 3720->784, all outputs exact including full current/previous buffer bytes. Same body candidates and contact resolutions.
- full_capacity: 6 ticks, peak 24000; row queries 299759->20337, cell visits 36272->8125, all outputs exact including full current/previous buffer bytes. Same body candidates and contact resolutions.
- Stress additionally creates 24001 spawn attempts, checks native cap24000, compact buffer current/previous lengths288000 floats each, mesh visible count24000, shrink to64 and regrow24000. Headless only; not sustained GPU or mass-unit stress.

## Health preparation (diagnostic OFF)
Snapshot-only health style cache preserves original world-coordinate arithmetic, rectangle sequence and colors; no extra canvas items, no reordered overlays, no triangle path. Cache keyed snapshot tick/ID, bounded10000 units, clear on setup/disable. Diagnostic actual rectangle input trace; byte-exact via var_to_bytes at five fractions/view settings across damage, danger, expiration and death. Initial fixture incorrectly expected four danger marks although only two crossed actual threshold; corrected coverage assertion to require four health and >=2 danger bars, actual paired geometry already equal. 63/63 pass. Candidate full fixed work 8 maps twice same state and counters. Style evaluations include early visibility predicates; 75% fewer evaluation calls across four fractions. Actual draw commands unchanged, total native presentation cycles mixed (e.g. Hall 134.55/140.17M reference vs145.06/135.35M candidate, boss2 153.12/153.60M vs151.68/163.29M), no proven total cost improvement. Extra cache memory and checks; default OFF, no pixel claim. Further retained ordered overlay command work open.
| Map | Reference evaluations | Candidate evaluations |
|---|---:|---:|
| forest | 0 | 0 |
| entrance | 6720 | 1680 |
| village | 10824 | 2706 |
| gate | 44672 | 11168 |
| courtyard | 48424 | 12106 |
| hall | 54444 | 13611 |
| boss1 | 73920 | 18480 |
| boss2 | 73920 | 18480 |

## Validation
- owner: 129/129
- campaign: 662/662
- sparse_grid: 488/488
- native_operations: 124/124
- row_span_stress: 159/159
- health_style: 63/63
- village: 9385/9385
- unit_fx: 143/143
- compact_buffer: 430/430
- Fixed work310/310 x2, exact repeat and original reference, preceding accepted comparison only expected decreases. Local parser tests2/2. Native builds pass. Headless FX143 is not rendered314; compact430 is not rendered437. Prior GPU visual evidence retained, not claimed current. No commit/push/export.

Native DLL SHA256: 195f9ac5f6008250eed06ae9288dd83ce492ffdc772d9e8429c096f844054770
Evidence: engine6_local_work_gate_20261212.json; engine6_row_span_work.json; engine6_row_span_stress.json; engine6_health_style_work_candidate.json; engine6_health_style_commands.json; engine6_row_span_and_health_detailed_counts.json; engine6_work_cost_accepted_row_span_v1.json under report/engine6_evidence. Logs performance_reports/local_work_gate_20261212 and row_span*/health_style*.
Next: actual ordered overlay retention without extra draw/geometry work, further projectile spatial filtering and resize, Hall/courtyard shared overlay, village alpha/outline/depth. Measure CPU work first. GPU-specific changes remain diagnostic until explicit rendered verification.

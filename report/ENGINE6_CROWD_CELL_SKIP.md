# Engine 6 crowd cell skip ? 2026-12-14

Default conditional path for campaign rosters >=128 (roster size, including
inactive entries), at most 16384 crowd cells and bounded field coordinates.
Smaller rosters retain the reference movement path. Reuse the same 64-unit
grid. Existing maximum separation spacing is 42; query the clamped cell
interval of p +/-43 (one-unit margin). Cells outside this interval cannot
contribute push. Cache their linked-list occupancy capped at 16 in one byte
per grid cell, lazily count once per cell, invalidate on insertion and
rebuild. Deduct the same 48-entry global budget and 16-entry local budget,
including self/dead/far entries, before skipping. Preserve candidate order
and exact narrow-phase arithmetic. Only the pre-movement rebuild enables
the policy, not the post-movement projectile grid. No per-unit allocation,
pathfinding/attack/formation changes or collision simplification.

Reuse the seek-vector length for normalization and approach speed; use
squared length to bypass sqrt for strictly under-limit nonnegative speeds.
Boundary cases use the original calculation. Test-only comparison policy
and counters are compiled out of the shipped build.

## Evidence
Initial packed-prefix candidates reduced pointer traversal but had mixed
or worse whole-tick CPU results, so they were discarded. Final lightweight
cell exclusion plus movement arithmetic retained. Bounded pure C++ MSVC
/O2 paired fixtures, alternating call order; same deterministic inputs,
mixed roles, real movement/combat, damage, stun, three grave requests and
terrain variant. Not actual authored-map FPS. Full-tick comparison 4 runs
of 180 ticks per case (160 timed); snapshots and position/velocity/HP/event
fields compared on every tick. Separate counted run 120 ticks per active
case, direct crowd oracle 30 states each, and isolated all-living-unit
kernel (grid rebuild + query) 120 states each, 110 timed. Kernel is not a
whole physics tick and deliberately queries every living unit.

| Case | Full tick reference cycles (sum) | Candidate cycles (sum) | Reduction |
|---|---:|---:|---:|
| small | 7375693 | 7462778 | -1.18% |
| normal | 22692632 | 22631724 | 0.27% |
| dense | 64110995 | 64195116 | -0.13% |
| dense_terrain | 138299119 | 136695439 | 1.16% |

32 and 82 are bypass controls, not evidence of optimization.
160 whole-tick result effectively unchanged; 256 modest net improvement
with mixed individual samples. No claim of universal speedup or FPS gain.

| Active case | Reference kernel cycles | Candidate kernel cycles | Reduction |
|---|---:|---:|---:|
| dense | 9041264 | 8053843 | 10.92% |
| dense_terrain | 16594668 | 14797784 | 10.83% |

Counted linked traversals (includes candidate occupancy counting):
160 units 172589 ->129832; 256 units 359142 ->267135. Excluded entries
55263 and 111735 respectively still consume original budget. All full
tick pairs, kernel checks and direct oracle match; 28672 float boundary
movement-limit checks match byte-for-byte. No 500+ unit sustained stress,
GPU, actual FPS or whole release gate executed.

DLL build 3b913c178068cedc, installed and fresh-process verified.
Portal release 332/332, F5/F10 parity 93/93, native route 177/177.
Full campaign 697/703: six existing melee assertions failed. The exact
test_native_melee_actions fixture was extracted unchanged (role constant
6) into separate temporary minimal projects, each with the prior
committed DLL or final DLL; both 13 checks, identical 6 failed assertions,
build IDs 30cf1b31e0164dc8 and 3b913c178068cedc verified. No live DLL swap,
test weakening or unrelated gameplay fix. Existing failures remain open.

Reproduce: python tools/benchmark_engine6_crowd.py (bounded native test).
Logs performance_reports/quiet/crowd_skip_final*.log and
crowd_skip_melee_{baseline,candidate}.log. Raw rows:
engine6_evidence/engine6_crowd_cell_skip_20261214.json.

# Deterministic route scheduling: fairness and active movement calibration
Base e88e643. Operation-first policy. Serial bounded low-priority headless tests only. No native rebuild, GPU/FPS, game detection, export, stress or background tasks.

## Candidate
FormationCover optional FIFO admission queue for incremental movement with logical budgets. Unfinished serviced requests rotate to tail, completed or direct/shared-corridor routes leave the queue, same caller may not receive two queue services in one tick. Existing two-request cap and shared work allowance remain. Stale callers expire if unobserved during the preceding observed routing tick; cleanup on first incremental invocation of a different clock. No wall-clock scheduling input in candidate admission. Does not reorder NPC behavior loop or shelter assignment. Existing path invalidation before admission remains. The FIFO can leave budget unused if head already passed in caller order; waiting callers still repeat visibility/corridor checks. Linear queue maintenance and references are additional costs; no full hard work cap, bounded fairness guarantee under arbitrary dynamic arrivals, or automatic activation. All three production flags (escape budget, movement budget, fair queue) remain false. Original path/deadline rules retained.

## Calibration
Authored standalone Village A, all 28 alerted, 360 fixed ticks, separate escape and movement allowances:
| Slots per allowance | Last planning-wait index (zero-based) | Shelter arrivals | Escape work | Movement work |
|---:|---:|---:|---:|---:|
| 256 | 21 | 10/11 | 5693 | 48756 |
| 512 | 10 | 11/11 | 5693 | 54898 |
| 1024 | 4 | 11/11 | 5693 | 57605 |
All 11 unique assignments, no pending planning at end, 17 resist, original fleeing bounds/retreat checks pass. 512 remains recommended fixture setting, not a time-calibrated production default. Escape ordering was not changed. The new queue concerns movement only. Different allowance sizes can change actual behavior timing and later work.

12 blocked independent movement requests with shared corridors disabled, original versus FIFO:
| Slots | Last first-service tick | Last completion tick | clear_travel calls |
|---:|---:|---:|---:|
| 8 | 56 -> 12 | 61 -> 61 | 528 -> 776 |
| 16 | 28 -> 12 | 30 -> 31 | 330 -> 452 |
| 32 | 14 -> 11 | 15 -> 17 | 232 -> 296 |
| 512 | 5 -> 5 | 5 -> 5 | 168 -> 168 |
All path arrays equal synchronous solver, logical total 491 including initialization tokens. Earlier first-service does not mean earlier movement: at 8 slots first completion 4 -> 37. Queue bookkeeping not included in logical slots. Removed caller expiry, active path invalidation by added wall and opened-passage replan pass. 344 checks per run, two separate processes exact result equality.

## Active native specialist movement
Previous native civilian trace had zero recorded movement work; native advances clock after script decision, so the new fixture reads each changed route-clock allowance once, not equality with post-step clock. Fresh authored Village A, 39 deployment ticks, then fixture-only reposition three active civilians and assign evacuation goals on opposite sides of existing authored footprints, validate endpoints, blocked direct and viable multi-waypoint path, clear preflight graph cache. Actual arena physics and native external-pose/AI/mirror path unchanged. No added geometry or native AI substitution. 180 measured ticks, 512-slot allowances, two visits per policy per process, two independent processes.
- Original admission: first nonempty path observation ticks 4/10/16, 8488 movement slots, peak 512, 17 active work ticks, 7520 clear_travel calls.
- FIFO: first path ticks 10/15/16, same 8488/512/17, 7526 calls, 18 queue services and 17 waits. All 3 obtain paths and move more than 10 units under both policies. 26/26 checks per process; per-policy native/sample trace exact repeats, different digests between policies as expected from timing.
- This establishes actual script movement search execution while native host remains owner (zero legacy AI ticks), not full natural campaign balance or arrival equivalence. Controlled targets/reposition are fixture-only. New moving-wall replan tested separately in the synthetic common solver, not native terrain mutation.
- Decision: do NOT enable FIFO or deterministic budgets in production. FIFO improves low-budget admission fairness but delays early route completion and increases repeated work. Native 512 test gives no last-completion gain; no timing-equivalent production deadline A/B established. Keep as candidate and use existing deterministic fixture policies.

## Regression
Final route detail gate exact all 8 maps, two independent runs each 180+242 checks, no changes/issues. Original operation gate two runs each 82 checks unchanged. Original route budget 1054/1054, civilian trace 22/22, village AI 18 pass lines, default route 96/96. No native source/DLL or baseline changes. All final tests pass. Unrelated edits preserved.

## Next
Prioritize boss retained ordered AA geometry and command reuse rather than expanding rejected scheduling complexity. Continue common village NPC/prop rendering, forest depth, resource lifetime/transition, dependency and registry/modularization. Before production budget activation, need integrated natural play behavior and authorized timing validation; logical slots do not bound initialization/geometry/corridor inner work. Final rendered parity, stress, export and 800 FPS gate remain separate.

Evidence: report/engine6_evidence/engine6_route_fairness_validation.json
Tests: engine6_route_fairness_test.gd; engine6_native_movement_fairness_test.gd (--dev-maps).

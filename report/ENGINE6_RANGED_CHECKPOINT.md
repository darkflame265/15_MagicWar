# Engine 6 ranged tactics checkpoint - 2026-12-10
Baseline 5e765af (previous melee checkpoint now committed and pushed). Priority 1-4 advances, not complete parity or default release.

## Implemented
- Native volley groups by team, squad and role. First eligible member opens shared 0.8 s firing window; next deadlines use original 1.35 s archer / 2.4 s mage interval divided by minimum active group attack rate, without adding a second preparation delay. Per-member eligibility, prediction, terrain, stun and ward cancellation remain independent. Singleton groups retain individual timing. Individual aim refresh every 0.08 s and final 0.20 s lock.
- Native pursuit quota for enemy archers/mages, based on original 50% overall detachment role sequence, main minimum 12 archers / 2 mages. Retains surviving assigned members and fills vacancies. Actual stage pursuit_enabled imported once. Pursuit detaches from ordinary volley, prioritizes player, moves at 320 px/s and uses original extended fire reach 840/780 px, velocity 780/700 px/s and travel reach 1780/1940 px. Native ward forecast uses same speed and lifetime.
- Local rear safety: projected melee pressure 0.30 s, 110 px retreat candidates, edge clearance bias, checks terrain and nearby enemy contact paths, prefers escort shelter, reuses valid retreat, 0.35 s safe delay before rejoin. Reviews spread across six ticks. Retreat interrupts aim. Old GDScript AI remains dormant.
- Added diagnostic native ranged state and counters for volleys, pursuit and retreats. No per-tick roster exchange.

## Validation
Release DLL build passed. Engine6 campaign 190 checks passed (163 before, +27), including common launch, interruption of one member only, repeat cadence, pursuit quota and long-range archer/mage shots, rejoin delay. Actual gate/courtyard/hall 50/62/77 units, 61 ticks, legacy ticks 0.
AI role optimization 45, crowd melee 31, crowd spacing 78, Engine4 and boss projectile contact 123 passed on the pre-final-cadence build; final native campaign suite passed again after cadence correction. Existing volley_map_reach_test aborts at line 22 because arena.field_boss is nil; same error reproduced in preexisting 9d1c475 worktree. Not a pass; legacy test left unchanged. Previously documented knight route and Rect2 warnings remain. No interactive visual verification.

## Performance
Same headless durable courtyard 5-second sample at 60 Hz, no active input. Previous vs final mean AI ms, final physics mean and AI p95/p99/max:
| Units | Previous AI | Final AI | Final physics | Final p95/p99/max | Final AI >8.33ms | Final peak bullets |
|---:|---:|---:|---:|---|---:|---:|
| 200 | 0.278 | 0.324 | 0.428 | 0.517 / 0.689 / 1.006 | 0 | 61 |
| 1000 | 1.281 | 1.257 | 1.338 | 2.044 / 2.311 / 2.590 | 0 | 201 |
| 2000 | 2.598 | 2.773 | 2.857 | 4.273 / 4.831 / 9.404 | 1 | 394 |

Intermediate timing implementation had overly long repeat interval and fewer shots; do not use those figures as final results. After restoring cadence 2000 peak bullets rose from 238 to 394 and a single AI spike exceeded 8.33ms. Mean targets 2/4 ms retained. Different workload from baseline, not a controlled A/B or GPU FPS guarantee. All nine raw samples captured in engine6_evidence/engine6_ranged_parity.json.

## Remaining
Exact legacy shared target/spread, flank response and warning rays; full mixed pursuit guard/cleric assignment and movement, moving-fire/retreat-fire, pressure from player attack and boss patterns, full cover and rejoin geometry. Prioritize knight projectile dodge/route and guard bypass next, then sentry golem lure, support details, finish residual shield/ward/melee/ranged parity and tests. Then player weapon/skills, boss/maps, graphics/UI/audio, progression, final performance/regression, default switch, old combat cleanup. Original selectable engines and default retained.

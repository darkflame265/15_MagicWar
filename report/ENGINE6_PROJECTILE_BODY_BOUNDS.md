# Engine 6 projectile body bounds ? 2026-12-14

Default ON in the shared BulletSimulation path. When the existing sparse
row-span policy is enabled (at least 128 bullets), accumulate each team's
min/max body-centre bounds during grid insertion. Reject only if the original
reach-expanded swept rectangle is strictly disjoint from the eligible team's
bounds. Empty teams reject; nonfinite team positions disable rejection for
that team. The same direct two-body route, grid cell/row order, insertion
order, exact body tests, directional shields, wall and mana-shield checks,
contact ordering, damage, lifetime and renderer remain unchanged. No
projectile is skipped from simulation or removed by this broad phase.

The explicit diagnostic peer copies pre-tick projectile state and initial
grid bookkeeping, alternates advance order, compares returned damage/wall/
shield values, effects and surviving projectile fields. No duplicate
simulation in production (peer unset). Native timing excludes copying and
comparison. Separate runs can have different traces; only within-tick
pairs are used. Counted tests and uncounted timing are separate.

| Run | Phase | Peak bullets | Reference cycles | Candidate cycles | Reduction |
|---|---|---:|---:|---:|---:|
| count | boss1 | 627 | 13467407 | 11327603 | 15.89% |
| count | boss2 | 954 | 16389478 | 14316311 | 12.65% |
| cpu | boss2 | 954 | 16607388 | 14100415 | 15.10% |
| cpu | boss1 | 112 | 4519997 | 4399446 | 2.67% |
| cpu2 | boss1 | 293 | 5909538 | 5510918 | 6.75% |
| cpu2 | boss2 | 949 | 16882700 | 14837721 | 12.11% |

The uncounted reverse boss1 sample peaks at 112, below the threshold;
its timing variation is not evidence of the candidate. All 1440 paired
boss ticks match. Counted boss1/boss2 row queries 157156->44128 and
271096->121219, cells 5930->4679 and 37026->33924, body candidates
14365->12234 and 76341->73018. All other operation counters match.
The initial diagnostic run had a grid-clear count mismatch because the
peer did not inherit the warmup grid; fixed initial bookkeeping and
reran. No game state mismatch in that run either. Historical row-span
and sparse-grid policy tests explicitly isolate the previous experiment;
no baselines rewritten.

Final DLL 3abdae8a284f16bd installed and verified in a fresh process.
Native operations 152, boss contact 123, sparse grid 488, F5/F10 parity
93, strict native owner/route 177, paired profiles 330 checks pass.
Bounded 24-tick edge fixture covers high speed, border cells, ties, empty
enemy team, mixed radii, excluded bodies, directional/moving shields and
dash. The existing full-capacity stress test was not rerun. No actual
GPU, whole-game FPS, full release gate, or sustained stress claim.

Reproduce: tools/run_quiet.py --low-priority --timeout 60 --log
performance_reports/quiet/collision_bounds_final_count.log godot -- --script
res://tests/engine6_map_operation_profile.gd -- --dev-maps --collision-bounds-pair
(add --uncounted and optionally --reverse-order).
Raw evidence: engine6_evidence/engine6_projectile_body_bounds_20261214.json.

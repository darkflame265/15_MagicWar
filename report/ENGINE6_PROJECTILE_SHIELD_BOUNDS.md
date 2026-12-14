# Engine 6 swept shield broad phase ? 2026-12-14

Default ON in shared BulletSimulation. With at least 128 projectiles,
precompute each active shield's swept rectangle for the full tick, expanded
by collision radius plus a conservative 4 px numerical guard. Reuse each
projectile's existing swept bounds. Only strictly disjoint ordinary bounded
sweeps can skip relative-motion/circle calculations. The guarded domain
requires finite positive delta, radius 0..512, shield endpoints within
+/-16384, shield displacement <=256 per axis, projectile sweep within the
same coordinate bound, displacement <=256 per axis, and duration in [0,delta].
Other inputs and overlapping envelopes use the existing exact circle path.
No change to interior contacts, moving shields, narrow-phase math, contact
ordering, wall or body contacts, mana, damage, projectile lifetime or render.
Radius squared is shared once per tick. No duplicate simulation in production.

Same pre-tick state, alternating probe order, original shield-term and body
bounds policies enabled on both sides. Counted and uncounted runs are separate.
Initial build 097124fd52d7519e; final default-on build be2feb3f5c289b08.
Within-tick paired comparisons only, separate runs have varying combat traces.

| Run | Phase/fixture | Peak | Reference cycles | Candidate cycles | Reduction |
|---|---|---:|---:|---:|---:|
| shield_bounds_count | boss1 | 82 | 4346538 | 4272144 | 1.71% |
| shield_bounds_count | boss2 | 954 | 13277966 | 13147936 | 0.98% |
| shield_bounds_cpu | boss2 | 954 | 13824843 | 13473157 | 2.54% |
| shield_bounds_cpu | boss1 | 50 | 3990355 | 3973136 | 0.43% |
| shield_bounds_final_cpu | boss1 | 191 | 4706462 | 4685495 | 0.45% |
| shield_bounds_final_cpu | boss2 | 964 | 12630774 | 12259104 | 2.94% |
| shield_bounds_final_fixture | moving-shield fixture | 240 | 1992305 | 1927412 | 3.26% |
| shield_bounds_final_fixture | moving-shield fixture | 240 | 1942636 | 1825322 | 6.04% |
| shield_bounds_final_fixture | moving-shield fixture | 240 | 2136832 | 2064693 | 3.38% |

Counted boss2: 38934/38934 player shield broad-phase queries rejected;
266/319 boss queries rejected. Original circle tests player 9985 -> 0,
boss 316 -> 53. This scene had no nearby hostile shots during player shield
activity; it is not a general zero-test result. The 48-tick mixed fixture
includes nearby/inside shots, moving shields, tangent-like trajectories,
mana depletion, zero delta, short lifetimes, high speed, larger radius,
and large shield displacement. Player circle tests 2892 -> 1918,
boss 3507 -> 2208. Both shield tests retained. All non-circle operation
counters and compared output/state match. The three boss paired runs
and three fixture runs compare 1584 ticks with no mismatch.
Low-density boss1 cases are not evidence of the optimization; the 128
threshold was not reached in two runs and only briefly reached in the final
run. Boss2 uncounted CPU improvement is modest and repeated (2.54%,2.94%).
Fixture uncounted CPU improvement 6.04%,3.37%. Not whole-game FPS.
No full-capacity stress, actual GPU or full release gate executed.

Final DLL deployed and verified in a fresh process. Final tests: shield
terms/bounds 265, contact 123, native operation 152, player shield 13 pass
lines, lord shield 10 pass lines, F5/F10 parity 93, native owner/route 177,
paired final profile 112, all passed. Prior historical term test explicitly
isolates old term policy; no baseline overwritten. Existing editor unchanged.

Reproduce with tools/run_quiet.py --low-priority --timeout 60 --log
performance_reports/quiet/shield_bounds_pair.log godot -- --script
res://tests/engine6_map_operation_profile.gd -- --dev-maps --shield-bounds-pair
(add --uncounted and optionally --reverse-order); fixture
res://tests/engine6_shield_term_test.gd. Raw evidence:
engine6_evidence/engine6_projectile_shield_bounds_20261214.json.

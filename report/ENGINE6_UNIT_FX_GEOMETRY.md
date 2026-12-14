# Engine 6 shared FX geometry ? 2026-12-14

Default ON, common native campaign presentation. No new canvas items, no
effect suppression, no frame/tick throttling, no changes to simulation or
draw order. Fixed arc angular bases (full circles at existing point counts,
slow and shield arcs) and fixed particle directions share exact reference
trig inputs; radius, world position, fade, dynamic angles remain live.
Direct ptrw fills replace per-point setters. Stun shares two directions
by exact authored turn value, and uses stack vertices; existing lightning
rotation and colors are retained. Exact retained layer prefix may compare
raw vertices/ink/width/AA before allocating PackedArrays; on any mismatch,
materialize the same packet and use existing retained layer replay/rebuild.
No resurrection of the rejected hashed general arc-cache policy.

Final build 30cf1b31e0164dc8, fresh process verified. Reference/candidate
paired within same snapshot in the authored Hall and boss2 fixtures,
with alternating order and equal 0.0 warmup before each four-fraction group.
The dense stun fixture also uses matched warmup, and no draw commands
are submitted in its measured stable fraction groups under either policy.
It measures repeated CPU preparation only. The separate continuous mixed
fixture uses two independent native hosts with identical 64-unit inputs,
real lightning, damaged targets and mixed mage/cleric/archer/shield roles;
120 physics ticks and 480 presentations per policy, including first
changed geometry each tick, no per-tick warmup. Every tick checksum equal.
Final build sampled in both orders. Different map runs may have different
combat traces, so compare only within each run.

| Run | Case | Reference cycles | Candidate cycles | Reduction |
|---|---|---:|---:|---:|
| fx_geometry_final_fixture | dense_stun | 25292474 | 9577407 | 62.13% |
| fx_geometry_final_fixture | continuous_mixed | 102665961 | 85463029 | 16.76% |
| fx_geometry_final_map | hall | 183687118 | 181033386 | 1.44% |
| fx_geometry_final_map | boss2 | 67292172 | 66904777 | 0.58% |
| fx_geometry_final_fixture_reverse | dense_stun | 27367627 | 10601266 | 61.26% |
| fx_geometry_final_fixture_reverse | continuous_mixed | 118801615 | 95488212 | 19.62% |
| fx_geometry_final_map_reverse | boss2 | 68172257 | 66495689 | 2.46% |
| fx_geometry_final_map_reverse | hall | 185026738 | 182306336 | 1.47% |

Continuous mixed: 12160 visible stun marks, 12160 -> 20 pairs of
direction calculations (12140 reused), 102800 -> 25616 dynamically
computed arc vertices (77184 fixed basis), 23484 temporary path-array
constructions avoided, all 11834 draw commands/3120 clears/82960
submitted polyline points unchanged. Dense stable fraction groups:
23040 temporary path arrays avoided. Hall 97384 -> 14888 dynamically
computed arc vertices; 552 temporary paths avoided. Normal map gains
small; no claim of global FPS improvement. Initial v1 had mixed boss2
timing; v2 avoided intermediate arrays, final fixed colors and default ON.
No actual GPU pixel test or sustained stress/release gate.

Tests: unit FX 835/835 (headless), health geometry 113/113,
campaign/practice 93/93, default route/owner 177/177, map pairs 58/58.
FX traces check actual ordered overlay/warning command inputs and path
coordinates/colors including underlay arc and rise motes; retained prefix
also compared with trace disabled. Real slow via sigil and expiry,
stun, heal beam/burst, priest cast, mage windup, giant sweep, fall dust
and protected marks exercised. GPU rasterization not verified.
All existing user changes and untracked UID preserved; editor not stopped.

Reproduce: tools/run_quiet.py --low-priority --timeout 60 --log
performance_reports/quiet/fx_geometry_pair.log godot -- --script
res://tests/engine6_map_operation_profile.gd -- --dev-maps --fx-geometry-pair
(add --reverse-order). Fixture res://tests/engine6_unit_fx_test.gd
(add -- --reverse-order). Raw rows:
engine6_evidence/engine6_unit_fx_geometry_20261214.json.

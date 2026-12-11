# Engine 6 render preparation during concurrent gameplay
Base f51b390, 2026-12-11. Gameplay development mode remains active until explicit user release. No GUI, GPU rendering, FPS/memory benchmark, export, native build, bulk cleanup or stress suite executed.

## Forest party depth candidate and refactoring
- Existing six ordered prop depths divide the party into seven intervals. Previously each interval scans all travelers and interpolates live positions again. Extract one shared _draw_traveler implementation, preserving the original ring, attack, work, grave and notice draw order, source rectangles and color formulas.
- Candidate prepare_party_slices uses stable right-insertion binary search and reuses slice containers; one interpolation per traveler per preparation instead of seven. Existing per-slice order and half-open intervals are unchanged, including dead positions, duplicate boundaries and nonfinite y. Both native retained player split and inline fallback support the candidate.
- For T travelers and D boundaries, candidate classification O(T log(D+1)+D), versus O(T*(D+1)) interval scans; this is a classification count, not an FPS claim. With 5 authored travelers and 6 boundaries, 35 position evaluations become 5 when the candidate is used. The default _perf_bucket_forest_party is false until matched rendered evidence supports adoption. Common draw helper extraction is active; possible call overhead not measured.
- Functional test engine6_forest_party_slice_test.gd: 180 exact dispatch-order/position checks plus 2 project-context resource compilation checks, 182/182, clean final exit. Initial direct arena --check-only lacked GameSettings autoload; a test instance created without _ready also leaked detached RIDs at exit. Corrected test to load scene/script in project context without instantiation; final log clean. This does not establish pixel equivalence or full runtime transition behavior.
- Existing rendered fixture gains optional --forest-party-buckets; compare scan vs buckets with retained player path held constant, five pixel locations and same-state alternating frame samples. Output engine6_forest_party_buckets.json separate from all-map gate. Parse-only verification passed. Not executed.

## Boss measurement preparation
- Existing engine6_boss_overlay_matched extended from 90 to 480 physics ticks per phase (8 seconds simulation, first 30 ticks excluded), 1800 measured display frames per mode if complete. Same tick/interpolation within each pair, alternating mode order, unchanged native checksum, boss/player HP, bullet count and combat clock. Store trace once per phase; measure render server CPU/GPU and draw calls along with prior elapsed frame and scope distributions. Parse-only verification passed. No new boss runtime optimization in this checkpoint; this fixture compares existing retained overlay configuration and is a diagnostic foundation, not proof of a new speedup.
- Existing evidence still ranks render-server submission first. Next isolate shield/effect draw commands and native presentation in matched tests; do not re-run rejected shader and small-roster experiments without a new hypothesis.

## Deferred validation after gameplay
- Run rendered forest probe, pixel parity and performance acceptance; enable candidate only if benefit is confirmed.
- Run extended boss matched fixture and inspect render CPU/GPU, draw-call distributions and trace; then prioritize new implementation against the measured costs.
- Verify prior stage ownership memory/transition behavior, full route and package, asset/dead-code dependencies, shared system and arena refactor. 800 FPS remains unmet; no new performance numbers.

Commands (only after gameplay ends):
python tools/run_quiet.py --allow-gui --timeout 100 --log performance_reports/quiet/forest_party_buckets.log godot -- --rendering-method gl_compatibility --script res://tests/engine6_depth_extension_profile.gd -- --dev-maps --forest-party-buckets
python tools/run_quiet.py --allow-gui --timeout 180 --log performance_reports/quiet/boss_matched_extended.log godot -- --rendering-method gl_compatibility --script res://tests/engine6_boss_overlay_matched.gd -- --dev-maps

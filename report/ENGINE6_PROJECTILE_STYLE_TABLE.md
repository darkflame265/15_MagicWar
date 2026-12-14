# Engine 6 projectile render style table ? 2026-12-14

Default ON, native/bullet_simulation.cpp. Each team class (friendly or not)
and authored kind 0..32 has a shared template of dimensions, atlas selector,
color and transform basis. The existing render_buffers path copies the
template and patches current/previous positions. Direction-dependent
projectiles still normalize current velocity and use original multiplications.
Unknown kinds use the original formula; no projectile simulation, shader,
capacity, visibility, ordering, interpolation or collision change. The
reference policy remains explicitly selectable for diagnostics. The static
66-entry table avoids adding per-projectile state.

Matched active boss snapshots: both policies generate current/previous
arrays from the same simulation instance after each physics tick, with
alternating order. The reverse run also reverses phase order and the first
policy. Durability and controlled input are profiling fixtures, not balance
tests. Every paired output compared byte-for-byte, including inactive tail.
Separate runs may have different projectile traces, so only within-run
pairs are used.

| Run | Phase | Peak | Reference cycles | Candidate cycles | Reduction |
|---|---|---:|---:|---:|---:|
| 1 | boss1 | 557 | 5375379 | 4086445 | 23.98% |
| 1 | boss2 | 954 | 6836796 | 4620585 | 32.42% |
| 2 | boss2 | 954 | 6527273 | 4747650 | 27.26% |
| 2 | boss1 | 484 | 4253429 | 3670875 | 13.70% |

240 pairs per phase per run, 960 pairs total. No change in buffer byte
length, allocated capacity or logical instance count. This is CPU buffer
construction savings; no evidence of smaller GPU uploads, fewer actual
GPU draws or whole-game FPS improvement. Two current/previous buffers still
allocated and submitted under the existing compact policy.

Byte parity also covers both team classes, authored/unknown kinds,
zero/axis/arbitrary velocities, guided turning, truncation, neutral tail,
clear/regrow. Compact capacity and boss contact regressions passed.
Final DLL ea9ea320d4d9c7bb built, installed and verified in a fresh process.
Existing editor not stopped. F5/F10 parity and seven-map native owner checks
passed. No actual GPU/pixel test, full release gate or unrestricted benchmark.

Reproduce: python tools/run_quiet.py --low-priority --timeout 60 --log
performance_reports/quiet/projectile_style_pair.log godot -- --script
res://tests/engine6_map_operation_profile.gd -- --dev-maps --projectile-style-pair
(add --reverse-order for reverse paired order). Raw measurements:
engine6_evidence/engine6_projectile_style_table_20261214.json.

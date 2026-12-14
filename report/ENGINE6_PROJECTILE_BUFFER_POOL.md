# Engine 6 projectile buffer pool ? 2026-12-14

Default ON, shared BulletSimulation/BulletField render path. Three pairs of
PackedFloat32Array are reused in rotation, with one current and one previous
buffer per slot. Live transforms and style remain byte identical; unused
tail rows already neutral are retained, newly inactive rows are reset, and
changed capacities initialize the whole tail. No changes to capacity policy,
render ordering, visibility, shader, interpolation, simulation or collision.
Reference policy 0 remains explicitly selectable. Policy 1 uses the guarded
pool; policy 2 forces reuse only for held-array safety tests.

Godot copy-on-write is respected via ptrw(). A same-capacity detached write
suspends production pooling until the active wave clears or becomes empty.
The pool releases its own references at clear, empty transition, destruction,
or suspension. It never edits an old submitted packet in place while shared.
Old arrays are retained by their owners as needed. Three pairs require
capacity*96*3 bytes of payload when all slots have equal capacity (e.g.
288 KiB at 1024 rows, about 6.59 MiB at the existing 24000 cap). This is
retained pool payload, not total application/GPU memory. No zero-copy claim.

## Matched active fixed work

240 pairs per phase per run, alternating order. Each comparison uses the
same simulation state and capacity, generates both complete buffers and
submits to separate MultiMeshes. Byte-for-byte parity includes current,
previous and inactive tail. Run 1 used the initial candidate; run 2 used the
final default-on build with COW guard. Durability and fixed input are profiling
fixtures, not balance tests. Runs differ in combat traces, so compare within
each pair only. Headless CPU scope includes buffer generation and caller-side
MultiMesh API submission; it does not measure actual GPU transfers, GPU time,
render thread, or FPS.

| Run | Phase | Peak | Resize calls old/new | Tail rows old/new | Buffer CPU reduction | Build + submit CPU reduction |
|---|---|---:|---:|---:|---:|---:|
| 1 | boss1 | 77 | 480/12 | 29368/747 | 37.01% | 16.82% |
| 1 | boss2 | 959 | 480/54 | 17797/2994 | 7.59% | 5.60% |
| 2 | boss2 | 954 | 480/60 | 19399/3114 | 4.60% | 3.54% |
| 2 | boss1 | 557 | 480/24 | 16813/1846 | 9.66% | 5.75% |

Resize calls are explicit array size-setting operations, not measured heap
allocator calls. Storage reuses are unchanged ptr()/ptrw() addresses on
same-capacity writes. No COW relocations in the headless paired runs; forced
retained-array tests exercise relocations and default guard suspension.
GPU payload bytes, current-to-previous live row copy and submission frequency
unchanged. Performance benefit is modest at dense load; real graphics backend
may detach and choose fresh allocation. No actual pixel or full release gate.

Final DLL d4e157fe3999d7d0 built, installed and loaded in a fresh process.
Final checks: duel buffer 2142, compact buffer 436, boss contact 123,
F5/F10 parity 93, default route/owner 177, paired profile 540, all zero failures.
Compact test exercises actual default pool through BulletField including
resize, expiry, clear and regrow; held-array test verifies prior bytes, fallback
and reset. No existing editor stopped.

Reproduce using tools/run_quiet.py --low-priority --timeout 60 --log
performance_reports/quiet/projectile_pool_pair.log godot -- --script
res://tests/engine6_map_operation_profile.gd -- --dev-maps --projectile-pool-pair
(add --reverse-order). Raw data:
engine6_evidence/engine6_projectile_buffer_pool_20261214.json.

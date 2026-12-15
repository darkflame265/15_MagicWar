# Engine 7 resident renderer: migration checkpoint 1 (2026-12-15)

## Decision and constraint

Preserve Engine 6 Core, Runner, campaign ownership, collision, events, and the existing production rendering fallback. Do not create a second simulation or change F5/F10. The user wants architectural reform, not another CPU geometry micro-optimization. DBD mode stays ON: no GUI, actual GPU runs, native builds, stress or cache cleanup. Production source/DLL and existing pinned references are untouched.

The previous live 1000-unit 1440p sample was 115.393 FPS, mean 8.666ms, native present 4.419ms, RS CPU 2.276ms, RS GPU 1.342ms. These scopes are not additive. 997 native presentations built 997000 poses with no recorded reuse and 312889 arcs/6166825 points. This is the motivation, not an Engine 7 speed claim.

## Implemented isolated prototype

- battlefield/rendering/engine7/state_packet.gd: versioned four-RGBA32F / 64-byte per-unit row; stable CPU int64 IDs remain separate. Existing published native specialist roster packet is read once per distinct tick, not per frame. Carries previous/current xy, velocity/facing, HP/maxHP/active-undead-stun flags/role, team/formation/squad/reserved. Validates finite values, exact row/metadata sizes, positive IDs/maxHP and roster order; rejects stale tick/topology and invalid input atomically. Repeated tick assumes immutable snapshot and stage-scoped packet.
- body.gdshader: GPU position interpolation, directional atlas cell, mirror, rotation and basic shield walking pose derived from semantic state. No per-frame CPU vertex generation in the candidate. Explicitly limited to ordinary non-undead full-HP shield fixture; current old roster ABI cannot represent all hit/guard/attack/death/raise cases. This is NOT production visual parity.
- body_batch.gd: one persistent MultiMesh/quad and RGBAF state texture, identity transforms once, a new texture payload per distinct tick; fraction is a scalar uniform, no per-frame roster walk or geometry upload. Configure only in isolated rendered GL Compatibility diagnostics. Full-roster rejection for unsupported fixture state; not wired into campaign.
- tests/engine7_packet_test.gd: real installed native host, two units, six ticks including actual damage, checks exact native packet fields and checksum, one build per new tick, repeated tick stability, stale/order/NaN atomic rejection, unsupported HP case, no headless renderer activation. 180/180 passed: seven builds, 56 repeated reads, 128-byte payload; no GPU compile/raster/performance validation.
- tests/engine7_body_gpu_probe.gd: prepared body-only native A/A and A/B test, 3 epochs x 4 fractions, isolated SubViewport, exact pixels in memory, image SHA256 and draw counts, no per-frame texture upload, unchanged state; no PNG or video, <=32KiB compact evidence. GDScript parse passed. Actual rendered test NOT run; shader runtime compilation and parity remain open.
- Workbench engine7-check / engine7-gpu guarded commands. No autonomous background runs. GPU probe explicitly blocked in DBD mode. The probe uses a bounded nonfocus window; it is NOT a verified windowless GPU backend.

The 64-byte body state design implies 64KB/tick and 3.84 MB/s for 1000 units at 60Hz, 320KB/tick for 5000. This is payload arithmetic only; actual texture/driver overhead, effect rows, ordering, native packing and real GPU costs are additional. Current prototype converts through GDScript for ABI testing; production must publish packed visual rows directly in C++ without the old mirror/conversion.

## Migration acceptance order

1. Preserve existing native renderer and state source. Establish the experimental body ABI (done); keep production untouched until acceptance.
2. After DBD ends and rendered tests are authorized, prove actual GL shader compilation, A/A stability and A/B raster, then overlap, zoom, camera boundaries, atlas sampling, and upload cadence. Fix mismatches, do not silently relax quality.
3. Add native packed publication from the authoritative immutable Snapshot (no GDScript per-unit packing) with layout/epoch/lifecycle tests. Separate immutable IDs/role/assets from frequently changed dynamic rows where measured. Preserve previous/current float operations and authoritative pose/hit/attack/death/raise states. Build/deploy only via existing guarded native tools.
4. Complete all body roles; preserve exact depth and alpha ordering. Contiguous ordered runs or a shared atlas/texture-array strategy only when sampling, padding and ordering are proven. Do not bucket translucent bodies by role across overlap.
5. Add semantic effect streams (type, anchor/target, size, style, phase, start/end), fixed meshes/analytic shader geometry only if exact ordered raster is validated. Health/cooldown must use authoritative timer/damage/visibility inputs, not approximate old specialist packet. Projectiles retain native collision and gameplay events. Preserve all effects and warning visibility.
6. Move interpolation and pose/effect evaluation out of per-frame CPU traversal. The production goal is tick-only publication plus constant frame controls, with explicit handling of camera culling, depth ordering, shield/HUD picking, teleports, graves, revival and stage transitions; no map-specific shortcuts. Profile separately: CPU publication, GPU submission, GPU fill/overdraw, memory/bandwidth. If Godot GL canvas path is still limiting, evaluate a separate compatible backend only with actual evidence.
7. Switch shared F5/F10 only after full function, state, raster, lifecycle and matched rendered cost pass. Compare 1000/2000/5000 all-visible and mixed projectile loads, ordinary all-map live30 targets, no quality cuts or baseline reset. 500/650 FPS are targets, not promises.

## Storage policy

Previous performance_reports inventory: 5,898,423,215 bytes / 23,745 files (includes copied runtime assets and imported caches; not all screenshots). Keep new Engine 7 pixel comparisons in RAM, record bounded hashes/counts only. No deletion or cache cleanup in DBD mode; preserve unique failed evidence, pinned refs and user work. Repository-wide retention/deduplication/cleanup requires a separate reviewed inventory and protection manifest. Actual no-window GL GPU and contention-free timing on a shared GPU remain unverified.

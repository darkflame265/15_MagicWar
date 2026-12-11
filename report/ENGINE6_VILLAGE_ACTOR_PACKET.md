# Retained native civilian actor preparation
Base c8f8a18. Normal development, serial isolated quiet builds and rendered tests. RTX 3060 Ti, 2560x1440 GL Compatibility, Godot 4.7.2 ed1daf0bf, VSync off, uncapped.

## Implementation
VillageActorPacket C++ RefCounted is stage-local, main-thread only. Keeps the exact existing actor Node2D instances, draw callbacks, depth groups, player ordering and sprite/ring commands; no new graphics or gameplay owner. Configure ordered nodes/groups/depths once, GDScript snapshots position/previous/alive and exact pose fields once per physics epoch, native prepare each rendered frame uses upper_bound (Godot bsearch false) and Vector2.lerp, original roster-order reparent/move_child, visibility and position setters, and only queues redraw on changed pose key/alive/hit state. Hit flash compares actual effect clock each render, not cached physics time. Dynamic keys retain original melee/notice fields; work/precombat and legacy layout/compact diagnostic modes fall back. Packet references scene nodes non-owningly; destroy packet before clearing stage. Explicit invalidation before physics when stage owned, battle-clock change guard, resident mode change and diagnostic manual mirror mutation invalidation. Native host present does not modify mirror script fields; normal native weapon/input requests update host and mirror sync occurs in physics. Fixed authored civilian roster assumed, as in existing depth owner. Future dynamic spawning/reordering requires recreating the depth owner and packet. No shader/texture changes or draw-call reduction claimed.
Initial C++ build failed because minimal build profile did not include Node2D. Added Node2D with generated dependencies, full successful template-release rebuild. Original GDScript fallback retained. Three previously rejected village candidates remain off. Historical actor preparation profile explicitly uses reference mode.

## Matched active render comparison
240 physics ticks, first30 excluded, alternating mode order. 840 measured render intervals per mode after two settling frames per tick; actor_including_snapshot includes all six frames per tick (1260 samples) and one snapshot per tick (210), including mode recreation. Each pair same native checksum/clock/bullet count, moving civilians 2580/422 samples village/entrance. Fade delta fixed zero for equal presentation state; no full gameplay FPS inference. These are three independently launched trials; within-pair parity, not cross-trial timing equality. Whole frame measured after snapshot settling; all-frame actor scope includes snapshot generation. No draw call reduction expected.
| Trial/map | FPS old -> new | Actor ms old -> new | Actor incl snapshot ms old -> new | P99 ms old -> new |
|---|---:|---:|---:|---:|
| 1/village | 679.71 -> 729.55 | 0.12331 -> 0.04884 | 0.12482 -> 0.06272 | 2.701 -> 2.500 |
| 1/entrance | 886.99 -> 916.93 | 0.05843 -> 0.03783 | 0.05912 -> 0.04297 | 2.092 -> 2.037 |
| 2/village | 708.73 -> 741.50 | 0.11676 -> 0.04811 | 0.11982 -> 0.06186 | 2.403 -> 2.349 |
| 2/entrance | 904.03 -> 905.88 | 0.05760 -> 0.03835 | 0.05797 -> 0.04362 | 1.925 -> 2.092 |
| 3/village | 716.41 -> 758.79 | 0.11749 -> 0.04708 | 0.11946 -> 0.05989 | 2.295 -> 2.317 |
| 3/entrance | 879.49 -> 903.20 | 0.05948 -> 0.03850 | 0.06014 -> 0.04380 | 2.252 -> 2.083 |

All six comparisons positive mean FPS, all target scope incl snapshot >20% reductions, P99 changes within 10% regression threshold. Default enabled. No claims for other renderer performance; this path uses standard Node2D calls, not renderer-specific tessellation.

## Correctness
Initial18 rendered pixel cases exact, final28 exact (9/map including overlap, death, notice, hit flash, melee windup/recovery; 5/map persistent hit timer cases at 0/50/119/121/200ms, one snapshot across15 frames). Final40 checks, repeat8, initial28. Standalone native packet unit 11122/11122: 20 nodes, 80 fixed snapshots, 6 fractions (480 frames), exact interpolated points, upper-bound depth equality, alive/hidden, roster child indices and player position, occupied mask, redraw requests 1202 exact reference incl key and hit transitions. Authored default depth state 9326/9326 includes packet actually used and pause/resume/reset release. No changes to AI/attacks/damage. Prior unrelated user edits preserved.

Evidence: report/engine6_evidence/engine6_village_actor_packet_review.json

## Final ordinary active validation
| Map | Previous FPS | Current FPS | P99 ms | Peak bullets |
|---|---:|---:|---:|---:|
| forest | 699.61 | 665.39 | 2.711 | 0 |
| entrance | 883.09 | 837.94 | 2.376 | 2 |
| village | 667.41 | 601.78 | 4.077 | 2 |
| gate | 890.26 | 689.02 | 2.865 | 9 |
| courtyard | 855.91 | 798.40 | 2.300 | 16 |
| hall | 902.00 | 843.95 | 2.214 | 13 |
| boss1 | 663.23 | 624.12 | 3.752 | 525 |
| boss2 | 696.32 | 587.61 | 4.022 | 117 |

1385/1385 rendered checks, 8/8 complete, mean 706.03 FPS, 2/8 >=800, zero measured frames >16.67ms. Several non-civilian maps also slower than previous run, boss workload different. Do not attribute global timing changes to actor packet or certify 800 FPS. Exact route/native and canonical render regression gates unchanged, campaign96/96. Historical gate issues: ["boss1: workload mismatch; review or rerun", "boss1: mean_ms regression 6.3%", "boss1: below 800 FPS", "boss2: workload mismatch; review or rerun", "boss2: mean_ms regression 18.5%", "boss2: p99_ms regression 23.0%", "boss2: below 800 FPS", "courtyard: mean_ms regression 7.2%", "courtyard: below 800 FPS", "entrance: mean_ms regression 5.4%", "entrance: p99_ms regression 25.7%", "forest: mean_ms regression 5.1%", "forest: below 800 FPS", "gate: mean_ms regression 29.2%", "gate: p99_ms regression 59.6%", "gate: below 800 FPS", "hall: workload mismatch; review or rerun", "hall: mean_ms regression 6.9%", "village: workload mismatch; review or rerun", "village: mean_ms regression 10.9%", "village: p99_ms regression 18.4%", "village: below 800 FPS"].

Focused noncivilian repeat: gate818.59 (P99 2.167), courtyard826.34 (2.340), hall913.34 (1.997), all360 ticks,18/18 checks. Initial gate/yard below800 did not repeat; gate still below preceding historical890.26, so full performance regression not ruled out. Retain verified matched village improvement; no causal historical comparison.

## Next
Profile static prop and background rendering submission costs, common stage-owned geometry/texture batches with exact order and alpha; then forest, memory/loading, dependency/arena modularization, shared content registry, stress and final800 FPS. No package export or large battle stress this step.

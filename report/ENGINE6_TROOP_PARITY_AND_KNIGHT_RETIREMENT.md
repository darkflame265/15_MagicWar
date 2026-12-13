# Engine 6 troop presentation and retired knight passive
2026-12-12. Local changes on top of uncommitted native Hall/common entry/FX restoration. Preserve unrelated user edits. User explicitly deleted knight Iron Will; this supersedes historical restoration instructions.

## Retired knight passive
Removed native and script trigger, immunity/stun clear, timer/state, visual tint/ground/overhead effects, sound node/cue, inspection skill, and bridge state. Full normal damage and Q stun below half HP tested. Whirl, thrust and pursuit dash unchanged. Native event slot20 remains unused for stable historical telemetry; former duel packet slot is reserved zero and rejects nonzero, not a gameplay feature. Roster output removes old two fields. New presentation revision2 required at native startup; older DLL cannot silently reactivate the skill.

## Visual restoration
Common C++ renderer: actual distance-driven giant walk (80px cycle), windup .43s/recovery .32s/sweep .19s, authored cone arc; knight dash/thrust ghosts based on actual origin and atlas; fall chips and fall transforms, resurrection ground ring/dust/sparks with rising body; royal mage decorative ground circle (not a ward or retired support aura); existing below-unit HP bars with 1.5s damage visibility and always visible below half, original colors and role size. Retained gold healer and jade priest effects. Actual health/damage/cooldowns and native ownership preserved apart from the explicitly removed knight passive. Visual-only fields do not contribute to gameplay checksum.

## Verification
Single-job builds successful; final headless unit FX62/62, rendered80/80 (three exact-pixel pairs for underlay retention, plus targeted beam/ring palette and newly restored movement/transition captures). Strict normal owner129/129, seven maps; native campaign662/662 including script/specialist knight cases; inspection319/319; visual feedback104/104; duel batch1908/1908 including retired-slot rejection; combat audio pass; gate parser8/8. Integrated gate strict owner and real rendered FX now required at 80 checks, full rendered1385/1385. No silent fallback. Initial walk-to-sweep test failed because moving archer fixture did not reliably reach contact; split walk from existing proven cone fixture. First paired profile parse failed inherited rows name; renamed, repeated successfully.

## Matched underlay experiment (candidate OFF)
Retain exact ordered visual packets, including position, pose, progress, tint and region. No time quantization or art reduction. Same physics snapshots and identical fraction schedule, alternating mode order, 500 measured render intervals/mode per map, 1205 checks. Controlled render cost, not ordinary real-time FPS. Reference and candidate use new restored underlay geometry. Three exact pixel pairs. Nonempty reuse distinguishes actual command savings from empty clear avoidance.
| Map | Ref FPS | Retain FPS | Ref P99 ms | Retain P99 ms | Rebuilds ref/retain | Nonempty reuse |
|---|---:|---:|---:|---:|---:|---:|
| hall_a | 735.51 | 750.14 | 2.380 | 2.138 | 500/201 | 299/500 |
| courtyard | 744.38 | 779.25 | 2.223 | 2.203 | 500/0 | 500/500 |
| boss1 | 499.44 | 494.30 | 3.155 | 3.818 | 500/88 | 2/90 |
| village | 588.89 | 584.38 | 2.789 | 2.576 | 500/0 | 0/0 |
| hall_b | 738.10 | 756.73 | 2.301 | 2.212 | 500/201 | 299/500 |

Hall repeat improves ~2.0% and ~2.5%, courtyard ~4.7%. Boss1 P99 3.155->3.818ms and village no nonempty effects. Not accepted globally; candidate remains disabled by default. No map-name exceptions.

## Full map samples after restoration (not matched A/B)
RTX3060Ti, 2560x1440 GL Compatibility, uncapped VSync off, durable HP fixtures. Old baseline workload intentionally changed by removing skill; five workload mismatches remain, no baseline rewrite. Functional checks pass; integrated performance gate exit1, 800 target not achieved.
| Map | FPS | Render CPU ms/frame | Native presentation ms/frame | P99 ms |
|---|---:|---:|---:|---:|
| forest | 682.88 | 0.6873 | 0.0076 | 2.529 |
| entrance | 855.63 | 0.6253 | 0.0115 | 2.212 |
| village | 680.08 | 0.7228 | 0.0118 | 3.195 |
| gate | 820.46 | 0.6313 | 0.0607 | 2.124 |
| courtyard | 633.24 | 0.8319 | 0.1671 | 3.150 |
| hall | 600.62 | 0.9270 | 0.1952 | 3.125 |
| boss1 | 600.99 | 0.8329 | 0.1590 | 3.814 |
| boss2 | 660.96 | 0.7482 | 0.0899 | 3.771 |

## Remaining
Complete per-role visual parity is not certified. New captures verify specific restored effects, not all original pixels or animation timings; remaining audit includes player-shield protected mark, damage danger outline and exact layered overlap, full natural play, mass-rise detail budget and large rosters. No new dedicated boss/village optimization accepted in this turn. Next prioritize matched post-removal replay, common native submission plus boss phase1/Hall, then village prop rendering (do not repeat previously rejected static prop paths). 800 FPS target remains open. No commit/push/export while relevant integrated gate fails.

Native DLL SHA256: 5ba1b6ef649a111babf7b85037d424c5ac370cac4ec7d72f4ee63de4bf1a9c50
Evidence: report/engine6_evidence/engine6_troop_parity_profile.json, engine6_troop_underlay_pair.json, troop_parity_captures/; quiet logs troop_*, retire_knight_*.

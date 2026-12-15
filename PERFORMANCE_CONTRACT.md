# Engine 6 common performance contract

## Baseline
- 083d0de / native build 7a48bf503d400d41, 2560x1440 GL Compatibility, RTX 3060 Ti/i5-12400F, uncapped/VSync off, 2s warmup +30s measure. Immutable descriptive evidence: report/engine6_evidence/engine6_live_checkpoint_083d0de.json. Not a matched-trace reference.
- Current authored seven maps/eight conditions: mean FPS floor 500, next target 650. New content may increase necessary work; identical FPS is not guaranteed. Register new fixed fixtures and workload budgets.
- Each authored stage must assign BattleStage.NativeCombatMode in its setup; registry checks the declared adapter and source assignment. F5/F10 runtime parity verifies the actual adapter. UNSUPPORTED is reserved for non-campaign/diagnostic modes. The duel mode still requires the compatible current boss adapter.
- F5/F10 share production engine/data/render paths; existing civilian/boss adapters and explicit diagnostics are the only existing exceptions.
- Specialist mirror uses campaign_roster_packet (int64 IDs and 16 float64 fields per unit; final field reserved). Preserve exact old roster values, previous positions, timers, role-specific facing, damage event semantics and ordering. Do not add a parallel simulation. Keep packed-vs-row parity in the duel buffer fixture.

## Mandatory reuse
| Feature | Common path | Requirement |
|---|---|---|
| AI/movement/collision | native/independent_battle_* and spatial grids | No independent all-pairs scans, duplicate simulations or map-specific replacement AI |
| Body presentation | native/independent_battle_host.hpp, troop_pose_kernel.hpp | Register role/atlas/pose; preserve position, rotation, depth and attribute retention |
| Health/cooldown | native/campaign_unit_fx.hpp and local info slots | Rebuild only changed geometry; preserve alpha/order/interpolation |
| AA strokes | native/aa_stroke_batch.hpp, ui/combat/aa_stroke_batch.gd | Combine compatible ordered geometry only; verify pixels and cost; rejected candidates stay off. Use aa_circle_geometry.hpp for AA circles; retained CircleRun compares semantic inputs before expanding geometry; use same_lines for adjacent equal-color/width segments and AirStrokeRun for contiguous ordered AA strokes, without crossing another primitive. Retain exact StrokeTriangles commands |
| Projectiles | common native attack path / combat/bullet_field.gd boss buffer | Preserve physics, collision, lifetime, atlas/material, blending and order; only conservative visibility culling; reuse per-projectile incoming direction only inside the same immutable sweep, preserving shield tests and candidate order |
| Environment | BattleStage/FormationCover, world packets and depth owners | Retain unchanged commands, invalidate on view/state/resource/lifecycle change; no per-frame nodes |
| HUD | ui/skill_bar/battle_skill_bar.gd and common HUD | Separate static/dynamic geometry; preserve input and readable appearance |

## Acceptance
1. Run tools/check_engine6_content_contract.py for canonical stage, role and scenario coverage. Registration check is not proof of runtime ownership; retain strict native owner and F5/F10 tests.
2. Preserve historical headless fixed-work/state references and tools/run_engine6_local_gate.py. The gate runs the scale workload and compares it with immutable report/engine6_evidence/engine6_scale_work_reference_v1.json (or run check_engine6_content_contract.py --scale-work <isolated-result.json>). Do not silently relax thresholds or hide failures. For actual content changes register the new workload explicitly instead of misclassifying it as the same trace.
3. tools/check_engine6_performance.py --fixed-trace compares two matched visits, exact traces and environment; >5% mean or >10% P99 deterioration fails. Report floor/target independently; unmatched live workloads are descriptive only.
4. Verify rendered A/A stability and A/B pixels for overlap, visibility edges, zoom, state change and transition; unexplained visual differences or demonstrated cost regression block default activation. No quality reductions to hit FPS.
5. Scalability cases in tools/engine6_content_contract.json define 50/100/200/500/1000 units and 100/500/1000/3000/5000 projectiles. Measure independent axes and mixed load; count candidates, submissions, allocations, buffers, costs per unit and memory lifecycle. Planned workload is not a certified capacity.
6. New skills must use shared visual/projectile types and registered stage/role paths. Register new types with game-state, visual and load fixtures. Retain the original evidence and record the actual exercised content.
7. Fixed traces seed the boss before pre-import deployment and use existing deterministic route/escape operation budgets in the fixture only. Schema v5 additionally seeds the recruitment session before stage setup (civilian warning RNG dependency); keep v4 and older references immutable and do not compare different schemas as identical work. Same-build timing variation remains a gate failure, not a reason to relax thresholds.
8. Rendered tests only with explicit permission under AGENTS.md; quick headless structural checks do not imply GPU acceptance.

- Measurement contract: render_lines is submitted single/multiline API command count (v1); line_segments_submitted and multiline_commands_submitted separately measure constituent straight segments and batch submissions. Never sum segments as draw commands. Fixed-work fixtures seed recruitment session before stage construction. Keep historical references unchanged; mismatched workloads fail comparison, and a current repeat pass is not historical or release certification.

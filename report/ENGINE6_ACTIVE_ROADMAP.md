# Engine 6 revised priorities and offline performance audit
Base bccabba. User explicitly requested the revised roadmap and reactivated DBD/concurrent gameplay mode. This checkpoint is offline analysis only: no Godot launch, FPS/CPU/GPU/VRAM benchmark, live telemetry, game/process detection, native build, stress, export, archive or asset cleanup. Only small Python tests and existing committed JSON reads. Normal mode requires explicit user release.

## Already delivered / no automatic repeat
- Stage-owned art and collision mask lifetime: abe9c1f, f51b390, 74dfb3e. Cumulative 203.35 MiB renderer texture reduction versus pinned-all control, not OS VRAM or incremental saving. Resident atlas release b3488ea: 64 MiB same-state monitor reduction. Storage audit a2c5fde moved historical data and pruned regenerable cache, project 8.274 -> 2.706 GiB then; archive on same drive not freed disk.
- Campaign transition isolation ba05465, resource lifecycle 31 paths verified; actual cold/warm transition latency still not fully isolated. Legacy options extraction 4c5097f, dependency separation 6a60ef4, scalability policy c0aa8bd. Do not reopen generic RAM/VRAM, loading, unused assets, arena refactoring or registry tasks without a specific remaining issue.
- Forest retained player and traveler stable buckets 5325b38/24ffea0/74dfb3e. Native wall/touched/sparse and wall-list reuse accepted in 4b84aae. Extended terrain grid/prepared edges and fair queue remain off. Shield mesh 55e429a and native village actor packet e882543 accepted. Last village preparation/static prop candidates c8f8a18/bccabba rejected or pending; do not reimplement unchanged. No new production feature or algorithm toggles this checkpoint.

## P0: isolate measurement variance (partly resolved, cause still unknown)
Offline tool tools/audit_engine6_saved_performance.py groups historical fixed replay visits by full stored trace arrays, hash, initial state and schedule fields, not hash alone. Validates complete scenario pairs and renderer metadata. Focused 3-map repeats are explicitly recognized as intentionally incomplete full campaigns, not silently accepted as full gate evidence. The historical fixed diagnostic is not ordinary real-time FPS or exhaustive visual parity.
| Scenario | Matching groups | Min-max FPS within each group |
|---|---:|---:|
| forest | 1 | 548.46-729.15 (n=4) |
| entrance | 1 | 548.90-854.32 (n=4) |
| village | 3 | 599.99-599.99 (n=1), 515.69-598.51 (n=2), 675.74-675.74 (n=1) |
| gate | 1 | 764.15-869.52 (n=4) |
| courtyard | 1 | 778.38-861.10 (n=4) |
| hall | 1 | 812.48-909.94 (n=4) |
| boss1 | 1 | 547.08-671.15 (n=4) |
| boss2 | 1 | 623.01-688.79 (n=4) |

Seven maps have four matching sampled traces, village has three distinct groups. Forest spread 32.9%, entrance 55.6%; draw-call means identical within groups. Historical GPU clocks/temperatures retained, device-wide counters cannot establish causality. Same-build focused repeat comparison: packet-era gate689.02->818.59, yard798.40->826.34, hall843.95->913.34 with matching recorded workload metadata, not full traces. Thus cross-run variance exists even outside candidate maps. Cannot conclude clock, thermal, allocation, OS contention or driver-state cause.
- Gate correction: mismatch still fails, but do not label unmatched renderer/workload rows as measured regressions. Include shots and recorded HP/boss HP when available. 800 FPS target remains independent. Same metadata is necessary, not proof of equality. Old evidence untouched; old textual issue counts remain historical.
- Known replay limitations: original fixed replay does not control civilian wall-clock route budgets; later post-operation matched replay uses deterministic fixture budgets and expanded civilian/bullet data, but its all-on mode includes rejected terrain switches. Village depth prepare also reads actual process delta for fade unless fixture override is set. Do not reuse those old settings as production acceptance. After explicit game-end, use production defaults, fixed fixture-only clock/inputs and explicit fade delta; record full relevant state/visual signatures and warmup/visit order. Compare fresh-stage and sequential-route visits with identical workload; use paired alternating order and independent process repeats. Historical device telemetry is diagnostic only. Do not change production scheduling to make benchmarks match. Require identical traces, comparable samples and render context before causally comparing times; if not, classify unmatched and report why.

## P1: remaining measured costs (historical latest ordinary full-map run e882543)
Normalized by display-frame sample count; nested CPU and GPU scopes overlap and must not be summed. 800 FPS requires 1.25ms average. Actual current bccabba has not been remeasured; static candidates off. These ranks guide investigation, not claim savings.
| Map | FPS | Frame ms | Gap to 1.25ms | Render CPU | Render GPU | Process CPU | Physics total | Native step |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| forest | 665.39 | 1.503 | 0.253 | 0.7051 | 0.5241 | 0.1006 | 0.0293 | 0.0030 |
| entrance | 837.94 | 1.193 | 0.000 | 0.6388 | 0.5148 | 0.1663 | 0.0343 | 0.0029 |
| village | 601.78 | 1.662 | 0.412 | 0.7773 | 0.5435 | 0.3029 | 0.1354 | 0.0048 |
| gate | 689.02 | 1.451 | 0.201 | 0.7481 | 0.6071 | 0.1178 | 0.0144 | 0.0055 |
| courtyard | 798.40 | 1.253 | 0.003 | 0.6733 | 0.5423 | 0.1099 | 0.0120 | 0.0044 |
| hall | 843.95 | 1.185 | 0.000 | 0.6641 | 0.5289 | 0.1385 | 0.0118 | 0.0049 |
| boss1 | 624.12 | 1.602 | 0.352 | 0.8453 | 0.5517 | 0.1923 | 0.1158 | 0.0000 |
| boss2 | 587.61 | 1.702 | 0.452 | 0.8331 | 0.5995 | 0.1926 | 0.1347 | 0.0000 |

Render-server CPU is the largest listed scope on all 8 maps (0.639..0.845ms/display frame); GPU second (0.515..0.608ms). Common simulation is not the first target for the recorded rosters; boss-specific native projectile work remains separately measurable. Forest depth split .2171, village prop preparation .1411, actor preparation .0601 after accepted native packet. These map-specific costs merit work only with evidence of a new algorithmic opportunity. Do not repeat previously rejected caches/mesh variants.

## Single active roadmap (supersedes historical pending lists)

P0a: native Hall ownership restored in normal mode after explicit DBD release. Fresh single-job DLL build, focused native300/300, opt-in actual route101/101, strict default route109/109 with seven native owners, F10 Hall55/55. No stage-long script fallback; no default muster. Common native portal draw retention enabled after repeated identical-state 574->821 and 552->773 FPS and five exact pixel pairs, 573/573. Full active Hall sample 682 FPS, all-eight rendered fixture 1385 checks passes but historical workload comparison fails eight rows. Keep release blocked; natural full battle, mouth congestion and separate preparation/active/settle FPS remain important. See ENGINE6_HALL_NATIVE_RESTORATION.md. Next validate shared immediate boundary release for other ordinary maps before expanding; preserve boss specialist behavior.

1. P0 variance isolation: offline audit and gate classification done; normal-mode controlled replay still pending. During DBD, only static analysis and bounded operation/functional checks if relevant. Stop at the boundary rather than fabricate timing results.
2. P1 common remaining bottlenecks: map comparison above done from saved evidence. Next inspect common retained canvas/renderer submission, per-layer command/visibility/update counts and native presentation bridge, only where actual duplicated work is demonstrated. Preserve all prior accepted algorithms; no scene/art reduction or speculative microvariants. During DBD prefer read-only code and exact command counters, candidate switches off until allowed real performance and pixels.
3. P2 scale check: existing earlier endurance evidence is historical; current build needs fixed workload scaling and later actual rendered stress. No large runs while DBD active.
4. P3 target gate: every map and both boss phases, repeated matched normal-play measurements, 800 FPS target and regression gate. Distinguish actual gameplay FPS from isolated render intervals. No averaging away slow maps.
5. P4 release: current DLL/PCK/EXE consistency, full route smoke, packaging audit and manual play acceptance. Previous package historical; no export during DBD.
6. P5 new maps/units/story: reuse common systems; explicit ownership and test registration. Further RAM/VRAM, loading, cleanup or modularization only when concrete reproducible problems emerge.

## Verification
New offline audit tests 10/10; existing performance gate expanded tests 8/8; all read from committed historical evidence or tiny synthetic fixtures. Initial offline parser rejected intentional 3-map repeat because full-campaign complete=false; corrected to require regression_repeat=true, failed=false, rendered_failed=false and exactly gate/courtyard/hall. No live data collected. No gameplay or native binaries changed.
Evidence: report/engine6_evidence/engine6_saved_performance_audit.json

Current update: ordinary-map shared immediate native release applied and strict owner gate passes. Remaining: matched performance baseline review, Hall full-duration natural release/clear, forest P99, boss/village rendering costs. See ENGINE6_COMMON_IMMEDIATE_ENTRY_AND_NOISE.md.

Current P0: user-observed unit FX gaps restored natively, actual rendered FX36/36, strict owners7/7, Hall long68/68 with full62 at9.78s (not natural win). P0 remaining full per-role visual parity; then matched common native FX submission optimization (Hall/courtyard/boss), boss and village rendering, forest tail, fixed replay and 800 FPS. Full rendered1385/1385 but comparison gate fails9 issues. See ENGINE6_NATIVE_UNIT_FX_RESTORATION.md.

Current P0 update: Iron Will explicitly retired; never restore. Targeted giant/knight/fall/rise/health visual restoration applied and built, actual FX80/80. Full parity still requires protected mark/danger outline/order and manual/scaling validation. Underlay experiment improved Hall/courtyard but boss P99 worse; default OFF. Remaining P1 matched common submission and boss/Hall/village, P2 fixed workload replay and all-map800; full rendered1385/1385, integrated comparison5 workload mismatches. See ENGINE6_TROOP_PARITY_AND_KNIGHT_RETIREMENT.md.

Current P0: protected mark and damage danger restored; FX246/246, strict owner7/7. Default integrated performance gate fails10 (3 workload mismatches + 7 regressions); reproduce matched performance before release. New arc, boss plan, prepared/adaptive pose experiments OFF. P1 render-server submissions/overlay and boss projectile batches, Hall/courtyard; village prop prep .1403ms. Full visual overlap/mass-rise and manual play remain open. All-map800 target not achieved. See ENGINE6_VISUAL_PARITY_AND_RENDER_EXPERIMENTS.md.

Measurement-first update: P0 fixed-work gate, Windows thread CPU/cycles, actual native commands and specialist projectile buffer accounting, contended/repeat exact 8 maps, whole-canvas sample completed. Reference engine6_work_cost_reference_v1.json explicit compare passed. P1 boss2/boss1 rectangle commands and projectile payload, Hall/courtyard overlay/submission, village scenery/depth. FPS regression remains unresolved; P2 all-map800 open. See ENGINE6_DETERMINISTIC_WORK_COST.md.

Current P1: compact projectile payload -38.1% boss1/-24.8% boss2, village candidate checks -90.7%/-69.8%, both ON. Rect triangle batch and lazy rings rejected/off. Work v1 preflight pass; strict owner7/7, FX314/314, compact437/437, village9385/9385, full rendered1385/1385. Full FPS gate fails19 (8 below800). Next retained ordered overlay/health commands, projectile grid and resize, Hall/courtyard rendering, village alpha/outline; no historical rebaseline. See ENGINE6_FIXED_WORK_RENDER_OPTIMIZATION.md.

Current user directive: everyday headless fixed-work gate (no DBD status reporting, no FPS judgement). Row-span C++ collision filter ON >=128 shots: boss1 rows246476->121422, boss2 351071->235012, exact fixed traces twice; 24k capacity stress159/159. Health style cache candidate 75% fewer evaluations, exact ordered rectangle inputs63/63, default OFF (mixed cycles, submission count unchanged). Local gate all tests pass; preserve original v1 and cumulative accepted ceiling. Remaining P1 retained overlay submission without order/quality changes, further collision/wall/shield search, Hall/courtyard, village alpha/outline, larger/longer stress; P2 explicit release-only visual/FPS. See ENGINE6_LOCAL_WORK_AND_ROW_SPAN.md.

Latest P1: native wall rows ON (boss1 candidates112750->11630, boss2 117425->2732; inclusive work proxy45327/38439), existing sprite iterator reuse ON (Hall128364->73986, boss1/2 each147840->73997). Exact fixed-work twice, wall parity167/167, local gate passed; no FPS/GPU. Retained overlay commands, shield narrow phase, village alpha/outline/depth, large army stress still open. E redesign proposal only.

Applied approved E radius360, short range visual and automatic early victory recruitment; native owners7/7, recruitment84/84, range23/23. Shield quadratic input reuse boss1 2575/boss2 5969, exact81/81. Full local gate passes original and cumulative fixed work. Remaining: retained overlay, Hall/courtyard, village alpha/outline, large armies, rendered visual review/explicit release only.

Approved victory recruitment implemented: full opening5, role-specific bounded probabilities and first-role guarantee, no army cap. Actual strict route sample5/9/20/24/29/33, 7/7 owners. Local work gate passes, prior accepted reference unchanged. Balance natural campaign before tuning enemies or expanding authored stages. Existing pending CPU optimization tasks remain unchanged.

Latest: independent victory rolls replace bounded quotas, same role rates, first forest/new-role guarantees, actual count/rate HUD, effective rates Army tab and dormant run-local 100% hook. Local gate passed, added focused 96/96 and 100/100 route tests. No change to native workload; balance low/high-roll natural campaign before new maps. Items remain unimplemented.

Latest approved common recruitment rate40 for every eligible role, independent per-corpse rolls retained, no per-role probability configuration, simplified Army UI. Actual sample5/8/19/25/33/40. Full local gate passes; no native work regression. Next natural balance and new-map/unit design; artifacts remain unimplemented.

Latest approved item progression prototype live F5: 23 item definitions, beam/shell/circles/speed I-IV, weighted reward and shop, souls, read-only status, crown100%. No art generation. Full local gate16 groups passed, fixed work unchanged. Remaining: actual UI playtest and balance, physical merchant room/NPC, more item effects (mana/damage), legacy cleanup, new map/unit expansion.

Priority raised: common C++ target acquisition/route defect confirmed in Village A, actual and focused close-hit evidence. UI SVG icon polish implemented, no AI art. Next approved work should implement common local acquisition and graph repair rather than map-specific workaround; retain historical work reference and separately validate intended AI behavior changes.

Latest: shared C++ target recovery enabled, DLL rebuilt. Village A previous 12s targetless sample and close civilian hit reproduced/fixed. 512 stress and full dual gate pass. Remaining: actual playtest, identify other distinct stalls/non-orphan split cells/large-radius route mismatch if reproduced; no FPS claim. UI unchanged this pass; new maps/units after reliability check.

Latest: pre-boss-only optional dimensional exchange implemented, Hall clear only, no Village A shop; direct boss route or G portal to isolated peaceful room, merchant + random librarian/gambler, one-shot services, state preserved. No AI imagery, no new combat owner. Full local gate19 passes. Next actual F5 UI and economy playtest, then approved content/art; keep rare pre-boss policy.

Latest: automatic circular preboss exchange entry and shared gold/violet floor presentation implemented, no art generation. VSync default ON, no new FPS policies. Full local gate20 groups passes, accepted counters unchanged. Next actual visual playtest and approved content.

Latest: soul exchange portal isolated AI-art decal integrated; no other exit redesign, existing preboss auto entry and C++ owner unchanged. Full local gate20 passed. User visual playtest next.

Practice Hall portal fixed: interactive development maps use real item/reward/exchange progression; explicit measurement opt-out only. Practice27/27 and full local gate21 groups passed.

Latest: compact dual rift assets integrated across common exit path, no background change; near labels, ellipse dwell, Hall side-by-side routing, actual walking verified. Full local gate22 passed. Actual GPU visual quality remains user playtest.

Latest: shared portal closed/opening/open/enter lifecycle implemented, .8s opening + .25s dwell, anchored animation, all normal stages and Practice. Local gate23 passes. Visual playtest and new portal rendering cost remain unverified.

Latest: closed/opening labels removed, richer baked portal idle loops and viewport cull integrated. Full local gate23 passes, animation389, fixed work unchanged. Actual visual playtest next; atlas 16fps and added texture memory disclosed.

Latest: natural forward passages and generated dimensional shop door integrated. Fixed gold frame and 60fps baked vortex interior; no background or collision changes. Full local gate23 passes, actual visual playtest remains.

Latest: tall forward passage (Hall110x260) and 20% larger dimensional door applied, all routes verified, full local gate23 passes; actual visual playtest remains.

Latest: Practice key4 max beam loadout implemented via actual item catalog; normal campaign isolated. Full local gate24 passes (shortcut86), native work unchanged.

Latest: fast shared deployment and .5s early victory reserve carry implemented. Native owner preserved; full local gate26 passes. Live Hall congestion remains partially unresolved; new probe costs documented, original fixed comparisons preserved. Larger portal count deferred.

Latest: crisp forward passages and destination heraldry applied, Hall110x500, authored terrain bounds retained; full local gate26 passes. Visual playtest and added marker raster cost remain unverified.

Latest: destination color only (normal mint, boss red), all crest geometry removed; elite/treasure prototype rooms retired, no future work on them unless user requests. Existing exchange and campaign rewards retained. Full local gate26 passes, actual visual check remains.

Latest: single-screen TAB status dashboard implemented, no tabs or scroll; full actual catalog fits ten cards, all seven army roles. Full local gate27 passes, additional HUD/status profiles headless pass; visual playtest remains.

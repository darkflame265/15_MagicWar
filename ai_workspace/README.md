# MagicWar AI Workbench v1

Run from the project root in Windows PowerShell. All commands return one compact JSON result. Use the referenced raw evidence instead of repeatedly reading full logs. The Workbench is a wrapper around verified existing tools, not another game engine.

| Need | Command |
|---|---|
| Resume work | `python tools/ai_workbench.py status` |
| Find code | `python tools/ai_workbench.py inspect present_local_info --limit 15` |
| Review changes | `python tools/ai_workbench.py plan --base HEAD` |
| Search rejected ideas | `python tools/ai_workbench.py history --query cooldown` |
| Fast simulation | `python tools/ai_workbench.py simulate --stage all --ticks 600 --repeat` |
| Prior vs current DLL | `python tools/ai_workbench.py compare-builds --reference ef7f17b --candidate f78cdf6 --stage hall --ticks 600` |
| Matched render | `python tools/ai_workbench.py compare-builds --reference ef7f17b --candidate f78cdf6 --stage hall --rendered` |
| Matched diagnostic switch | `python tools/ai_workbench.py compare-switch --switch hud-outer --stage gate --rendered` |
| Matched active dense control | `python tools/ai_workbench.py dense-match --switch control --rendered` |
| Existing dense optimization comparison | `python tools/ai_workbench.py dense-match --switch info-circle --rendered` |
| Common renderer attribution | `python tools/ai_workbench.py attribute --stage gate-hall --rendered` |
| Dense renderer attribution | `python tools/ai_workbench.py attribute --stage dense1000 --rendered` |
| Active dense 1000 | `python tools/ai_workbench.py dense --rendered` |
| Repeat dense at historical resolution | `python tools/ai_workbench.py dense --resolution 1080p --rendered` |
| Compare historical dense observations | `python tools/ai_workbench.py historical-dense <raw-json-under-performance_reports>` |
| Reproduce full historical revisions | `python tools/ai_workbench.py dense-revisions --revisions c5133b9 18e8f74 HEAD --resolution 1080p --rendered` |
| Selected checks | `python tools/ai_workbench.py verify --case owner --case campaign_practice_parity` |
| Impact-selected checks | `python tools/ai_workbench.py verify --level quick --base HEAD` |
| Detailed bottleneck | `python tools/ai_workbench.py profile --stage hall --seconds 2 --rendered` |
| Short real FPS sample | `python tools/ai_workbench.py live --stage hall --seconds 6 --rendered` |
| Full real FPS sample | `python tools/ai_workbench.py live --stage all --seconds 30 --rendered` |
| Reuse existing evidence | `python tools/ai_workbench.py diagnose performance_reports/pose_submit_20261215/tail.json` |
| Timing and failures | `python tools/ai_workbench.py metrics` |
| Guarded native deployment | `python tools/ai_workbench.py build` |
| Full headless gate | `python tools/ai_workbench.py finalize` |

## Workflow

1. Read status, current blocker and relevant experiment records. Use the quick impact plan; it includes unrelated dirty paths conservatively, so use explicit case selection for scoped edits.
2. Accelerated simulation is fixed 60 Hz, 60-3600 ticks per stage, with a deterministic fixture and durable HP. It does not skip physics; it skips real-time pacing and rendering. A repeat compares every captured tick state, not just final HP. It is not normal-HP playability, human input or GPU evidence.
3. DLL comparison creates an isolated tracked runtime snapshot and copies the existing imported/class cache only when tracked runtime paths are equal. It rejects changed runtime sources between revisions, verifies DLL hashes, alternates A/B/B/A in fresh processes and checks exact tick traces and loaded native build IDs. It never swaps the live DLL. Rendered mode uses the existing 240-tick/4-frame fixed trace and GPU telemetry, not real-time FPS. One stage by default, all stages explicitly selectable. Stream the tracked Git tree directly into a fresh isolated directory; do not store a redundant compressed archive. Keep the sandbox, manifest, raw logs and immutable revision hashes. Record extraction and cache-copy time. The working DLL and tracked runtime are not modified. Do not use this method to compare revisions with different gameplay/asset files.
4. Rendered actions require explicit permission; default validation stays low-priority headless. Profile scope values overlap and are not an automatic causal diagnosis. Short live samples are triage only. Only 8 complete 30-second samples can pass the existing full live floor check. A missed 650 target is reported distinctly from a successful collection. Full headless finalization does not imply GPU, manual-play or release certification.
5. Workbench does not launch background work, edit the model, auto-accept experiments, update pinned baselines, stage unrelated files or push. The AI makes a reviewed decision based on actual evidence and commits only relevant changes after technical verification.
6. Each executing command stores its result and raw logs under performance_reports/ai_workbench/. Failed attempts are retained. Consult metrics for the slowest runs and failure counts; improve the tool when actual measurements justify it. Add curated findings to experiments.json with an existing evidence path, never invent results. Tool modifications require Python unit tests and a relevant real execution. Do not run the full game gate merely for a documentation/tool-only edit.

## Known limits

- First version uses a conservative path-based impact map, not a complete dependency graph.
- Native build and full headless gate reuse guarded existing scripts; no fresh DLL is required for tool-only changes.
- Cross-build timing still requires fresh processes and isolated project copies. A matched fixed render result is not a causal claim about an unmatched live run. Scope medians and within-mode mean spread aid diagnosis; preserve every failed comparison. A targeted repeat that passes does not retroactively convert a failed full run into a pass.
- Same-build switch comparisons use allowlisted diagnostic flags only. They require explicit GUI permission, exact trace coverage, native build identity and captured source hashes; no automatic production flag edit. Dense samples use the existing 1000-unit active fixture with all-visible and revival checks.
- No new optimization of production combat/rendering in this bootstrap; all-map 650 FPS and dense P99 remain open.
- AI self-improvement means versioned tools and documented, measured workflow changes, not autonomous model training.

See RULES.md, capabilities.json, experiments.json and report/AI_WORKBENCH_BOOTSTRAP_20261215.md.


## v1.2 active dense and renderer diagnostics

- `dense-match`: ABBA in one process, fresh 1000-unit native roster per visit, 420 fixed 60Hz ticks, 120 warmup ticks, 300 measured presentations. One explicit interpolation fraction per tick; exact state/event trace and all-visible/revival/legacy checks. The control must be evaluated before candidate timing. Supported switches: control, hud-outer, pose-optimizations, info-circle, air-batch, profile, profile-sections. These are diagnostic toggles only; no production flag or DLL change. Match timing and separate raster checks before acceptance. Do not use this fixed P99 to certify the live dense target.
- `attribute`: current production frozen stage/group visibility, local visible-hidden-visible samples, exact restored draw counts and state. Rank by marginal draw calls; CPU/GPU effects have local drift flags, overlapping groups cannot be added. No permanent visibility change. The old historical fixtures retain their default behavior.
- A/B environment summaries include temperature, graphics/memory clocks, GPU utilization and power distributions. Clock/power differences and control spread are descriptive, not automatic causal classification. Keep detailed counters/section profiling separate from acceptance runs. Do not change machine settings.
- Evidence and remaining targets: report/AI_WORKBENCH_DENSE_ATTRIBUTION_20261215.md.

Historical dense comparison reads the pinned 7a0d863 evidence from Git, validates active/all-visible/revival coverage, lists settings/workload differences, hashes both inputs, and reports nested scope deltas. It is descriptive even if settings agree; it cannot certify a cross-version causal regression. Use the 1080p option to remove the resolution confound; retain existing 1440p default and original evidence.

Historical revision sweep imports independent tracked full runtime trees with their own DLL and resource caches, uses the identical diagnostic wrapper, records hashes and failures, and never claims exact cross-version A/B because gameplay state differs. Rendered dense-match now exposes layer-retention and local-info switches and the detailed native section cycle counters when explicitly requested; detailed instrumentation is not acceptance timing. Keep prior defaults unless an optimization passes raster, functional and measured cost validation.

## v1.4 ordered GPU information instancing

- `python tools/ai_workbench.py dense-match --switch gpu-info --rendered`: explicit reference/candidate, same 420-tick trace, records actual GPU frames, unique exact styles, texture uploads/bytes and background uploads; rejects missing candidate coverage. Other dense diagnostic switches explicitly retain the old information path to preserve their reference.
- `python tools/ai_workbench.py dense --rendered` now exercises the production workload-based policy and reports whether the GPU path actually ran. Historical isolated sweeps still use the selected revision's own behavior. Do not overwrite historical performance references.
- Pixel fixtures: `engine6_info_gpu_test.gd` (HP/danger/cooldown, culling, fractional zoom), `engine6_info_gpu_map_test.gd` (8 conditions and 500/1000), `engine6_info_gpu_large_test.gd` (2000/5000 all-visible). Run with the existing guarded rendered runner. The large test is fixed snapshot raster coverage, not live FPS certification.
- Actual production GL Compatibility uses the shared F5/F10 policy at 1000 visible bodies, stays on until below 800, and falls back to exact per-slot rendering on submission failure/2048 unique-style limit. Other backends and headless preserve the original path. See report/ENGINE6_GPU_INFO_BATCH_20261215.md.


## v1.5 silent concurrent-play mode

- Activate using `python tools/ai_workbench.py play-mode on` when the user indicates DBD/concurrent play; status reads the local ignored marker; off only after explicit user notice. It persists across shell/chat invocations. The marker is machine-local, not a Git or game setting.
- run_quiet always supplies --audio-driver Dummy for diagnostic Godot, including rendered mode. No actual audio output is required for state/raster checks; audio-specific acceptance and historical audio-enabled timing are separate workloads. Record QUIET_POLICY in logs. Actual game settings unchanged.
- During concurrent play, Workbench rejects rendered commands, builds, full gates, multi-stage and long simulations before launch. run_quiet independently limits to low-priority headless allowlisted tests/check-only, 15-second child timeout; single stage 60..120 ticks. A concurrent simulation result is functional evidence, not clean timing certification. The guard governs these tool entry points, not arbitrary external programs or direct terminal commands; do not bypass it.
- Work counters and exact traces do not require uncontended GPU timing, but CPU/GPU wall-clock, clocks, cache, scheduling and memory bandwidth do. Do not subtract another application's load or treat a VM/hidden window as hardware isolation. Actual FPS requires clean resource conditions or dedicated equivalent hardware. Offscreen real GPU rendering without a visible window is a next research task, not implemented or certified. No GPU test while concurrent play is active.


## v1.6 deterministic work evidence and replay

Commands:
- work --stage hall --ticks 60: one fixed stage, 60 Hz, one explicit native present per tick, full field view, reference CPU info path. Counts 27 cumulative native submission/geometry counters plus four sampled workload counters. No rendered GPU or timing acceptance; durable-HP fixture, not balance. In concurrent play one stage, 60..120 ticks, bounded child, no build.
- work-replay performance_reports/ai_workbench/<run>/work_evidence.json: rebuild the canonical stage from the pinned fixture seed and tick schedule, compare all recorded state rows, shots, peak and workload protocol. With identical input provenance require equal work counts. This is deterministic recreation, NOT serialization/restoration of full native state, RNG or pending events.
- work-compare <reference> <candidate>: offline, no game launch. Report count differences only for identical recorded traces and workload protocol; unmatched state gives first differing tick and inconclusive, no synthetic FPS. Never treat fewer commands as guaranteed faster GPU.
- work-state <evidence> --tick 30: inspect named saved state fields, no launch. Tick zero is the starting state. A summary, not a full snapshot.
- work --stage hall --ticks 60 --reuse or work-reuse <evidence>: optional reuse of local successful evidence with matching conservative source/DLL/engine metadata fingerprint and file integrity. Index is ignored and machine-local. Misses run fresh (work --reuse) or fail (explicit work-reuse). Always mark reused, not fresh. Git blob IDs for clean inputs, SHA256 for changed/new inputs, installed DLL SHA256; both console launcher and sibling runtime size/mtime. Imported resources and engine binary hash not verified, so evidence reuse is triage only. Conservative false misses after commit are acceptable. Do not reuse performance acceptance measurements.
- impact native/info_gpu_batch.hpp: direct tracked literal references and existing conservative plan. Not a complete dependency graph, dynamic loads/class names and untracked references can be missed.

Measured concurrent-mode case: hall 60 ticks, 2,072 native commands, 113,872 submitted triangle vertices, 600 arc calls, 2,742 pose builds. Fresh/replay matched all 60 recorded rows and 31 work counts, same source fingerprint. 5.225s fresh replay versus 0.357s cached lookup (not faster engine execution). Tool tests cover trace mismatch, invalid work, tamper, stale fingerprint and play limits. Actual GPU offscreen rendering, complete snapshot restoration and isolated-hardware FPS remain unverified; do not attempt during concurrent play. Original production DLL unchanged.

## Engine 7 migration checkpoint 1

- python tools/ai_workbench.py engine7-check: bounded headless native state packet test, allowed in concurrent play. engine7-gpu --rendered: isolated exact body raster gate, blocked in concurrent play, requires explicit rendered permission. No screenshot files; bounded numerical output. GPU shader and native production publisher not yet validated. See report/ENGINE7_RESIDENT_RENDERER_20261215.md.

Engine 7 schema 2 continuation: engine7-check also verifies the isolated consumer against synthetic schema-2 fixtures and reports native_schema2_verified separately. Use engine7-check --require-native after guarded deployment; a legacy DLL must fail that acceptance option. engine7-gpu --rendered now requires native schema 2 and 17 exact raster samples (including zoom/culling/restore/overlap), still blocked while DBD is active. See report/ENGINE7_RESUME_HANDOFF.md.

Engine 7 mixed-body checkpoint: engine7-check --require-native now requires state schema 2 and native draw schema 2 (403 checks when draw header exists). engine7-gpu --rendered has 19 exact shield samples; engine7-mixed-gpu --rendered has 20 exact mixed-body samples including float32 moving-depth transitions and actual hit/fall/grave/raise. Both rendered gates remain blocked in concurrent mode. Production remains Engine 6; no FPS certification. See latest report/ENGINE7_RESUME_HANDOFF.md.

Engine 7 resident FX checkpoint: engine7-mixed-gpu --rendered now requires 26 exact samples (actual attack poses included). engine7-info-gpu --rendered requires 17 exact resident info samples; engine7-projectile-gpu --rendered requires 13 exact arrow/shell/mage projectile samples and fail-closed line/trace tests. All use isolated real GL, bounded hash/count evidence, Dummy audio and concurrent-play guard. Production activation and FPS certification remain false.

Engine 7 AA/warning/ring checkpoint: engine7-projectile-gpu --rendered requires 20 exact samples (actual lines/laser/flame and 2050-row index fixture); engine7-warning-gpu --rendered requires 13 exact combined warning samples (GPU direction lines + retained native cast adapter); engine7-ring-gpu --rendered requires 12 exact team-ring samples. Real GL, bounded hash/count evidence, no FPS certification or production activation. Same concurrent guard.

Engine 7 underlay checkpoint: engine7-underlay-gpu --rendered requires 19 exact samples, including actual threat pulses/settings and interleaved GPU threat + retained native mage/protected/ghost/rise runs. Same-frame no scans/visits/geometry/uploads. Entire underlay GPU residency and production activation are false; bounded run budget and exact raster evidence apply.

Engine 7 underlay AA checkpoint: engine7-underlay-gpu --rendered requires 29 exact samples, including GPU mage/protected arcs, moving/zoom, unbatched restore, tick-prepared native ghost and rise. Entire underlay GPU residency remains false. Existing exact evidence and failed experiments retained.

Engine 7 ghost/rise/cast checkpoint: engine7-underlay-gpu --rendered requires 33 exact samples, default batch path includes all underlay kinds; engine7-warning-gpu --rendered requires 15 exact samples including GPU dynamic mage/priest casts and target cross, same-tick no CPU cast visits/uploads. Unbatched diagnostics remain native. Full scale/production/FPS certification not implied.

Engine 7 air checkpoint: engine7-air-gpu --rendered requires 35 exact samples (GPU slow/stun/burst/fall/sweep/mage charge/escape; ordered native sword/support subset). Full air GPU residency, production activation and FPS certification remain false.

Engine 7 support/weapon checkpoint: engine7-air-gpu --rendered requires 56 exact samples and zero native visits (GPU default air including support, weapons, special actions). Individual layer verification does not certify full composition, scale, production or FPS.

Engine 7 combined checkpoint: engine7-composition-gpu --rendered requires 17 exact samples and admission/fallback/release checks. Current 16/17; protected arc one-pixel precision failure retained as a blocker. engine7-underlay-gpu now requires 35 exact samples including shield envelope. Body cull sidecar separately counted. Production remains Engine 6.

Engine 7 common route diagnostic: engine7-campaign-route --rendered exercises actual F5/F10 forest/gate with --dev-maps --engine7-resident, 4 visits and both body modes. Explicit opt-in only. Indexed HUD and retained instance buffers verified; strict composition remains 16/17 and FPS unverified. Engine 6 default.

Engine 7 ordered topology: engine7-packed-scale --rendered tests 1000/2000/5000 mixed shots and 600 protected mages (7 exact samples). Existing engine7-{projectile,air,underlay,warning}-gpu --rendered --packed forces diagnostic pages; adaptive uses fragmented short spans only. Draw calls are not FPS. Combined strict parity remains 16/17; production Engine 6.

Engine 7 full mixed scale: engine7-mixed-scale --rendered exercises 1000/2000/5000 all-visible bodies and actual mixed effects at 1440p, 6 samples, isolated groups and upload counters; currently 2/6 exact with 6/6 admission. Do not infer FPS from draw counts. Production Engine6 until strict parity/scale/timing acceptance.

Engine7 mixed scale strict raster now 4/6 exact. Optional engine7-mixed-scale --rendered --profile measures bounded matched frozen snapshot CPU/GPU timing (60FPS cap, 24 measured frames per route, memory includes both paths). Not live FPS certification; strict raster failure remains visible. Engine6 default.

Engine7 changing-tick gate: engine7-live-scale --rendered compares isolated host lifetimes, 4 warm +12 measured ticks, 2 fractions per tick, 60Hz cap, matched checksums, new-tick and interpolation timing, memory and transfer counters. 187/187, immutable quad pages eliminate measured projectile mesh churn; not uncapped FPS or raster acceptance. Strict mixed scale4/6 and composition16/17 remain blockers.

Engine7 air triangle stream: adaptive mixed air pages use immutable ordered triangles and RGBA8 schedule; forced --packed air gate exercises shared mesh. engine7-live-scale --rendered now checks no measured air mesh rebuild (190/190), includes schedule bytes. Strict mixed scale4/6 and composition16/17 remain blockers; Engine6 default.

Engine7 compact schedule and info: four triangles per RGBA8 word + R8 topology lookup; exact RGF resident cooldown/background geometry with CPU alpha/color validation. Live scale190/190, 5000 air34.80MB and info15.21MB/12 ticks. Strict scale4/6 and composition16/17 remain blockers. Engine6 default.

Engine7 full scale strict raster6/6 exact with compact exact fixed weapon stroke cache. Optional --precision on engine7-mixed-scale isolates air kinds at mismatching pixels (diagnostic only, restores full output). engine7-campaign-route --rendered now tests all seven maps, fourteen F5/F10 visits,303/303. Small composition16/17 remains blocked and exact warning CPU cost increased vs incomplete candidate. Engine6 default; no FPS certification.

Engine7 current checkpoint: strict mixed6/6 and composition17/17; `engine7-lifecycle --rendered` repeats independent host lifetimes (328/328), `engine7-map-lifecycle --rendered` repeats actual seven F5/F10 entry transitions (339/339). Warmed Godot GPU accounting stable; no actual FPS certification or default activation.

Engine7 actual timing: `compare-switch --switch engine7-resident --stage all --rendered` (strict zero fallback and matched ABBA), `live --resident --stage all --seconds 30 --rendered` (descriptive wall-clock, not fixed trace), `engine7-fallback-trace --stage all --rendered` (separate diagnostics, not timing). Spin entry raster57/57, remaining info moving_combined_hit_offset courtyard/hall; Engine6 default.

# Boss Judgment Beam exact visual/trace optimization (2026-12-13)

## Accepted defaults
- Independently culled, reusable CanvasItems for up to six beam segments. Original geometry, animation, draw order, antialiasing, colors and widths retained. Skip child synchronization when unchanged/inactive. Single/full canvas diagnostic remains available. No C++ ownership, DLL, projectile behavior or balance change.
- Reuse full trace packet only after all staggered rays fully extend and no eligible player barrier exists. Update per-segment age and evaluate damage/cooldown every tick. Partial extension and eligible barriers use original contact path; new casts and interruptions invalidate. Tested and rejected packed geometry cache (626.98 -> 597.89 FPS) and streak batch (632.27 -> 619.14 FPS), both pixel exact, no throughput gain. Removed candidate code.

## Rendered A/B
RTX 3060 Ti, 1920x1080, uncapped/VSync off, same frozen native phase-two scene, 77 allies, same native checksum, 336 frames/mode, alternating AB/BA.
Split canvas: first 596.83 -> 629.00 FPS (+5.39%); repeat 529.75 -> 636.55 (+20.16%, noisy baseline P99 8.001ms). Draw CPU first 0.7274 -> 0.6880ms; repeat 0.6704 -> 0.6663ms. Six exact isolated beam pixel pairs each run, repeat full-world A/B and A/A control exact. No 20% whole-game claim.
Full unblocked trace CPU first 0.04234 -> 0.00730ms (-82.76%); repeat 0.03832 -> 0.006626ms (-82.71%), 880 samples/mode, exact packets.
Dense render repeat: 0/1200/2400 submitted native instances 907.18/893.46/888.21 FPS, static, no collision ticks, 240 frames/count. First valid run mixed. Not reliable bottleneck evidence; not all submitted instances necessarily onscreen. First geometry candidate dense result invalid (native count not published), excluded.
Full uncached search of 77 allies (47 dangerous in fixture) mean 0.435ms repeat, 0.556ms first. Upper-bound repeated search, not cached per-tick native submit cost. Existing goal cache retained.

## Post-activation live smoke
8s each, 77 durable allies: phase 1 average 632.77, beam 613.60, peak 676 bullets; phase 2 average 627.62, beam 510.85, peak 1267 bullets; 480 native ticks each, zero legacy ticks. Frozen direct/reflect control 715.50/669.43 FPS, trace 0.00870/0.00820ms. Prior phase averages 579.23/636.96 and phase-two beam 549.01 are different random combat runs, not causal A/B. No 800 FPS or whole-game certification. Existing editor and other work left unchanged.

## Regression
Integrated current worktree: cache parity 997/997 across both phases, extension, walls, damage cooldown, interruptions/new casts; rebalance 42/42, eight spells 21/21, LORD MAGE zero failures, strict route 177/177, seven native maps. Rendered repeat 24 checks, live 4 checks. Full fixed-work gate not run; remote excludes unrelated dirty changes. No native rebuild needed. Local layer-plan diagnostic flag integration left with existing uncommitted plan.
Reproduce: tools/run_quiet.py --allow-gui --timeout 65 --log performance_reports/quiet/beam_opt.log godot -- --script res://tests/boss_beam_optimization_probe.gd -- --dev-maps
Raw results: report/engine6_evidence/boss_beam_optimization_20261213.json.

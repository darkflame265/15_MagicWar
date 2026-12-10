# Engine 6 Village A / expanded terrain checkpoint

Local date 2026-12-11; reference d099c92. User reported markedly lower Village A FPS. No map resizing, art removal, gameplay rule changes, or legacy removal.

## Implemented
- Multiword static X/Y terrain interval bitsets cover 8-512 edges, retaining original edge order, exact capsule and escape calculations, and safe fallback beyond 512. This covers all seven normal campaign maps (19-180 edges). Maximum range table memory 2 MiB at 128x128 cells and eight words per axis; typical maps smaller.
- Retain immutable ground draw prefix in one arena-owned canvas, with stage invalidation and exactly one ground owner. Village/entrance keep dynamic details and shadows in original order; LordGate static ground uses same policy. Duel tint/awakening remains dynamic. No update-rate reduction for residents or combat.
- Scope civilian standalone navigation walls, skip safely distant separation pairs before square root, stop work effects once at combat transition rather than every tick. Profile specialist prepare/decision/submit/mirror separately from native step.
- Legacy village suite explicitly selects script ownership; completes pending deployment before forced defeat, and leaves exit zone during gate combat so automatic transition does not invalidate its assertions. New native suite uses native damage commands and actual E/exit dispatch, verifies all 5/8/28 recruits, 41 allies into gate, no duplicate E and no premature clear. No safety bypass in production.

## Results
RTX 3060 Ti, GL Compatibility, 2560x1440, uncapped, VSync off. Separate active samples, durable HP/controlled inputs, not matched snapshots or natural-play proof.

| Scene | Prior FPS / new FPS | Prior P99 / new P99 ms | New max ms |
|---|---:|---:|---:|
| Entrance | 479.8 / 532.1 | 3.77 / 3.293 | 5.129 |
| Village A run 1 | 246.5 / 265.9 | 9.995 / 6.518 | 9.952 |
| Village A run 2 | 246.5 / 286.0 | 9.995 / 6.047 | 9.715 |
| Hall | 671.2 / 763.5 | 3.056 / 2.247 | 3.450 |
| Boss phase 2 | 429.7 / 516.4 | 5.2 / 3.86 | 8.275 |
| Compact 5000 | 251.7 / 293.0 | 11.789 / 10.565 | 13.288 |

Village run 2 normalized ms/render frame: world draw 1.4117, render server CPU 1.1603, people draw .5785 (nested world scope), specialist decision .1712, native step .0103. World and civilian rendering dominate, not native core; specialist decision P99 2.163ms/timed tick remains worth investigating. Compact 5000 20s sample vs prior 30s: 0 vs 7 frames above 16.67ms, AI P99 7.86 vs 9.482ms; no universal tail guarantee. Safe landing still blocked for 40 dead allies in compact fixture.

Same frozen checksum full/retained/full: 388.65/397.34/388.25 FPS; P99 4.135/3.709/4.018ms. Ground CPU .02634/.02017/.02644ms per frame; no static re-submission during measured windows. Three captured 1440p frames pixel-identical (3,686,400 pixels). Small isolated gain, not a claim that all world render work is solved.

Same C++ executable d099c92 vs candidate: 192,000 oracle contacts, 15 scenarios, 3420 matching strict ticks. 180-edge 42-unit mean .082927 -> .022935ms (-72.3%); 2000 mean 5.369518 -> 2.121904ms (-60.5%), P99 16.8854 -> 8.7611ms. 512-edge mean 4.271148 -> .702142ms. Existing 48-edge compact mean 4.2908 -> 4.3516ms; P99 17.0382 -> 17.7392ms, so do not claim universal improvement. Compact and spacious mass resurrection counts match; original exact fallback preserved.

## Verification
Native build successful; 59 rendered assertions, 81 native recruitment, 783 partition, legacy village suite zero failures, 10 light suites plus 14 additional headless suites all pass. Live profile hashes/mtime unchanged. Prior legacy fixture first exposed four later failures after fixing deployment; diagnosed fixture standing at automatic exit, corrected without changing gameplay. Captures and logs retained locally. No manual visual/audio/focus or full natural campaign approval. Existing unrelated imports excluded.

## Remaining priorities
1. Retain static props in correct depth order and reuse civilian animation/ring geometry; exact alpha/occlusion and visual comparisons. Measure individual prop, actor, and render-server phases. Do not lower visual quality or FPS cap.
2. Profile specialist route initialization, incremental route query and director tick tails; compare matched fixtures and repeated active 5000 runs. Preserve native/script authority boundaries.
3. Large-battle deployment density and safe landings, not weaker collision.
4. Manual normal-HP full campaign, subjective sound/UI/focus validation.
5. Legacy removal only after parity; final report and repeat stress.

Evidence: engine6_evidence/engine6_village512.json. Logs: performance_reports/quiet/village512_*.log. Images: performance_reports/village512_visual/. Reproduce: tests/engine6_village_focus_profile.gd -- --dev-maps (rendered); tests/engine6_village_recruitment_test.gd (headless default); tools/benchmark_engine6_spatial.py --reference d099c92 --terrain-rich.

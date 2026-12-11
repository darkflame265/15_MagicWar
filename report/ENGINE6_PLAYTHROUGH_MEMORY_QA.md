# Engine 6 playthrough, presentation and memory QA

2026-12-11, base 09389b8. Priorities 14–17. No balance/art changes or legacy deletion.

## Campaign and presentation

Final rendered controlled fixture: all seven maps, actual exit dispatch, recruitment, resurrection, boss awakening/phase II/victory, status UI. 118/118 assertions, 19 captures. Forced damage and relocation to exit centers are fixture-only; not a natural win. Initial rendered bot stopped at forest line-of-sight. Improved exploratory bot cleared five maps using real damage and normal HP (20/19/19/13/11; hall death at 240 ticks). Review found early native E calls bypassed ordinary civilian-stage input gating. This is not legal normal-play parity. Corrected bot excludes early E, clears forest, stops entrance at 5400 ticks with 1/8 enemies alive, HP18, no living allies, on native headless, script-sweep control and final GUI. Headless forest/entrance traces match; GUI position slightly differs. This is unresolved bot navigation/combat, not established game defect. Separate boss normal-HP practice: native defeat 1626 ticks, boss HP408; script control defeat 1767 ticks, boss HP305; earlier exploratory trial 1978 ticks, HP338. Different trajectories, not deterministic boss parity. Actual defeat/restart checks pass. Script invokes gameplay methods directly and relocates to exit centers; full human play still needed.

Nine rendered cue streams bounded nonzero PCM, no loops; playback starts/ends, weapon retrigger guarded, stop/reset clears state. Cooldown, civilian life/melee, special visuals, health/common HUD, cache and status tests pass. Route montage inspected. Subjective audio/animation, physical focus/IME and manual balance not certified. Deliberately disabled native unit inspection remains disabled.

## Memory

1080p GL RTX3060Ti cap120. Three repeated compact 5000 runs, 60 active ticks per repeat after setup; two repeats of entrance, village, hall, boss. All tracked old references released at 11 reset points in each of two rendered processes. First process 308 nodes/3486 objects/251 resources/26263316 buffer bytes at each 5000 reset. Final DLL 308/3489/251/34776148 at all three resets; active buffer35692336 each. Final static reset bytes 228661782 to 228669574 (+7792); after eight map repeats final reset buffer34872964, objects3480; arena free nodes2. No monotonic object/buffer growth within repeated 5000 fixtures, small allocation variation. Different baseline allocator/buffer levels between processes; not a causal regression comparison or OS working-set/long-run leak proof. Earlier 1440p uncapped high-buffer condition not retested under matching settings.

## Native footprint sweep

Batch same GDScript grid candidates, footprint order, Rect2 sweep bounds, Godot endpoint containment and original contact kernel. Standalone wall rules and fallback unchanged. Build profile adds Geometry2D; first build lacked generated header, corrected build succeeded. 36576 visibility queries plus route assertions, 36857/36857 total; zero-length, boundary and 40 blocked authored village routes. A/B/B/A total route times control 121095/120374 us vs native 107474/107149 us (~11.1% average reduction), calls 101/101 vs 95/97, max 1468/1433 vs 1731/1412 us. Worst tail not consistently better. Entrance visibility 23955/23905 -> 21621/21707 us; village 27913/27660 -> 23156/26136; hall 9500/13140 -> 9096/10982. No full-game FPS claim. Preparation retention and live worst tail deferred.

## Regression and remaining gates

10 light +17 additional headless suites passed; default route 96, campaign 515, lifecycle 33, recruitment 81, depth state 5937, render partition 783, deployment 1126, route deadline 131, status 66. Initial recruitment invocation used incompatible development map flags; default invocation passed. Isolated light checks confirmed live profile hashes and timestamps unchanged. 1000/2000 active stress 360 ticks, E revival, zero legacy ticks. Existing unrelated import modifications untouched.

Next: normal human campaign and entrance bot/targeting diagnosis; subjective sound/UI/animation and focus review; matched long-duration memory and uncapped tail if needed. Then legacy removal after parity and final benchmark. Do not alter balance on bot result alone.

Reproduce: tests/engine6_playthrough_memory.gd -- --dev-maps (GUI), or --dev-maps --natural-only (headless), optional --script-sweep-control; tests/engine6_footprint_sweep_test.gd -- --dev-maps. JSON report/engine6_evidence/engine6_playthrough_memory.json. Logs performance_reports/quiet/playthrough_*.log and qa_*.log. Images performance_reports/playthrough_memory_visual/.

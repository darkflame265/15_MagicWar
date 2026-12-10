# Engine 6 campaign input / route checkpoint (DBD concurrent mode)

Reference: d0c88eb. User requested code work plus lightweight headless checks only. No GUI, FPS/CPU/GPU/frame-time benchmark, large-roster stress, or native build ran. All later functional checks used the opt-in below-normal runner. The first small baseline test predates the new flag. No claim about DBD frame rate.

## Implemented
- R in native ordinary campaign previously used an unreachable current-map retry branch. Restore existing R behavior through one shared native/legacy helper: fresh forest for ordinary campaign, selected development map reset, Lord duel practice retry. No change to pause-confirmation rules, defeat reward or stage-clear rules. Echo ignored; old native owner freed.
- Reject Alt+Tab before plain TAB in arena and open status menu; clear unfinished inspection chord. Ordinary TAB still opens/closes status. Do not re-enable intentionally disabled native inspection.
- Share F9 modifier handling across both owners: Ctrl+F9 changes battle-debug overlay only; ordinary F9 retains FPS preference handling; Shift+F9 remains ignored. No change to dash behavior.
- tools/run_quiet.py --low-priority launches Windows child processes with BELOW_NORMAL_PRIORITY_CLASS plus CREATE_NO_WINDOW, rejects --allow-gui in that mode, defaults build jobs to 1 (normal default remains 4; explicit --jobs supported). Probe reported priority class 16384 and console handle 0. First probe incorrectly omitted ctypes HANDLE types; corrected probe passed. No CPU cap or guarantee of zero interference. No compile required for these script/tool changes.
- Extended default F5 route fixture to exercise actual exit dispatcher instead of direct map transition calls: short dwell, departure/reset, re-entry, pause/reset, resume, sustained dwell and destination closed exit at all six transitions. It uses scripted kills/E and teleports to exit regions, not normal human play or balance validation. Seven ordinary maps and boss native adapter reached.

## Verification
- Baseline new fixture: 22 assertions, seven failures (Alt+Tab and R restart). Fixed initial fixture 22/22. Additional Ctrl+F9 baseline failure in dash suite; fixed final new fixture 25/25 and dash suite 67/67.
- Isolated profile save, replacement, roundtrip, disabled practice write and pending-file cleanup passed using unique test-only path; existing campaign gold/profile not modified.
- Note on unintended settings side effect: the pre-fix Ctrl+F9 dash test invoked the old FPS persistence path and rewrote the live MagicWar settings.cfg once. Timestamp matched the failed test log. Restored the known previous show_fps flag (true), preserved a post-write copy in the local temp directory; exact pre-test dash_direction cannot be independently reconstructed because the test temporarily set last_move. No DBD settings accessed. Fixed subsequent tests avoid that write. No production save format change. Future automated checks should isolate settings paths before exercising persistent hotkeys.
- Two initial dev-map tests were invoked without the required --engine5-playtest flag and hit missing menu script errors; rerun with correct flag passed. Final six counted suites have zero script/engine errors. Exit zone unit suite passed separately. No full suite or actual display tests in this mode.
  - input_profile: 25/25
  - default_route: 96/96
  - dash_direction: 67/67
  - common_hud: 74/74
  - special_encounters: 21/21
  - unit_inspection: 34/34

Total counted assertions 317/317 plus the standalone exit zone suite. Existing two unrelated import modifications preserved.

## Deferred priority
1. Continue small functional regressions and save/settings-test isolation; inspect active-vs-retired dependency inventory without removing rollback.
2. When DBD is closed: actual ordinary-HP seven-map full playthrough, R and Alt+Tab focus validation, audio/animation/HUD review.
3. Matched real frame-time and boss/ordinary-map spikes; large-roster 5000 stress and density planning.
4. Only after full parity: remove proven obsolete engine paths with regression checks; final measurements/report and Git checkpoint.

Evidence: engine6_evidence/engine6_dbd_campaign_input.json; local ignored quiet/dbd_*.log.

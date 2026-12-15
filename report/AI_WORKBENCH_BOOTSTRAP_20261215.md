# AI Workbench bootstrap (2026-12-15)

Parent f78cdf6; deployed native build a9730fea1973b9e8 unchanged. Production C++/GDScript, assets, settings and references unchanged. This task builds the development environment rather than adding speculative optimizations.

## Implemented

One CLI, compact JSON with execution timing, safe wrappers around existing guarded build and gate, conservative path-based test selection, literal tracked-code search, fixed-tick accelerated headless diagnostic, isolated DLL comparison (ABBA), bounded target-stage live and detailed profile collection, automatic descriptive scope extraction, curated evidence-backed experiment index, timing/failure/slowest-run metrics. Runtime outputs are under performance_reports/ai_workbench. Production saves and editor untouched.

## Actual validation

- Python tests 12/12. Tool tests include exact trace rejection, missing telemetry, regression thresholds, invalid coverage, archive escape, scope summary and empty live rows.
- 8 scenarios x600 physics ticks (80 seconds game time) in 7.700 seconds including process startup/setup; reverse pass 7.975 seconds; 15.715 seconds combined. All eight start states and all 4800 sampled tick states match across the two runs (9600 total sampled states, 26 checks per pass). Effective single-pass 10.39x; 90.375% less elapsed time than 80 seconds of pacing. Not rendered FPS or normal-HP balance.
- Prior ef7f17b (a030f0f1a2cff5f8) vs f78cdf6 (a9730fea1973b9e8): four fresh headless DLL visits, hall 600 ticks each, exact traces, 21.081 seconds total including archive and copies. Median headless simulation time -0.48%, descriptive only.
- Same two DLLs, isolated fixed render hall, ABBA, two visits per process (8 visits), exact state/trace and GPU telemetry, 37.169 seconds total. Mean -0.833%, P99 +0.796%, within 5%/10% limits. This does not establish why previous unmatched live FPS fell across maps; all-map comparison and manual gameplay remain pending. Live DLL hash unchanged.
- Quick owner 179/179 and F5/F10 practice parity 121/121, 12.980 seconds. This is not a repeat of the entire 42-suite gate; no game code changed.
- Target hall detailed 2s sample: 9.768 seconds command time, mean 588.33 FPS, RS CPU .834ms vs physics .181ms, native present .298ms. Scope comparison is descriptive, not engine-internal call-stack causality.
- Target hall short 6s sample: 12.084 seconds command time, 579.22 FPS/P99 3.057ms, 500 floor met in this sample, 650 target missed. Not full live certification.
- Initial acceleration attempts exposed a rendered VSync precondition and a legacy counter dictionary mismatch; corrected fixture-only logic. First live collection completed but summary chose empty rows; retained failed result, fixed fallback, added a unit test, reran successfully.
- No full game gate, native rebuild or all-map 30s sample needed for this tool-only task. Existing pinned references and production settings are unchanged.

Raw run paths and compact results: report/engine6_evidence/ai_workbench_bootstrap_20261215.json. The first bootstrap logs are under performance_reports/ai_workbench_bootstrap; other raw evidence paths are in the manifest.

## Remaining work

Use the new workflow to compare all required stages against ef7f17b with matched rendered input before further optimization. Investigate telemetry variation and real rendering cost, then validate new candidates using fast, exact affected-scope checks before the full gate. Avoid full 30s measurements for failed candidates. Improve selection and snapshot preparation using measured tool metrics; current isolated archive/cache copies cost disk space. No claim of 50-80% total development-time reduction yet; only the accelerated simulation speed has been measured against real-time pacing.

# Historical dense regression localization and candidate screening (2026-12-15)

Parent 94a7db6. User authorized rendered investigation following same-resolution and historical comparison plan. All renders use isolated user data, no editor/saves touched. Existing unrelated native header/atlas/UID changes preserved. Production DLL restored to a9730fea1973b9e8 (SHA256 af044249c6f037d736039e3bbbc7ca8bb16b3802ed1803801f35f3084622c619) after rejected candidate. No lasting gameplay or production renderer change.

## Actual historical runtime reproduction

Current live 1080p sample 80.43 FPS, P99 19.610ms, 420 ticks, all-visible 1000, revival completed. Independent full runtime archive/import, same wrapper and identical base fixture SHA256 154466cbbd9adeb3db0f712d639e9bda138853b483b7e5c1b036bcaafea40449. Actual 1080p active combat, 40 forced deaths, revived, 24 shots, 419-420 ticks, all 1000 visible, no culling, no legacy ticks. Each version uses own tracked DLL and independent imported cache. Current live user DLL unchanged by sweep.

| Revision | Mean FPS | Native present ms | Physics ms/tick | P99 ms | Peak bullets |
|---|---:|---:|---:|---:|---:|
| 7a0d863 Dec10 | 426.497 | .2560 | .8541 | 4.633 | 340 |
| c5133b9 Dec13 immediate parent | 459.334 | .2509 | .5815 | 4.078 | 340 |
| 18e8f74 Dec13 restoration checkpoint | 33.312 | 18.1556 | .7611 | 69.922 | 984 |
| 94a7db6 current | 88.980 | 6.3988 | .8306 | 17.758 | 526 |

The immediate parent -> restoration checkpoint is the observed major drop; 18e8f74 includes new campaign_unit_fx.hpp, native feedback, changed combat code and authored data. This is same display/fixture protocol, NOT a matched gameplay state: checksums and bullets differ. No exact per-function causal share or guaranteed 500 FPS current-content target. Current 88.98 vs old 459.33 confirms regression remains at equal resolution; AI physics is not the primary measured increase. A separate early d0c88eb archive failed in second sweep; parent succeeded, so not needed for localization. Stream extractor now drains trailing tar bytes before closing and captures stderr; real d0c88eb full requested tree archive succeeds (778 files, 129436301 bytes). This does not retroactively convert the failed rendered sweep into a pass.

## Native section attribution / existing flags

Current a9730fea1973b9e8 dense ABBA 4x420 exact tick traces, 300 measured presentations per visit. Instrumented B median native present 7.118B cycles; unit traversal 5.588B (~78.5%), local info 2.411B (~33.9%), live unit FX 1.586B (~22.3%), attacks .912B (~12.8%), underlay/rings/warnings .555B (~7.8%), unit pose .259B (~3.6%), body .163B (~2.3%). Nested scope totals, partial accounting, includes timing probes. Detailed profiler A/B mean +11.44%, P99 +13.88%, GPU clock distributions differ; failed timing gate kept, no pure instrumentation causality. Do not sum parent and child scopes.

Local-info existing flag A off/B on: calls 2056.94->719.51, mean 21.808->12.394ms (-43.17%), P99 29.542->16.899ms; exact trace, environment differences, keep existing enabled. Layer retention A off/B on: same calls 719.49, mean 12.407->13.229ms (+6.62%), P99 17.255->19.430 (+12.61%), B repeat spread 6.13%; potential adaptive dense policy only after independent repeat, exact raster, shared workload checks. No production default change. Neither fixed-work test is live FPS.

## Rejected native candidate

Extended existing fixed local cooldown circle packet with exact static grey outline. Distinct reference/candidate cached packets; identical order and dynamic arc. Built and loaded candidate 4fd382e84eb38ddc. Forced-rebuild rendered fixture 151/151, 2398 matching packet uses per mode, same draw commands/vertices/indices. Native cycles 257559248->253231181 (-1.68%). Active matched dense 12.117->12.179ms (+0.51%), P99 15.825->16.812 (+6.24%), RS CPU +5.16%, calls unchanged. Functional quick gate 19740+179+121+852=20892 checks. No meaningful active gain. Rejected; source and installed DLL reverted to parent, patch and candidate test preserved in ignored evidence. No silent default activation, no new whole-game performance claim.

## Applied Workbench changes and next scope

- dense-revisions uses fresh independent runtime/import and 2-4 pinned commits, bounded runs, separate saves, identical wrapper, hashes/coverage/failures; does not reuse mismatched caches or swap live DLL. Captures native sections and adds existing local-info/layer-retention diagnostic switches. Stream archive drains padding, captures actual error.
- Existing tool tests 20/20, actual full historical sweep, matched flag cases and archive recheck. No final full gate/live30/long-duration mixed load or manual gameplay acceptance in this iteration.
- Next: evaluate redesign of dynamic native effect submission (exact reusable geometry/instancing or GPU-backed batches, not simply reducing detail), preserve local info retention, independently validate dynamic layer policy and pixel order, then only accepted changes through full gate/live30 and scale/lifecycle. 650 all maps and dense live P99 <=16.67ms remain open; 500 FPS historical goal aspirational, not certified for current content.

Raw and compact evidence: report/engine6_evidence/ai_workbench_dense_history_v13_20261215.json; original raw logs in listed Workbench folders, including failed runs. Prior performance contract and pinned baselines unchanged.

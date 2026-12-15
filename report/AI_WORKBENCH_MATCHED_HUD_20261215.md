# AI Workbench matched build investigation and common HUD outer stroke batch (2026-12-15)

Parent a22967c; native build a9730fea1973b9e8 unchanged, live DLL SHA256 af044249c6f037d736039e3bbbc7ca8bb16b3802ed1803801f35f3084622c619. Raw experiment paths are in engine6_evidence/ai_workbench_hud_compare_20261215.json.

## Prior DLL investigation

Prior ef7f17b vs f78cdf6, full eight fixed scenarios, four fresh ABBA processes with two visits per scenario, 64 exact matching traces and telemetry. 153.148 seconds total. Original gate result fails (mean +6.880%, P99 +12.986%); all other scenarios within original 5%/10% thresholds. Gate candidate mean within-mode spread 12.504%, equal draw calls 240.729, RS CPU +6.33%, physics +8.11%. Targeted independent gate repeat: 8 exact visits, mean -0.005%, P99 +3.082%, RS CPU +0.569%, draw calls equal. First failure retained; causal regression not reproduced, no rollback. No claim that all unmatched live FPS drops have a resolved cause.

## Common HUD outer batch

Only modern grouped slots with separately retained bases use the candidate. Seven adjacent nonintersecting bevel outlines share existing exact AA tessellation and one retained geometry packet keyed by exact row and colors. Draw all outer outlines before each slot's own selected/alert/flash/cooldown commands; keep inline base and legacy order. No map-specific rule, visual quantization, draw frequency change or gameplay change. Ready flash actually exercised and compared against idle. Isolated GUI checks 34/34; eight state/layout conditions including transparency, shortage, hover, cooldown, visible flash and inline fallback. Retained case 20 fewer canvas calls (idle 87->67, cooldown 114->94); inline fallback 128->128. ABBA 100 draws each, 200 exact geometry hits, mean draw callback 305.925->239.580 us and viewport RS CPU .424785->.370715ms (component measurement). Raw logs performance_reports/ai_workbench_bootstrap/hud_outer_verified_flash.log.

Gate targeted matched ABBA: mean -4.294%, P99 -9.462%, RS CPU -6.127%, calls 240.729->220.729. Full 8-condition matched ABBA: 64 exact traces, 144.337s. First full sample P99 forest +13.694%, village +14.690% exceeded thresholds; not silently reclassified. Independent targeted repeat forest mean -5.307%, P99 -5.360%, RS CPU -8.659%; village mean -6.081%, P99 -8.599%, RS CPU -8.205%. All exact visits with telemetry. Every stage has lower measured RS CPU and canvas calls in the initial full sample; targeted repeated P99 failures did not reproduce. Accepted on precise component parity, consistent call reduction and targeted independent repeats, not a clean full-pass timing certification. Timing variability remains substantial; no causal live-FPS claim.

| Stage | Mean frame change % | P99 change % | RS CPU change % | Ref calls | Candidate calls |
|---|---:|---:|---:|---:|---:|
| boss1 | -0.327 | 4.453 | -2.937 | 281.74 | 261.74 |
| boss2 | -1.265 | 7.795 | -5.054 | 260.33 | 240.34 |
| courtyard | -2.222 | 2.534 | -4.516 | 288.04 | 268.04 |
| entrance | -3.738 | -5.768 | -6.109 | 191.11 | 171.11 |
| forest | 1.147 | 13.694 | -2.928 | 212.19 | 192.19 |
| gate | -5.526 | -7.767 | -7.377 | 240.73 | 220.73 |
| hall | -8.481 | -8.880 | -9.071 | 275.76 | 255.76 |
| village | 1.158 | 14.690 | -2.695 | 237.36 | 217.36 |


## Workbench v1.1
- Stream tracked Git tree directly to fresh isolated project, reject traversal, symlinks and unsupported members; no runtime.zip duplication. Actual targeted gate run prepared 1212 files / 136326151 bytes, extraction 1.518s, cache and DLL .509s, total 2.028s. Old full run retained 132401542-byte compressed archive; old total minus child execution 4.849s is only an approximate overhead comparison, not an isolated controlled timing. Original old evidence retained.
- Add within-mode mean spread and matched physics/RS CPU/GPU/call median comparisons. Strict comparison decisions unchanged. Require two distinct pass indices per stage; track selected same-build diagnostic input hashes. Add explicit allowlisted ABBA compare-switch and dense command. No production DLL changes or automated reference updates.
- Python tool checks 14/14 (actual streamed tree, traversal and symlink rejection).
- Previous live FPS decrease remains unresolved causally; do not repeatedly rerun every failed scenario until it passes. Targeted repeat and all prior failures retained.

## Final gate and actual live measurements

Final Workbench full headless gate: 42/42, 83695 checks, 141.263s. Pinned current and scale references passed; same native work reductions as parent, no new native change. Dense1000: 82.119 FPS, P99 19.779ms, max22.668ms, 419 ticks, all visible, revival complete. P99 target unmet. Previous independent dense sample 80.321/18.484/20.032, no matched causal improvement.
Full 30s per stage live sample: 263.898s command time, 17/17 fixture checks, all 8 >=500 and 6/8 >=650. Gate and hall still miss 650. Existing boss fixture interpolation warning retained. No release or causal FPS certification. Native DLL unchanged.

| Stage | Mean FPS | P99 ms | Max ms | Peak bullets |
|---|---:|---:|---:|---:|
| forest | 756.66 | 2.360 | 4.670 | 0 |
| entrance | 947.20 | 2.052 | 3.696 | 2 |
| village | 693.62 | 4.079 | 7.342 | 2 |
| gate | 637.22 | 2.880 | 4.835 | 7 |
| courtyard | 664.69 | 2.776 | 6.512 | 21 |
| hall | 631.91 | 3.010 | 5.537 | 27 |
| boss1 | 663.77 | 4.476 | 11.544 | 477 |
| boss2 | 674.54 | 4.152 | 8.179 | 1490 |

## Remaining
Prioritize a real active dense fixed-work A/B and rendering-server marginal cost decomposition; no additional speculative caches or repeated full sweeps until a candidate passes quick checks. Investigate high within-mode timing spread with environment telemetry and explicit profiling switches before attributing small differences. Goal 650 FPS across all maps and dense P99 <=16.67ms remains open. Use measured Workbench execution metrics to shorten future selection and comparisons. Manual gameplay verification pending.

# Engine 6 render cache optimization - 2026-12-15
Base 3e66c26. Production changes: indexed native sprite references with validated IDs and original map fallback; exact target-ring style reuse on unchanged simulation clock, attack state and setting; static skill overlay retains existing draw commands at unchanged visual state. Active cooldowns, ready flashes, final clear, hover, shortage, resize and stage transitions keep original refresh semantics. No art, combat, damage, simulation rate, opacity, input, or depth order change. Common F5/F10 path. No scene nodes added.

## Rejected experiment
Per-unit air/sword CanvasItems with local geometry lowered Hall submission counts 16209 -> 6269 and native presentation cycles 186249033 -> 157527301 (360 matched render samples). However whole-frame pixel checks differed in all 20 pairs across Hall, Courtyard and boss phase II; Hall p99 5.040 -> 5.681 ms, repeat 4.395 -> 5.177 ms. Other live layers can contribute to full-frame differences, so no pixel parity certified. Removed candidate code, not activated. Preserve rejected audit evidence.

## Accepted fixed work
Same binary A/B, fixed-route-budget, 240 physics ticks and 960 presentation calls per scenario, all 8 scenarios completed (310 checks each). Sprite hash lookup counts (API calls, not CPU instructions):

| Map | Before | After |
|---|---:|---:|
| Forest | 0 | 0 |
| Entrance | 6727 | 14 |
| Village | 12493 | 34 |
| Gate | 52855 | 121 |
| Courtyard | 64387 | 171 |
| Hall | 78789 | 186 |
| Boss I | 78802 | 164 |
| Boss II | 78802 | 164 |

Target ring style builds gate 2304 -> 576, courtyard 904 -> 226, Hall 124 -> 31 (75% reduction at four fractions/tick). Visual hashes and native render work counters unchanged across all 8, exact complete row and state trace match 7/8. Village escape/route counts and sampled trace differ; exclude from matched simulation conclusions, not attributed to caching. Matched 7-map summed native present cycles 1325275648 -> 1311374180 (~1.05% lower); individual timing mixed, Hall effectively unchanged. No demonstrated whole-game FPS increase; GPU draw calls not reduced by indexed lookup. HUD static 60 refresh requests skipped in controlled fixture; active cooldown and expiry tests pass. HUD actual gameplay FPS impact not measured.

## Technical verification
Fixed work 310+310, HUD size/opacity/static invalidation 242, native targeting/culling/cache rendered 65 (3 exact pixel pairs), strict route 179. Final DLL rebuild preserves old diagnostic lookup semantics; load build 51252253ce439c4e; final headless snapshot 62 and strict route 179 pass. Initial candidate test statistic field and HUD GDScript inferred type errors fixed. No relevant final script errors. All-map full GPU rerun, full campaign gate, village specialist route optimization and dense boss benchmark remain open. No historical performance ceiling overwritten.

Raw A/B and rejected experiment: performance_reports/audit_20261215_3e66c26. Reproduce with tests/engine6_map_operation_profile.gd --dev-maps --work-cost --fixed-route-budget and --snapshot-cache-off for reference. Production features retained. Existing unrelated files preserved.

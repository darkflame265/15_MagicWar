# Engine 6 independent victory recruitment
2026-12-12. User approved independent Bernoulli recruitment, replacing stochastic quota rounding. Production settlement only; native combat owner/DLL unchanged.

## Rules
Per eligible corpse, independent randi_range(0,99)<rate. Role rates unchanged (40/35/35/25/20/15/15). First forest5 guaranteed; first previously unowned role gets one uniformly selected corpse only if all its normal rolls fail. Explicit exceptions to pure independence. Known carried roles and session history retained. Eligible order and per-role/stage deterministic seed retained. Same session and eligible pool reproduce results; relaunch may reroll. No army cap, no new gameplay loop, no change to allied revival, E, damage, rewards, exits or boss. Every eligible opportunity consumed once.
Future rate hook: Arena._recruitment_override_percent defaults -1, reset on new run; settlement passes it to BattleStage.recruitment_override_percent and BattalionBattle.recruitment_percent. Absolute0..100, 100 all eligible, including elites; no item, drop, equipment, inventory or save-system implemented. First-role guarantee remains even at override0. Test-only override exercises actual stage transition.

## UI
Existing victory HUD for 2.5s: new ally count, eligible denominator, actual percentage to one decimal, role breakdown; zero successes explicitly +0/0.0%, zero eligible no percentage (internal -1 sentinel). Army tab footer lists role rates or effective all-role override/opening guarantee, separate from actual results. No modal, no new draw layer. GPU appearance/layout not verified.

## Validation
42,417/42,417 probability checks: 42,000 sample groups, mean and variance against binomial, 200 exact per-corpse RNG stream replays, eligibility, first guarantee, carry, 0/100 and stats. For N28,p40, 1000 samples mean11.239 variance7.065879 range3..19 (observed not hard bound). Initial test-only parse errors due to Variant inference fixed with explicit types. Full local gate passed on production code; additional focused route HUD96/96 and actual 100% override100/100 passed afterward, both added to future gate. Full gate not repeated after test-only additions. Fixed work310/310 twice; original and accepted ceilings unchanged, auxiliary counts equal. Native owner7/7, campaign662/662. No FPS/GPU benchmarking.

| Map | Independent normal route sample |
|---|---:|
| forest | 5 |
| entrance | 7 |
| village | 21 |
| gate | 26 |
| courtyard | 32 |
| hall | 36 |
Actual native forced-defeat route, not natural difficulty test. 100% override test restored prior early roster5/13/41. Independent low-roll example other visit5/6/12, risk of low army growth is intentional; no balancing changes made. F10 still reconstructs historical workload. Older exhaustive script-only full-recruitment fixtures not all migrated/rerun. No native rebuild required, no commit/push/export.
Evidence: engine6_independent_recruitment_gate.json, engine6_independent_recruitment_work.json, engine6_independent_recruitment_routes.json. Logs performance_reports/local_independent_recruit_20261212 and quiet/independent_recruit_*.

Subsequent user-approved change: all role-specific probabilities replaced with one common 40% rate. Independent rolls/guarantees and override preserved. See ENGINE6_COMMON_RECRUITMENT.md.

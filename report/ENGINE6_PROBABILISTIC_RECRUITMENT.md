# Engine 6 probabilistic victory recruitment
2026-12-12. User approved reduced army growth. Local script-only gameplay change; native combat DLL and ownership unchanged.

## Production rules
BattleStage.recruit_fallen_enemies now selects actual eligible defeated enemy records before existing landing/role conversion. Opening forest guaranteed. Afterward probability by recruited role: skeleton40, ranged35, shield35, mage25, cleric20, knight15, giant skeleton15. Traveler maps to skeleton; retired slot remains unavailable. New recruitable roles require an explicit mapping and chance. No maximum army size. Existing ally loss revival/heal, E360/full HP/30s, soul rewards, native handoff, exit policy and boss behavior unchanged.
Bounded stochastic rounding per role: floor(N*p) or ceil(N*p), fractional part is chance to round up. First previously unowned role with eligible corpses guarantees at least one; no extra guarantee every stage. Existing carried allies and acquired-history both count as owned. Partial Fisher-Yates selects distinct actual corpses uniformly within role. All eligible opportunities consumed, including unsuccessful ones; living, escaped/ineligible, already claimed excluded. No new battle-time loop. Independent RNG per stage/role, same eligible pool and route seed reproduce selection. Session seed survives R; fresh process/new session gets fresh seed. Current-map retry retains stage seed/history and next stage index. No persistent anti-reroll across application relaunch, no save format change.
Victory notice uses existing nonmodal HUD for 2.5s (until exit), displays positive gained total and role composition, not failed count. Existing rise FX and exit behavior retained. No new modal panel. F10 development map reconstruction intentionally keeps historical complete roster for workload comparisons, F5 actual progression uses new quotas.

## Actual forced-defeat route, production defaults
| Map | Prior full recruitment | New actual sample |
|---|---:|---:|
| forest | 5 | 5 |
| entrance | 13 | 9 |
| village | 41 | 20 |
| gate | 50 | 24 |
| courtyard | 62 | 29 |
| hall | 77 | 33 |
This is an actual native ownership/clear/transition fixture using injected enemy defeat, not a natural campaign balance playtest. Per-role first guarantee and stochastic rounding cause variation between runs. Authored enemy counts unchanged.

## Validation
All current local gate checks pass, including:
- owner: 129/129
- campaign: 662/662
- sparse_grid: 488/488
- native_operations: 124/124
- row_span_stress: 159/159
- wall_rows: 167/167
- shield_terms: 81/81
- local_raise: 23/23
- recruitment: 90/90
- prob_recruitment: 36152/36152
- health_style: 63/63
- village: 9385/9385
- unit_fx: 143/143
- compact_buffer: 430/430
- Fixed-work 310/310 twice, original and cumulative accepted comparisons pass, zero changes against accepted ceiling. No historical rebaseline. Native seven-owner strict route129/129. New test 36,000 quota samples, 36,152 checks including selection, role mapping, eligibility, first guarantee, opportunity consumption, actual transfer. Initial test-only failures: invalid constant alias and oversized cleric fixture (existing max3 slots); corrected using preload and role-specific squads. Main campaign tests updated to new eligibility/quota and transfer expectations. Older exhaustive full-recruitment script fixtures still need separate migration/revalidation. No FPS/GPU or release certification, no native rebuild needed, no commit/push/export.

## Next balance decisions
Playtest first boss with roughly30-35 allies before altering enemy count, boss HP, or recruitment percentages. New maps should vary formations/mechanics instead of scaling only numbers. User has not authorized new maps/units or other gameplay balance changes.

Subsequent approved change: bounded quotas superseded by independent per-corpse rolls. See ENGINE6_INDEPENDENT_RECRUITMENT.md.

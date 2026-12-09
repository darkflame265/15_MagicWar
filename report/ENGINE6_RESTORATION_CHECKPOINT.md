# Engine 6 restoration checkpoint (2026-12-10)

Baseline: 9d1c475. Native campaign ownership remains exclusive; old engines remain selectable. This is NOT complete feature parity or a default-engine release.

| Priority | Applied / remaining |
|---|---|
| 1 role AI | Knight native whirl (0.40 s windup, 0.28 s active, 95 reach, 7 damage) and thrust (0.60 s windup, 1200 speed, 10 damage, 4 s cooldown). Shared grid candidates and per-attack hit deduplication. Full legacy routing, dodge, iron will, support/ranged tactics and sentry prediction remain. |
| 2 weapons, shield, skills | 1/2/3 laser/volley/flame, native projectile/area damage, RMB mana shield, Q lightning/field stun, E allied grave revival, F blink with on-demand native occupancy. Reuse formation and portal origin validation, mana cost, item speed/damage, basic range upgrades. Exact twin/chain/tracking/beam/shell, shield visuals/contacts, safe staged resurrection placement and crown, other special effects remain. |
| 3 boss | Legacy boss remains an exclusive fallback, not an Engine 6 port. Boss contact and shield regression tests pass. |
| 4 graphics | Native laser/flame traces, player bolt/lightning colors, existing player casting effects and shield rendering. Full animation/telegraph and skill HUD parity remain. |
| 5 progression | Existing soul/item/recruit lifecycle retained. Fix fallen allied undead grave semantics on final handoff, restore at victory, update dormant record on revive. Full upgrade menu and item proc parity remain. |
| 6 checks | Release DLL build; 80 Engine 6 checks pass, actual gate/courtyard/hall legacy ticks zero. See below. |
| 7 default | Held: unsupported features and no full visual/active-skill stress proof. |
| 8 cleanup | Remove unreachable knight from simplified campaign melee branch; keep legacy code and APIs until default migration passes. |

## Performance
Same machine, headless courtyard, durable roster, 2 s warmup, 5 s sample, 60 Hz simulation, 120 FPS pacing. Baseline was rebuilt as a separate Git worktree (original tracked DLL), run after the new measurements. No player attacks in benchmark; does not establish full gameplay or GPU performance.

| Units | Baseline AI mean ms | New AI mean ms | Baseline physics mean ms | New physics mean ms |
|---|---:|---:|---:|---:|
| 200 | 0.296 | 0.311 / 0.341 | 0.379 | 0.409 / 0.450 |
| 1000 | 1.379 | 1.489 | 1.464 | 1.607 |
| 2000 | 2.688 | 2.654 | 2.777 | 2.759 |

All runs ~120 headless FPS (paced). Native legacy_ai_ticks=0. 200/1000 AI cost increased; 2000 marginally decreased. Sample sizes are limited and not proof of no regression. Original and new raw runs under performance_reports/engine6_restoration_baseline and performance_reports/engine6_restoration; compact evidence engine6_evidence/engine6_restoration_comparison.csv.

## Tests
- Native template_release Windows x64 build passed.
- tests/engine6_campaign_test.gd -- --engine5-playtest: 80 checks, zero failures. The initial whirl test used retreating shields; fixed fixture to use ranged units; final passes.
- Gate/courtyard/hall: 50/62/77 units, 61 ticks each, no legacy combat ticks.
- Existing boss projectile contact: 123 checks, pass. Lord mage shield, player shield area, player dash direction (67 checks), knight mobility: pass.
- Existing knight engagement: one blocked-route selection failure. Reproduced unchanged on baseline 9d1c475. Existing player terrain test exits 0 but emits negative Rect2 warnings; same on baseline. No changes to those legacy paths in this checkpoint.
- No interactive F5 visual acceptance or active weapon stress run. Release/default remains blocked.

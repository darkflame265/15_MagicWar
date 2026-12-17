# Weapon balance baseline - 2026-12-17

## AI diagnostics

Run `python tools/weapon_balance.py all --seed 1731 --seconds 10 --samples 1000` in project root. No GUI or real user saves. `dps --scenario single --smoke` is a quick 12-combination probe; `--seed` may repeat for matched random seeds. `--compare <old dps.json>` requires identical scenario, rank, seed and duration keys. Output is a new folder inside performance_reports with JSON, CSV, summaries, per-probe logs, input SHA256s, Git revision, actual loaded native build ID and a complete manifest. Concurrent-play protection is enforced by run_quiet.py. The diagnostic never changes production weapon damage or gameplay input.

Baseline: `performance_reports/weapon_balance/baseline_20261217`, native 57a81aaadcfc1337; 675 rows, 10s measurement after 2s warmup, seed 1731, 60Hz. The real arena attack scheduler calls the actual native projectile/beam host; externally posed unarmored Traveler targets have 100000 HP, no army, guard, terrain, tracking, ricochet or support. Moving target follows a sine curve and aim follows its present position, not predictive aim. Crowd uses ten targets and aims at the primary. This is not boss DPS or actual player performance. All 225 builds per scenario completed without errors.

|Weapon|Single base|Single C2/S2|Single C4/S4|Moving C4/S4|Crowd total C4/S4|
|---|---:|---:|---:|---:|---:|
|Bolt|5.6|26.4|54.6|4.4|54.6|
|Beam I|5.6|6.6|21.0|21.0|21.0|
|Beam II|16.5|19.8|34.8|34.2|34.8|
|Beam III|33.2|40.0|46.8|46.8|46.8|
|Beam IV|55.5|50.0|59.0|59.0|59.0|
|Shell I|2.8|13.2|27.6|2.0|53.3|
|Shell II|2.8|13.2|27.6|2.0|82.8|
|Shell III|5.6|26.4|55.2|4.0|110.4|
|Shell IV|5.6|26.4|55.2|4.0|165.2|

Beam overlap shares cast/pulse damage and target-wide 0.08s cooldown also suppresses separate casts. Beam IV can lose DPS with intermediate speed increases and gains little from maximum circles/speed. Do not simply remove the limit at existing 25 damage/cast. Shell splash works as intended in a clustered group; projectile movement comparison needs guidance and predictive aim fixtures before deciding damage. Next measure actual LordMage duel (guard/phase) and player-vs-legion contribution, add multiple seeds and guided/lead cases, then compare candidate beam damage/cadence/shared-contact policies at equal inputs. Preserve overlapping shield semantics and native/script parity; no new weapon damage or cooldown values shipped in this checkpoint.

## Economy

Uses actual RunItems acquisition and shop functions, not an independently duplicated random model. 1000 seeds per gate/policy/income scenario; 12 conditions, 48 chapter aggregate rows. Future chapters hypothetically repeat current four free rewards + one shop; assumed preboss income 90/150/210 plus 50 boss souls per chapter, carried over; two paid refreshes maximum, weapon-focused purchases and optional guest actions. Not measured campaign income or actual user acquisition rates. At income 150 with focused policy, unrestricted any IV at chapter 1 = 88.4%, all three IV at chapter 2 = 99.3%; gated chapter 1/2 any IV = 0%, chapter 3 all IV = 100%. At chapter 1 gated, 93.4% reach all three II, so consider within-chapter staggered unlock or economy adjustments after actual future route/economy exists. Prices, weights, rewards and shop refresh remain unchanged now. Chapter 1 cap II active, future limits III/IV prepared; full-build Practice shortcut unchanged.

## Verification

Chapter gate 64/64, Practice max 115/115; existing progression 495/497 after updating the stale initial catalog count and using its battle-only startup. Two soul-income assertions (entrance, village) also fail identically with cap disabled in a matched temporary probe. This isolates the chapter gate from those failures; older commit not executed. No native rebuild or actual visual playtest. Keep unrelated native work untouched.

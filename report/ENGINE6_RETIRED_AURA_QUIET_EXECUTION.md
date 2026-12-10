# Engine 6 passive support aura retirement and quiet execution

Baseline: 428d851. User explicitly retired the passive player-centered shield/heal/power auras; this decision supersedes earlier aura parity reports.

- Removed passive aura purchase/equip, profile field, range effect and display, legacy aura application, native aura command and resident aura-only data. Old profile ownership bits 0..2 are ignored and no aura is saved; existing gold and starting weapon bit 3 are preserved, without an unsolicited refund. Starting Weapon remains the sole arsenal card.
- Retain separately cast temporary support state, priests, ordinary troop damage batching, Q stun, personal RMB shield, E resurrection, normal upgrades and unrelated boss presentation. Do not reactivate dormant support skills. No items/relics restored.
- Added tools/run_quiet.py: Windows CREATE_NO_WINDOW for child console process, headless Godot by default, explicit --allow-gui only for render verification, logs and timeout. MCP parent shell visibility is not under this runner's control and desktop focus was not independently observed. No GUI run for this change. One initial log decoding error fixed; initial benchmark missing user argument separator was stopped (only its own matching processes), then rerun with --quit-after and explicit separator. Timeout cleanup is limited to the direct child; no unrelated processes terminated.
- AGENTS.md records the retirement and quiet execution policy. Subsequent work: matched mixed-role current-vs-native combat trace, actual input/stress and performance, remaining maps, bosses, presentation, progression, final rendered verification and F5 switch, then legacy cleanup.

## Verification
Release DLL rebuilt; quiet confirmation exit 0. Native campaign 501/501 headless, compared with prior 509 (retired positive aura tests removed; negative runtime/API and old profile tests added). AI role 45/45, crowd melee 31/31, player shield 13/13, soul economy pass, campaign director 912/912. Director emits same exit-time resource warnings as previously reported (7 RID, 625 objects, 46 resources); no new assertion failures. Full prototype suite and rendered check not run. Prior F5 default unchanged.

## Performance
Five-second courtyard durable roster, headless 60Hz physics, no active player input. Single samples, not a controlled paired A/B.

| Units | Mean AI ms | P95 | P99 | Max | Physics mean | AI >8.33ms |
|---:|---:|---:|---:|---:|---:|---:|
|1000|0.964|1.902|2.412|2.915|1.093|0|
|2000|1.854|3.740|4.753|5.693|1.955|0|

Both provisional mean targets met; actual rendered FPS not measured. Previous 1000/2000 means (multiple runs) 0.900/1.847ms; no performance gain claim. Evidence engine6_evidence/engine6_no_aura.json.

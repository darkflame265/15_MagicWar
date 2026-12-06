# Firewood workstation art contract

Read ../../environment_style_guide.md before changing production assets.
The installed art is reused for all three Village A carpenters.

- firewood_station.webp: lossless RGBA atlas, 768x256, three 256x256 cells.
  Cell 0: intact upright log. Cell 1: split wood. Cell 2: empty stump.
  Keep the ground anchor (0.5, 0.88) fixed across cells.
  Intact log contact UV: (0.5, 59/256). Display size: 28x32 world pixels.
- firewood_station_collision.png: 256x256 ground footprint mask.
- firewood_cargo.webp and ../../units/civilians/firewood_reload.webp: existing hand-attached cargo
  and reload poses. Keep the hand sockets and placement transitions aligned.

VillageA.install_firewood_sites() checks terrain, worker clearance, nearby
workers and shelters. Three independent workstations use a 5.6s loop with
initial delays of 0, 1.8 and 3.6 seconds. The former unassigned smith is a
carpenter at (1730,350), beside the northeastern shed. No additional NPC
is spawned. The two dedicated smiths retain their anvils.

Combat stops work immediately and preserves the environment and dropped
cargo. Missing or invalid worksite art must not enable empty-air swings.
The production resource tests verify all three workstations for 60 seconds.

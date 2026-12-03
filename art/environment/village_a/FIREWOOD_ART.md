# Firewood workstation art contract (pending visual approval)

Read ../../environment_style_guide.md before installing production assets.
No approved firewood station image is currently installed. The game keeps
both carpenters idle during preparation in this state.

Required files in this directory:

- firewood_station.webp: lossless RGBA atlas, 512x256, two 256x256 cells.
  Cell 0: stump with intact upright log. Cell 1: the same stump with split
  wood. Keep the stump and ground contact unchanged between cells.
  The intact log's axe contact is at cell UV (0.5, 0.20); ground anchor at
  (0.5, 0.88). Display rectangle is 28x32 world pixels.
- firewood_station_collision.png: 256x256 RGBA, alpha mask of only the
  physical ground footprint, aligned with both cells. The stump blocks
  movement/projectiles; shadow, roots decoration and log overhang do not.

Use actual approved painted references, not a diagram or placeholder.
Check native resolution, transparent edges, the actual axe blade contact
and depth order at game size before installing these exact filenames.

VillageA.install_firewood_sites() will register each valid worker/site
pair after checking terrain, worker clearance, neighbors and shelters.
Until both files are present, it does not add any worksite or collision.
The test uses in-memory synthetic textures solely to exercise this path.

The current sequence supports a single chop and waits after splitting.
Do not call load_firewood() to loop without a separately verified hand
placement/reload animation. A physical reload pose, tool handling and
contact timing remain to be implemented; no automatic airborne transfer.

# Village entrance stable

Source: isolated AI-painted stable approved for use by the user in chat.
Native source: 1254x1254 RGBA PNG. Trimmed transparent margins, mirrored to
match the nearby cottage, and fitted to a 768x768 transparent cell without
upscaling. The lossless WebP is verified pixel-identical to the edited PNG.

Reference review (actual project art):
- village_a/village_buildings.webp, cell 1: thatch material, warm light,
  roof and wall proportions, relative scale.
- village_a/village_buildings_extra.webp, cell 2: open shed timber posts,
  dark interior, ground contact and oblique view.
- entrance_structures.webp, cell 4: timber and stone detail at map scale.
The generator's internal reference binding could not be independently
verified. The isolated image was accepted by the user and compared with
the actual game assets at their runtime sizes before installation.

Placement: (760,555), draw rectangle 160x140 world pixels. Existing house:
(996,575), 230x208. The stable is a furnished static building, not a
walkable interior. Its footprint is calibrated to the visible post bases
with the obscured rear corners inferred. No new NPC or work behavior.

Verified: same-scale comparison; Godot 1280x720 actual entrance rendering;
ground collision, projectile obstruction, shared 38% opacity, main road
and lower shelter access; actual campaign transition tests. 4K rendering
was not separately captured. The WebP transfer was verified
against SHA-256 before conversion.

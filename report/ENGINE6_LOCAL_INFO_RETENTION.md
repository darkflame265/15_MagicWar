# Engine 6 native local combat information retention ? 2026-12-14

Default ON. Preserve the existing C++ simulation and native body/attack paths.
The previous exact whole-layer retention remains for air effects and warnings.
Combat information (HP bars, danger outlines, priest/mage cooldown rings and
expiry pulses) uses lazily allocated native CanvasItems parented to the existing
UNIT_INFO layer, one per roster slot, ordered by roster index. These are not
scene-tree nodes. The health/cooldown attributes and ring hit-offset determine
local geometry; a changed position updates only the transform. Changed visual
attributes rebuild only that slot. Offscreen/dead/expired information is hidden;
slots are reused and freed with the host. No cadence, size, HP, or simulation
change. Explicit diagnostic set_local_info_retention(false) restores prior
whole-layer path; legacy rect batching/health-style diagnostic flags remain
isolated; roster size >10000 uses the prior path. Stun/slow and other attack FX
remain on the original air-effect path.

## Matched active fixed work

Previous commit 594ab84 with its whole-layer retention ON versus local info ON.
82 units, 180 native physics ticks and 720 native presentation calls per case,
four different interpolation fractions per tick, full-field view. Durable HP and
8 added wounded allies in the wounded scenario; not balance tests. Same input,
simulation and sampled visual hashes and identical visible HP counts for matched
pairs. Two runs in reversed order for Hall cases; final default activation
also reproduced exact submission counts. Cycles include local CanvasItem
transform/property/clear work; no FPS claim.

| Scenario | Draw commands old -> new | Native present cycles old -> new |
|---|---:|---:|
| Hall run 1 | 74972 -> 35144 | 219554140 -> 175023514 |
| Hall run 2 | 74972 -> 35144 | 234940495 -> 182591879 |
| Hall wounded run 1 | 94616 -> 37457 | 225710293 -> 170862428 |
| Hall wounded run 2 | 94616 -> 37457 | 245992542 -> 180231672 |
| Boss phase 2, matched old/final default | 75142 -> 8887 | 132564797 -> 73495219 |

Hall transforms 34843 -> 39440, wounded 34664 -> 43375; matched boss
56079 -> 76700. Local CanvasItems allocated 56/58/52 respectively. Clears
can increase when individual styles change. These are RenderingServer API
submission counts, not actual hardware draw calls. Boss matched pair is one
pair only; other nonmatching boss inputs/traces excluded. The headless default
audit passed 117/117. Full GPU draw/pixel/FPS, high-roster sustained load and
release gate remain unverified. No historical ceilings overwritten.

Final DLL build 5f5828af4c0ac766 installed and loaded in fresh process.
Tests: unit FX 311/311, HP world rectangle/color inputs 113/113,
F5/F10 parity 93/93 across 7 maps, strict owner/route 177/177 (7 native maps).
Existing editor not stopped or manipulated.

Raw audit rows and hashes: engine6_evidence/engine6_local_info_retention_20261214.json.
Local reproduction script and logs: performance_reports/quiet/local_info_audit.gd
and local_info_{old,new,new_repeat,old_repeat,default}.log. Run the script
with tools/run_quiet.py --low-priority, --dev-maps --work-cost --fixed-route-budget;
add --local-info to opt into local candidate or --default-mode to leave default
untouched. No flag explicitly disables local info in this isolated audit.

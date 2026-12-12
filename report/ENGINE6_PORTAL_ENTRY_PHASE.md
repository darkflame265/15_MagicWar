# Legion portal exits and preparation/active presentation boundary
Base 422202b. User DBD mode remains active. Short serial low-priority isolated headless functional checks only. No native rebuild, FPS/CPU/GPU/VRAM benchmark, process detection, rendered capture, stress or export.

## Root cause and common correction
LegionDeployment.stage already hides queued undead and opens configured or generated player-side portals. The actual release solver uses five lanes, forward depths 0/100/200 and bounded collision-safe nearby/alternate samples. Successful units become active immediately at the safe landing, with previous=position; the source rift was drawn only at its authored position. Ordinary Engine6 waits for the complete queue to drain before importing the roster. Hence distant successful landings can read as unrelated pop-in, especially Hall. No evidence of a missing configured Hall portal.
- Preserve exact landing search/order, wave timing, terrain/body clearance, active flags, original portal effect and native import boundary. Record successful source portal (including actual alternate center index), landing, radius and battle clock. Add common compact purple local exit slit at true landing, with short source connection for distant placements, fading over 0.28s. Source and destination culling unchanged for main rifts, local exit drawn only inside grown view. No per-frame unit displacement, new collision, damage, pause or extra activation delay. Stage-local short-lived event list; prune in advance, draw expires final records across import. No full walking animation through a single fixed physical portal; that would require separate collision-safe per-wave movement/ownership work. Current effect requires human visual review after game ends.
- Both original inline and retained background call the same deployment.draw. Disabled empty-background candidate recognizes new live exits so future A/B cannot hide them. Expired/inactive paths skip all new draw commands. Added bounded visual work while deployment active (one polygon, one outline, optional connecting polyline per visible arrival); not a proven FPS improvement.

## Actual authored route release coverage
| Map | Units released | Waves | Max portal-to-landing px |
|---|---:|---:|---:|
| entrance | 5 | 1 | 78.43 |
| village | 13 | 3 | 123.45 |
| gate | 41 | 5 | 142.87 |
| courtyard | 50 | 5 | 203.90 |
| hall | 62 | 7 | 289.39 |
| boss | 77 | 8 | 240.86 |

Forest has no starting undead to release in normal campaign. 248/248 arrival records tied to selected configured/generated portal; final-wave live/expiry/offscreen command checks, alternate-center provenance, no premature native import. Final route 2565/2565 checks. Original 96-check route inherited, normal forward transition/E/recruitment/clear and boss adapter verified. Forced defeat only in fixture; boss checksums/HP differ between repeats, do not claim exact full trace. One intermediate GDScript inference error (untyped arena field grow) fixed with explicit Rect2. Final run exit0; no script errors. No screenshots or subjective visual acceptance.

## Why preparation can be slower than combat
Verified actual lifecycle:
| Map | Prep active / pending | Native active |
|---|---:|---:|
| forest | 5 / 0 | 5 |
| entrance | 8 / 5 | 13 |
| village | 28 / 13 | 41 |
| gate | 9 / 41 | 50 |
| courtyard | 12 / 50 | 62 |
| hall | 15 / 62 | 77 |
| boss | direct deployment | 77 |

_sync_village_depth and _sync_native_world_packets currently require is_instance_valid(_engine6). Until deployment completes they fall back to inline _draw_village_actors/_draw_forest_actors: script roster partition, troop poses/rings, player, scenery fades, ground details. After import the active native army, retained player/shield/world/depth packets and native actor preparation take over where eligible. The preparation path also updates civilian workstations and entry-safe-zone border (five AA polylines); deployment adds rifts and collision-safe release work. Thus less active combat does not guarantee lower render cost. Main portal records are a presentation fix, not a solution to lower preparation FPS. Prior ENGINE6_VILLAGE_PACKET_OPTIMIZATION.md historical frozen prep original Village409.22 FPS/Entrance565.02; prior experimental peaceful cache gave411.80/597.09 but post-defeat settle298.10->263.59 Village and441.03->435.25 entrance; remain OFF. Not current or phase-matched causal measurements. No fresh FPS evidence during DBD.

## Next gated investigation (P0/P1)
1. After explicit gameplay release: same-build fixed-camera repeated phase captures on all seven maps, separate preparation (before combat_started), deployment (pending>0), pre-import gap, native combat, post-clear. Boss starts directly in deployment, measure both combat phases separately. Fixed inputs/effect clock/fade delta and trace, same resolution/renderer/uncapped. Record actual frame distribution, render CPU/GPU, draw calls, physics separate, active/pending/roster and owner, and per-phase script scopes; repeat independently in reverse order. No comparing different phase work as matched A/B. Use exact logical counts while DBD only.
2. Investigate common preparation/settle presentation owner: retain static enemy pose and safe-zone geometry with exact ordering/visibility, reuse accepted native rendering packets where ownership permits, avoid creating a second combat simulation or importing pending units. Validate work/cargo, moving player, portal waves, pause and transition; prior rejected peaceful caches stay disabled. Native per-wave activation or physical emergence is a separate design candidate requiring collision/ownership proof and explicit real visual tests. Do not change AI or landing rules solely to improve FPS.
3. Then remaining shared renderer CPU cost, scale, 800 FPS all phases, package and new content. Verify new portal visual at actual Hall, gate, courtyard and boss before final acceptance.

Evidence: report/engine6_evidence/engine6_portal_entry_phase.json

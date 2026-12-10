# Engine 6 player weapon geometry and portal cadence

Baseline a1dce31. The active campaign BattleWeapons._laser handles Twin Beams as two rays spaced 36 px apart with three hits per ray and a shared hit set. Both _laser and _flame compare terrain against the body contact. The active ArcaneVolley scheduler retains reserved muzzle timing and the ordered Constellation portal queue. Engine 6 previously omitted Twin Beams, did not use terrain as a laser/flame blocker, and drew one new random Constellation offset on every ordinary fire interval.

The Engine 6 native core now resolves Twin Beams as one cast with two traces and shared damage ownership. Laser and flame body hits respect solid terrain. Flame checks the body radius against the ray clamped to the cone edge. Restore the existing ArcaneVolley scheduling and release cancellation in the Engine 6 arena; actual bolt commands still go to the native combat owner. Tests exercise twin overlap, terrain occlusion, and reservation and release of Constellation launches.

Windows release DLL rebuilt. The pre-change DLL failed three weapon assertions. The new campaign suite passes 212/212 in headless and OpenGL Compatibility. AI role optimization 49/49 and boss projectile contact 123/123 passed. No new full-frame or combat performance figure was collected.

Remaining parity includes destructible wall damage, flame visual masking, Arcane Volley beam/shell simulation and targeting effects, player skill and item edge cases, role-level behavior fixtures, civilian combat maps and boss authority, and final presentation checks. The current Engine 6 combat-map gate and F5 default were kept.

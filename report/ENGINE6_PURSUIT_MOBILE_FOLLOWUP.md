# Engine 6 pursuit escort and mobile fire follow-up

Baseline a5940bc. The campaign guard planner already uses the nearest eligible ranged/support ally behind the guard. Preserve that selection and spacing. In Engine 6 use the existing position-based terrain detour toward the selected guard post when detours are enabled, without substituting an unrelated enemy waypoint. No formation or ward was added.

Use the absence of active allied troops to enable player pursuit independently of pursuit detachment membership. Shield and ranged roles use the existing chase speed; ordinary ranged ammunition remains unchanged. For pursuing clerics, choose a rear escort at director review when a treatment order is unavailable, using the campaign's escort roles, 135 px offset and 28 px tolerance. The native treatment candidate score includes the campaign's two-band pursuit-member preference. Exact treatment eligibility, local search order and caster priority remain to be compared.

Rear units can retain an in-progress shot while withdrawing outside projected imminent melee reach, moving at the active campaign's 0.70 factor. Imminent melee still cancels fire. Native projected threat geometry, six-tick review and starting a new shot during retreat still need controlled parity tests. The implementation does not imply full movement/attack equivalence across every map.

Release DLL rebuilt. The old DLL fails the new lone-player moving aim and cleric escort assertions. The rebuilt DLL passes both. Engine 6 campaign 199/199, role optimization 49/49, boss projectile contact 123/123.

Headless courtyard durable roster, 5 seconds, one run per condition. Before values from the preceding guard change on a5940bc. AI milliseconds:

| Units | Before mean / P99 | After mean / P99 |
| --- | --- | --- |
| 1000 | 1.307 / 3.190 | 1.175 / 3.226 |
| 2000 | 2.431 / 5.700 | 2.373 / 4.813 |

No sampled AI tick exceeded 8.33 ms. Rendering FPS was not measured. Next validate guard detours and casualty/rear-fire timing across real campaigns, then standard/giant skeletons, knights, sentries, and healing/revival before player, boss/maps, presentation and progression migration. Switch F5 and remove legacy combat code only after parity and performance validation.

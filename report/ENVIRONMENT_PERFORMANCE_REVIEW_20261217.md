# Environment rendering performance review — 2026-12-17

Current working snapshot: same native DLL in all visits, GL Compatibility, RTX 3060 Ti, 2560x1440, uncapped, 2s warmup and 6s sample. Dummy audio. Isolated copy; production source unchanged. A/B visits ordered A1 B1 B2 A2. A rolls back five environment files to ca90d7f, with forest ground response suppressed (not a full historical forest). B uses current environment files. No deterministic matched trace certification; camera/attack fixture does not exercise all props or player traversal.

| Map | A mean FPS | B mean FPS | FPS change | A P99 ms | B P99 ms | P99 change |
|---|---:|---:|---:|---:|---:|---:|
| forest | 726.47 | 718.05 | -1.16% | 2.683 | 2.604 | -2.93% |
| entrance | 817.58 | 769.18 | -5.92% | 2.563 | 2.880 | +12.35% |
| village | 665.23 | 593.53 | -10.78% | 4.126 | 4.793 | +16.18% |

Village-only diagnostic visits (single sample per configuration; non-additive, timing drift observed):

| Configuration | FPS | P99 ms |
|---|---:|---:|
| C_life_off | 591.06 | 4.902 |
| D_old_prop_path | 584.72 | 5.005 |
| E_current | 559.15 | 5.071 |
| F_map_draw_only | 608.03 | 4.799 |
| G_old_environment | 627.44 | 4.484 |

C hides village life and skips its advance; D restores old depth layer; E current; F current VillageA drawing source with other environment files at old state; G old environment. C/D did not restore baseline on their own. F/G suggests some cost in map drawing, not enough to assign whole regression. Full environment bundle is the reproducible change. All visits reported resident active, zero fallback, zero legacy ticks. B1/D exit warnings: four ObjectDB instances and one resource; C two instances; B2/E no reported warning. No continuous leak diagnosis from exit warnings.

Next: isolate and measure dynamic prop update/key generation and furnace AA circle geometry, retain static world draw packets and skip unchanged/camera-invisible updates; preserve exact raster/order/material/occlusion and simulation. Profile market traversal/peaceful state separately. No quality reduction or production code changes. Evidence: performance_reports/environment_ab_20261217_232159 (manifest, raw logs, JSON visits). Prior 30s current samples 740.29/806.39/627.72 FPS are descriptive, not identical-duration A/B.

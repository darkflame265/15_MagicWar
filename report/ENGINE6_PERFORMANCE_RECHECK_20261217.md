# Performance recheck 2026-12-17

Reference: 92cd00c, DLL 9337f12c40a0685b. Current: db8d1aa plus preserved mixed local changes, DLL 3871a6438de3a967. Real GL Compatibility 2560x1440, RTX 3060 Ti, uncapped, 2s warmup +6s per condition; sequential isolated user data. The reference project was archived from Git, using copied imports; no current source/DLL replacement. Changed content and independent live timing mean descriptive comparisons, not matched certification. Godot editor and other desktop apps remained running.

| Stage | Reference FPS | Current FPS | Delta | P99 reference/current ms |
|---|---:|---:|---:|---:|
| forest | 708.61 | 701.21 | -1.04% | 2.613/2.675 |
| entrance | 879.74 | 768.16 | -12.68% | 2.486/2.997 |
| village | 660.57 | 648.72 | -1.79% | 4.568/4.313 |
| gate | 804.15 | 803.68 | -0.06% | 2.536/2.479 |
| courtyard | 791.24 | 761.95 | -3.70% | 2.781/2.903 |
| hall | 854.24 | 851.13 | -0.36% | 2.596/2.668 |
| boss1 | 691.45 | 648.32 | -6.24% | 5.019/5.237 |
| boss2 | 719.20 | 721.37 | +0.30% | 4.211/4.352 |
| Mean (unweighted) | 763.65 | 738.07 | -3.35% | |

Both full samples: all eight conditions >=500 FPS, no resident fallback or legacy AI. Current village and boss1 narrowly miss 650. Prior 30s mean approximately 825, not same-duration comparison. First current all6 failed forest fixture initialization because arrival is process-driven; seven measured rows preserved, corrected forest 715.68. Before fix entrance reference 898.82/current 696.08, isolated current hints off 873.93/on 685.22. Retaining exact hint canvas commands per physics clock/cull mask: first entrance recheck 823.59, final full sample 768.16. Independent runs vary; residual regression not fully attributed. 50/50 isolated exact GPU raster and reuse checks, content contract pass, strict route 234/234. Corridor test 84/87 both before and after (same three arrival expectation failures); not repaired here. Reference final all6 had four pre-existing ObjectDB leak warnings; current final run no reported errors, not memory certification. Tutorial standalone FPS, RAM/VRAM lifecycle, matched P99 and full 30s performance acceptance not performed.

Evidence: performance_reports/version_live_20261217_212608 (A/B/C/D and E_reference_all6); performance_reports/ai_workbench/20261217_212041_live_0176ef42 (initial failure); 20261217_212328_live_dc3f2709 (forest); 20261217_213248_live_5401c241 (fixed entrance); 20261217_213625_live_52ab9269 (final all6); performance_reports/quiet/world_control_hint_packet_gpu.log and hint_retention_route.log. Existing baseline and failures preserved.

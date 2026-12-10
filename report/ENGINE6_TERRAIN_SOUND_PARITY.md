# Engine 6 map terrain transfer and combat sound

Baseline e9c5cd4. FormationCover.add_footprint already registers each polygon edge in ruins. Engine6Campaign appended the polygon again before copying ruins, which duplicated footprint edges in the native terrain input. Copy the registered ruins once, including standalone terrain such as the closed gate. The scene geometry and normal campaign paths are unchanged.

Reuse existing weapon sound feedback for accepted native laser and flame attacks, matching the current non-volley campaign branch. Reuse the personal shield sound when native projectile interception consumes mana. The existing feedback object retains its cooldowns and sound assets. No new gameplay operations are attached to sound.

Godot campaign checks 204/204 in both headless and OpenGL Compatibility. Actual gate, courtyard and hall checks confirm the number of imported segments and zero duplicate legacy AI ticks. Existing native victory, survivor handoff, and boss fallback assertions passed. GDScript-only change; the release DLL is unchanged. Graphics mode was exercised, but subjective audiovisual parity was not evaluated.

Five-second durable-roster headless courtyard samples (AI ms), compared with the preceding e9c5cd4-compatible recorded run from the pursuit follow-up:

| Units | Earlier mean / P99 | Current mean / P99 |
| --- | --- | --- |
| 1000 | 1.175 / 3.226 | 0.962 / 2.087 |
| 2000 | 2.373 / 4.813 | 2.029 / 5.791 |

These samples are not a paired attribution test and do not establish rendered FPS. The 2000-unit tail increased. No sampled AI tick exceeded 8.33 ms.

Still pending: matched troop fixtures, evolved weapons and skill parity, native authority for civilian battle stages and boss lifecycle, then full animation/effects/audio comparison. Do not switch F5 or delete legacy paths before matching those features.

# Engine 6 player resurrection landing and skill HUD

Baseline 187de33. The active campaign handles E through the resurrection queue, with a maximum of 20 graves per tick and landing checks against terrain, the player and other bodies. Engine 6 formerly restored every eligible ally at the original corpse point in a single command.

Engine 6 now queues eligible graves and uses the existing native safe-landing routine after rebuilding the occupancy grid. Each accepted rise is inserted immediately so later graves in the cast account for it. The native queue and positions are included in deterministic state. Its candidate search and failure behavior still differ from the original: ring pattern, elapsed-time budget, cleric reservation, refund when all landings fail, and Crown recruitment require separate verification or migration.

Engine 6 combat now draws the existing skill bar with the shared arena HP, mana, cooldowns and selection data. Removed the redundant experimental input legend. No art, sound, rules, or default map routing changed.

The old DLL fails the comparison that places the player on an eligible grave immediately before E. The new Windows release DLL passes it and the native rise test. Engine 6 campaign 200/200 in both headless and OpenGL Compatibility on RTX 3060 Ti, including gate, courtyard and hall. AI role optimization 49/49 and boss projectile contact 123/123. No timed resurrection burst or rendered FPS benchmark in this change. The graphical run verifies execution, not screenshot fidelity.

Priorities 1–4 remain open. Existing troop roles require matched in-game fixtures. Player weapon evolutions, complete resurrection parity and skill feedback remain pending. The standard Engine 6 campaign path still accepts LordGate maps without field bosses. Other battle maps and bosses require native combat ownership before enabling them. The remaining presentation work includes weapon effects, animation, sound and UI behavior comparisons.

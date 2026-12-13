extends SceneTree

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var arena = load("res://battlefield/arena.tscn").instantiate()
	root.add_child(arena)
	await process_frame
	arena._reset_forest()
	var forest = arena.forest
	for person in forest.travelers:
		person.body.hp = 0.0
	for squad in arena.battle.squads:
		if squad.team == 1:
			squad.count = 0
	arena.battle.counts.y = 0
	arena._entry_map().combat_started = true
	arena._auto_civilian_victory()
	arena.battle.clock += 2.0
	arena.battle._finish_resurrections()
	arena._activate_village_from(arena.forest.area, VillageA.new(), VillageA.ENTRY)
	if not arena._village_active or arena.battle.counts != Vector2i(5,28):
		printerr("FAIL enter: ", arena.battle.counts)
		quit(1)
		return
	print("PASS village entry: ", arena.battle.counts, " field: ", arena.battle.field)
	arena.bodies[0] = Vector2(460,560)
	for i in 60:
		arena._advance_battle(1.0/60.0)
		arena.queue_redraw()
		await process_frame
	if not arena.village.alerted:
		printerr("FAIL alert")
		quit(1)
		return
	print("PASS alert & AI")
	for squad in arena.battle.squads:
		if squad.team == 1:
			squad.count = 0
			for unit in squad.soldiers:
				unit.hp = 0.0
	arena.battle.counts.y = 0
	arena._entry_map().combat_started = true
	arena._auto_civilian_victory()
	if not arena.village.raised or arena.battle.counts.x != 33:
		printerr("FAIL raise: ", arena.battle.counts)
		quit(1)
		return
	arena.battle.clock += 2.0
	arena.battle._finish_resurrections()
	print("PASS raise: ", arena.battle.counts)
	var old_entry := VillageA.ENTRY
	arena.bodies[0] = old_entry
	var g := InputEventKey.new()
	g.physical_keycode = KEY_G
	g.pressed = true
	arena._input(g)
	if not arena._village_active or arena.battle.counts.x != 33:
		printerr("FAIL entry is not a return gate")
		quit(1)
		return
	print("PASS no return gate")
	arena.bodies[0] = VillageA.EXIT_GATE
	arena._advance_stage_exit(0.26)
	if not arena.village is LordGate or arena.forest_start or arena.battle.counts != Vector2i(33, 9):
		printerr("FAIL forward: ", arena.battle.counts)
		quit(1)
		return
	print("PASS forward: ", arena.battle.counts)
	arena._reset_forest()
	if arena.village != null:
		printerr("FAIL reset")
		quit(1)
		return
	print("PASS reset")
	quit()

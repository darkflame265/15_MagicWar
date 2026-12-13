extends SceneTree

var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, label: String) -> void:
	if ok:
		print("PASS ", label)
	else:
		failures += 1
		printerr("FAIL ", label)

func alpha_bounds(image: Image, column: int, row: int, cell: int) -> Rect2i:
	var tile := image.get_region(Rect2i(column * cell, row * cell, cell, cell))
	var min_xy := Vector2i(cell, cell)
	var max_xy := Vector2i(-1, -1)
	for y in cell:
		for x in cell:
			if tile.get_pixel(x,y).a >= 32.0/255.0:
				min_xy.x = mini(min_xy.x,x)
				min_xy.y = mini(min_xy.y,y)
				max_xy.x = maxi(max_xy.x,x)
				max_xy.y = maxi(max_xy.y,y)
	return Rect2i(min_xy, max_xy - min_xy + Vector2i.ONE)

func _run() -> void:
	check(SkeletonPose.BODY.size == Vector2(41,41), "41 world pixel sprite size")
	check(SkeletonPose.GRAVE_BODY == Rect2(-25.5,-36,51,51), "grave appearance preserved")
	check(is_equal_approx(SkeletonPose.MOTION_SCALE,41.0/51.0), "animation motion scale")
	var skeleton := SkeletonPose.ATLAS.get_image()
	var traveler := VillageA.ATLAS.get_image()
	var villager_bounds := alpha_bounds(traveler,0,0,128)
	var village_height := villager_bounds.size.y * 48.0 / 128.0
	var village_foot := -30.0 + villager_bounds.end.y * 48.0 / 128.0
	var total := 0.0
	for i in 4:
		var bounds := alpha_bounds(skeleton,i,0,128)
		var height := bounds.size.y * SkeletonPose.BODY.size.y / 128.0
		var foot := SkeletonPose.BODY.position.y + bounds.end.y * SkeletonPose.BODY.size.y / 128.0
		total += height
		check(absf(height-village_height) < 1.0, "direction %d height matches civilian: %.2f" % [i,height])
		check(absf(foot-village_foot) < 1.0, "direction %d feet match civilian: %.2f" % [i,foot])
	print("Average skeleton height: %.2f; civilian: %.2f" % [total/4.0,village_height])
	var arena = load("res://battlefield/arena.tscn").instantiate()
	root.add_child(arena)
	await process_frame
	arena.set_physics_process(false)
	arena._reset_forest()
	for squad in arena.battle.squads:
		if squad.team == 1:
			squad.count = 0
			for soldier in squad.soldiers:
				soldier.hp = 0.0
	arena.battle.counts.y = 0
	arena._entry_map().combat_started = true
	arena._auto_civilian_victory()
	arena.battle.clock += 2.0
	arena.battle._finish_resurrections()
	var found := 0
	var unchanged := true
	for squad in arena.battle.squads:
		if squad.team != 0 or squad.role != BattalionBattle.Role.SKELETON:
			continue
		for soldier in squad.soldiers:
			if soldier.hp > 0.0:
				found += 1
				unchanged = unchanged and is_equal_approx(soldier.hit_radius,16.0) and is_equal_approx(soldier.movement_clearance,18.0)
	check(found == 5 and unchanged, "five raised skeletons retain collision radii")
	print("SKELETON SCALE TEST FAILURES: ", failures)
	quit(1 if failures else 0)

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

func center_of(poly: PackedVector2Array) -> Vector2:
	var result := Vector2.ZERO
	for p in poly:
		result += p
	return result / poly.size()

func _run() -> void:
	var arena = load("res://battlefield/arena.tscn").instantiate()
	root.add_child(arena)
	await process_frame
	arena.set_physics_process(false)
	arena._reset_forest()
	var forest_cover: FormationCover = arena.battle.cover
	check(forest_cover.solid_footprints.size() == 2, "forest cart and trunk footprints")
	for poly in forest_cover.solid_footprints:
		var middle := center_of(poly)
		check(not Geometry2D.is_point_in_polygon(forest_cover.outside_ruins(middle, middle), poly), "forest interior rejected")
	for squad in arena.battle.squads:
		if squad.team == 1:
			squad.count = 0
			for soldier in squad.soldiers:
				soldier.hp = 0.0
	arena.battle.counts.y = 0
	arena._handle_resurrection_input(true, arena.bodies[0])
	arena.battle.clock += 2.0
	arena.battle._finish_resurrections()
	arena._enter_village()
	var village: VillageA = arena.village
	var cover: FormationCover = arena.battle.cover
	check(cover.solid_footprints.size() == 21 and village.scenery.size() == 21, "eight houses and thirteen props registered")
	var no_firewood := true
	for item in village.scenery:
		no_firewood = no_firewood and (item[3] or item[1] != 7)
	check(no_firewood, "both firewood props removed from scenery")
	for anchor in [Vector2(1050,825), Vector2(1540,745)]:
		var center: Vector2 = center_of(VillageA.prop_footprint([anchor,7,Vector2(135,95),false]))
		check(cover.outside_ruins(center,center,18.0).is_equal_approx(center), "removed prop no longer blocks movement " + str(anchor))
		check(cover.firing_obstacle(center-Vector2(45,0),center+Vector2(45,0)) < 0, "removed prop no longer blocks projectile " + str(anchor))
	var all_spawn_clear := true
	for person in village.civilians:
		for poly in cover.solid_footprints:
			all_spawn_clear = all_spawn_clear and not Geometry2D.is_point_in_polygon(person.body.position, poly)
	check(all_spawn_clear, "all civilian spawn positions outside objects")
	for h in VillageA.HOUSES:
		var item := [h[0],h[1],h[2],true]
		var poly := VillageA.prop_footprint(item)
		var center := center_of(poly)
		var valid := true
		var shot_blocked := true
		for dir in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
			var start: Vector2 = center + dir * 150.0
			var result := cover.constrain_step(start, center, 18.0)
			valid = valid and not Geometry2D.is_point_in_polygon(result, poly)
			valid = valid and not cover.clear_travel(start, center, 18.0)
			shot_blocked = shot_blocked and cover.firing_obstacle(start, center - dir * 150.0) >= 0
		check(valid and shot_blocked, "four-side movement and projectile obstruction " + str(h[0]))
		var blink := BattleSpells.blink_landing(center, PackedVector3Array(), VillageA.FIELD, cover)
		check(not blink.is_finite() or not Geometry2D.is_point_in_polygon(blink, poly), "blink cannot land inside " + str(h[0]))
	var house := [VillageA.HOUSES[0][0],0,VillageA.HOUSES[0][2],true]
	var polygon := VillageA.prop_footprint(house)
	var center := center_of(polygon)
	var origin := center + Vector2(0,-125)
	# Drive the actual player dash from the front of the building.
	var dash_start := center + Vector2(0,125)
	arena.bodies[0] = dash_start
	arena.player_target.position = dash_start
	arena.dash.ready_at = arena.barriers.clock - 1.0
	arena.dash.try_start(Vector2.UP, dash_start, arena.barriers.clock)
	arena._move_player(Vector2.UP, 0.18, VillageA.FIELD)
	check(arena.bodies[0].y > center.y and not Geometry2D.is_point_in_polygon(arena.bodies[0], polygon), "actual dash cannot pass through house")
	var end := center + Vector2(0,125)
	var route := cover.route_to(origin, PackedVector2Array([end]), 18.0, VillageA.FIELD)
	var previous := origin
	var route_clear := not route.is_empty()
	for node in route:
		route_clear = route_clear and cover.clear_travel(previous,node,18.0)
		previous = node
	check(route_clear, "navigation routes around closed polygon")
	var occluded := Vector2.INF
	var rect := VillageA.prop_rect(house)
	for yy in range(int(rect.position.y),int(center.y),4):
		var p := Vector2(center.x, yy)
		if village.prop_occludes(house,p) and cover.outside_ruins(p,p).is_equal_approx(p):
			occluded = p
			break
	check(occluded.is_finite(), "walkable region behind roof exists")
	if occluded.is_finite():
		var alpha := village.update_prop_alpha(house,PackedVector2Array([occluded]),0.5)
		check(is_equal_approx(alpha,0.38), "hidden actor fades building")
		alpha = village.update_prop_alpha(house,PackedVector2Array([Vector2(170,610)]),0.5)
		check(is_equal_approx(alpha,1.0), "building becomes opaque after actor leaves")
		var empty := PackedVector2Array()
		var behind := PackedVector2Array([occluded])
		check(is_equal_approx(village.desired_prop_alpha(house,empty,empty,behind,true),1.0), "civilian during preparation does not fade building")
		check(is_equal_approx(village.desired_prop_alpha(house,empty,empty,behind,false),0.85), "enemy during battle fades building to 85 percent")
		check(is_equal_approx(village.desired_prop_alpha(house,empty,behind,empty,true),1.0), "ally during preparation does not fade building")
		check(is_equal_approx(village.desired_prop_alpha(house,empty,behind,empty,false),0.80), "ally during battle fades building to 80 percent")
		check(is_equal_approx(village.desired_prop_alpha(house,behind,behind,behind,true),0.38), "player occlusion has priority during preparation")
		check(is_equal_approx(village.desired_prop_alpha(house,behind,behind,behind,false),0.38), "player occlusion has priority")
		alpha = village.update_prop_alpha(house,empty,0.5,empty,behind,false)
		check(is_equal_approx(alpha,0.85), "enemy alpha interpolation reaches target")
		alpha = village.update_prop_alpha(house,empty,0.5,empty,behind,true)
		check(is_equal_approx(alpha,1.0), "preparation restores opaque scenery")
	var field: BulletField = arena.bullets
	field.clear()
	field.spawn(origin,origin.direction_to(center)*500.0,0,3.0,2.0)
	var hit := false
	var impact_point := Vector2.INF
	for i in 60:
		field.advance(1.0/60.0,arena.barriers,PackedVector2Array([Vector2(1800,1000),Vector2(1800,900)]),false)
		for j in range(0,field.impacts.size(),6):
			if int(field.impacts[j+4]) == CombatEffects.WALL:
				hit = true
				impact_point = Vector2(field.impacts[j],field.impacts[j+1])
		if hit:
			break
	check(hit and field.count == 0 and cover.is_terrain_contact(impact_point), "native projectile hits terrain and disappears")
	check(arena.combat_fx.emit_terrain_impact(impact_point,Vector2.DOWN,CombatEffects.now()), "terrain impact particles")
	arena.show_battle_debug = true
	arena.queue_redraw()
	await process_frame
	arena.show_battle_debug = false
	arena.queue_redraw()
	await process_frame
	print("SCENERY COLLISION TEST FAILURES: ",failures)
	quit(1 if failures else 0)

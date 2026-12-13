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

func _check_knight_flank_cache() -> void:
	var barriers := BarrierSystem.new()
	var cover := FormationCover.new(barriers, false, false, false, true)
	var area := Rect2(0, 0, 600, 500)
	var clearance := FormationCover.BODY_CLEARANCE - 1.0
	cover.add_footprint(PackedVector2Array([
		Vector2(260, 150), Vector2(340, 150), Vector2(340, 260), Vector2(260, 260),
	]))
	var closed_gate := barriers.add_ruin(Vector2(210, 320), Vector2(390, 320))
	cover.ruins.append(closed_gate)
	var graph := cover.flank_route_graph(area)
	var same_results := true
	for from in graph.points.size():
		for to in range(from + 1, graph.points.size()):
			var expected := cover.clear_travel(graph.points[from], graph.points[to], clearance)
			same_results = same_results and cover.static_route_link(graph, from, to, clearance) == expected
			same_results = same_results and cover.static_route_link(graph, to, from, clearance) == expected
	check(same_results and cover.flank_route_graph(area) == graph, "knight reuses terrain links with the same collision results")
	cover.ruins.erase(closed_gate)
	var opened := cover.flank_route_graph(area)
	check(opened != graph and opened.points.size() < graph.points.size(), "opening the gate invalidates knight terrain links")
	cover.add_footprint(PackedVector2Array([Vector2(100, 100), Vector2(200, 100), Vector2(150, 200)]))
	check(cover.flank_route_graph(area) != opened, "new terrain footprints invalidate knight terrain links")

func _run() -> void:
	_check_knight_flank_cache()
	var arena = load("res://battlefield/arena.tscn").instantiate()
	root.add_child(arena)
	await process_frame
	arena.set_physics_process(false)
	arena._reset_forest()
	var forest_cover: FormationCover = arena.battle.cover
	for item in [[arena._chopping_tree, ForestPath.TREE_DEPTH], [arena._trade_cart, ForestPath.CART_DEPTH]]:
		var sprite: Sprite2D = item[0]
		var depth: float = item[1]
		var bounds: Rect2 = sprite.transform * sprite.get_rect()
		var found := Vector2.INF
		for y in range(floori(bounds.position.y), ceili(minf(bounds.end.y, depth)), 4):
			for x in range(floori(bounds.position.x), ceili(bounds.end.x), 4):
				var candidate := Vector2(x,y)
				if is_equal_approx(arena._forest_prop_target_alpha(sprite,PackedVector2Array([candidate]),depth),0.38):
					found = candidate
					break
			if found.is_finite():
				break
		check(found.is_finite(), "forest opaque sprite pixels trigger shared alpha")
		check(is_equal_approx(arena._forest_prop_target_alpha(sprite,PackedVector2Array([Vector2(bounds.get_center().x,depth+1)]),depth),1.0), "foreground actor never fades forest prop")
		check(is_equal_approx(arena._forest_prop_target_alpha(sprite,PackedVector2Array(),depth),1.0), "forest prop restores without actors")
		check(arena._forest_prop_image(sprite) == arena._forest_prop_image(sprite), "forest pixel cache reused")
	var occlusion := preload("res://battlefield/scenery_occlusion.gd")
	var pixel_test := Image.create_empty(64,64,false,Image.FORMAT_RGBA8)
	pixel_test.fill(Color.TRANSPARENT)
	var sample_bounds := Rect2(0,0,64,64)
	var sample_region := Rect2i(0,0,64,64)
	var sample_actors := PackedVector2Array([Vector2(32,48)])
	check(is_equal_approx(occlusion.target_alpha(sample_actors,64.0,sample_bounds,pixel_test,sample_region),1.0), "transparent padding does not trigger fade")
	pixel_test.fill(Color.WHITE)
	check(is_equal_approx(occlusion.target_alpha(sample_actors,64.0,sample_bounds,pixel_test,sample_region),0.38), "opaque pixels trigger fade")
	check(forest_cover.solid_footprints.size() == 12, "forest cart, trunk, grave, three roots and six forest footprints")
	for poly in forest_cover.solid_footprints:
		var middle := center_of(poly)
		check(not Geometry2D.is_point_in_polygon(forest_cover.outside_ruins(middle, middle), poly), "forest interior rejected")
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
	arena._activate_village_from(arena.forest.area, VillageA.new(), VillageA.ENTRY)
	var village: VillageA = arena.village
	var cover: FormationCover = arena.battle.cover
	check(cover.solid_footprints.size() == 30 and village.scenery.size() == 30, "eleven houses and nineteen props registered")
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
	var building_types := {}
	for h in VillageA.HOUSES:
		building_types[h[1]] = true
		if h[1] < VillageA.EXTRA_BUILDING_START:
			continue
		var item := [h[0],h[1],h[2],true]
		var rect := VillageA.prop_rect(item)
		var found := false
		for y in range(floori(rect.position.y),ceili(h[0].y),5):
			for x in range(floori(rect.position.x),ceili(rect.end.x),5):
				var point := Vector2(x,y)
				if village.prop_occludes(item,point) and cover.outside_ruins(point,point,18.0).is_equal_approx(point):
					found = is_equal_approx(village.desired_prop_alpha(item,PackedVector2Array([point])),0.38)
					if found:
						break
			if found:
				break
		check(found,"extra building uses correct opaque pixels and unified fade " + str(h[0]))
	check(building_types.size()==6,"six distinct building types in eleven placements")
	var bench_count := 0
	for item in village.scenery:
		if not item[3] and item[1]==VillageA.BENCH_INDEX:
			bench_count += 1
			check(item[0]==VillageA.BENCH_FOOT and item[0].y>850.0,"bench relocated to lower residential yard")
	check(bench_count==1 and village.daily_life[0].anchor==VillageA.BENCH_FOOT,"single bench and rest routine share relocated anchor")
	check(cover.clear_travel(Vector2(205,550),Vector2(1790,550),18.0),"central east-west combat corridor remains unobstructed")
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
		var far := Vector2(170,610)
		var civilian = village.civilians[0].body
		var ally: BattalionBattle.Soldier
		for squad in arena.battle.squads:
			if squad.team == 0:
				for unit in squad.soldiers:
					if unit.hp > 0.0:
						ally = unit
						break
			if ally != null:
				break
		check(ally != null, "live ally available for unified occlusion")
		var saved_civilian: Vector2 = civilian.position
		var saved_civilian_previous: Vector2 = civilian.previous
		civilian.position = occluded
		civilian.previous = occluded
		var preparing_map: BattleStage = village.area
		var was_started := preparing_map.combat_started
		preparing_map.combat_started = false
		check(arena._entry_preparing(), "preparation state for occlusion")
		check(is_equal_approx(village.desired_prop_alpha(house,arena._scenery_actor_points(far,1.0)),0.38), "civilian in preparation fades to player alpha")
		preparing_map.combat_started = true
		check(is_equal_approx(village.desired_prop_alpha(house,arena._scenery_actor_points(far,1.0)),0.38), "enemy in combat fades to player alpha")
		var hp: float = civilian.hp
		civilian.hp = 0.0
		check(not arena._scenery_actor_points(far,1.0).has(occluded), "dead unit excluded from occlusion")
		civilian.hp = hp
		civilian.position = saved_civilian
		civilian.previous = saved_civilian_previous
		if ally != null:
			var old: Vector2 = ally.position
			var prev: Vector2 = ally.previous
			ally.position = occluded
			ally.previous = occluded
			preparing_map.combat_started = false
			check(is_equal_approx(village.desired_prop_alpha(house,arena._scenery_actor_points(far,1.0)),0.38), "ally in preparation fades to player alpha")
			preparing_map.combat_started = true
			check(is_equal_approx(village.desired_prop_alpha(house,arena._scenery_actor_points(far,1.0)),0.38), "ally in combat fades to player alpha")
			ally.position = old
			ally.previous = prev
		preparing_map.combat_started = was_started
		check(is_equal_approx(village.desired_prop_alpha(house,PackedVector2Array([occluded,occluded,occluded])),0.38), "multiple actors do not stack alpha")
		check(is_equal_approx(village.desired_prop_alpha(house,empty),1.0), "empty actor set restores full alpha")
		alpha = village.update_prop_alpha(house,behind,0.0775)
		check(is_equal_approx(alpha,0.69), "fade progresses smoothly")
		alpha = village.update_prop_alpha(house,behind,0.0775)
		check(is_equal_approx(alpha,0.38), "fade reaches shared target")
		alpha = village.update_prop_alpha(house,empty,0.155)
		check(is_equal_approx(alpha,1.0), "last actor leaving restores opacity")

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

extends SceneTree

var failures := 0
var comparisons := 0
var rng := RandomNumberGenerator.new()

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, label: String) -> void:
	comparisons += 1
	if not ok:
		failures += 1
		if failures <= 15:
			printerr("FAIL ",label)

func _point(area: Rect2) -> Vector2:
	return area.position + Vector2(rng.randf(),rng.randf())*area.size

func _compare_geometry(battle: BattalionBattle) -> void:
	var cover := battle.cover
	var old := cover.campaign_fast_geometry
	for i in 600:
		var a := _point(battle.field)
		var b := _point(battle.field)
		var radius := rng.randf_range(8.0,42.0)
		cover.campaign_fast_geometry = false
		cover.end_shot_queries()
		var clear := cover.clear_travel(a,b,radius)
		var outside := cover.outside_ruins(a,b,radius)
		var walk := cover.walk_target(a,b)
		var screened := cover.screened(a,b,i%2)
		cover.campaign_fast_geometry = true
		cover.begin_shot_queries(battle.clock)
		check(clear == cover.clear_travel(a,b,radius),"travel")
		check(outside.is_equal_approx(cover.outside_ruins(a,b,radius)),"outside")
		check(walk.is_equal_approx(cover.walk_target(a,b)),"walk")
		check(screened == cover.screened(a,b,i%2),"screened")
		cover.end_shot_queries()
	cover.campaign_fast_geometry = old

func _compare_grave_posts(battle: BattalionBattle) -> void:
	var priests: Array[BattalionBattle.Soldier] = []
	for squad in battle.squads:
		if squad.team == 0 and squad.role == BattalionBattle.Role.CLERIC:
			priests.append_array(squad.soldiers)
	var cover := battle.cover
	var old := cover.campaign_fast_geometry
	for priest in priests:
		for sample in 8:
			var grave := _point(battle.field)
			cover.campaign_fast_geometry = false
			cover.end_shot_queries()
			battle.rear_safety._sample_at = -INF
			var expected := battle.grave_priests._safe_post(battle,priest,grave)
			cover.campaign_fast_geometry = true
			cover.begin_shot_queries(battle.clock)
			battle.rear_safety._sample_at = -INF
			var actual := battle.grave_priests._safe_post(battle,priest,grave)
			check(expected == actual or expected.is_equal_approx(actual),"grave post")
			cover.end_shot_queries()
	cover.campaign_fast_geometry = old

func _compare_targets(battle: BattalionBattle) -> void:
	var a := battle.living_targets(0)
	var b := battle.living_targets(1)
	battle._rebuild_grid(true)
	check(a == battle._ai_targets[0],"allied ordered live targets")
	check(b == battle._ai_targets[1],"enemy ordered live targets")

func _compare_shared_roster(battle: BattalionBattle, player: Vector2) -> void:
	var individual := battle.individual
	individual.use_role_index = true
	individual.prepare(battle,player,20.0)
	var targets := individual._targets.duplicate(true)
	var guards := individual._guard_targets.duplicate(true)
	var escorts := individual._escort_targets.duplicate(true)
	var frontline := individual._frontline.duplicate()
	battle._rebuild_grid(true,true)
	individual.prepare(battle,player,20.0,battle._campaign_living)
	check(targets == individual._targets,"shared roster target order")
	check(guards == individual._guard_targets,"shared roster guard candidates")
	check(escorts == individual._escort_targets,"shared roster escort candidates")
	check(frontline == individual._frontline,"shared roster frontline counts")
	individual.use_role_index = false

func _compare_render(arena: Node) -> void:
	var battle: BattalionBattle = arena.battle
	var depths: Array[float] = [battle.field.get_center().y-100.0,battle.field.get_center().y+100.0]
	for fraction: float in [0.0,0.37,1.0]:
		arena._campaign_profile_mode = "baseline"
		var legacy = arena._collect_troop_draw_slices(fraction,depths,arena.bodies[0])
		arena._campaign_profile_mode = "render"
		arena._campaign_snapshot_tick = -1
		var cached = arena._collect_troop_draw_slices(fraction,depths,arena.bodies[0])
		check(legacy.occluders == cached.occluders,"occluder order")
		check(legacy.slices.size() == cached.slices.size(),"depth count")
		for i in legacy.slices.size():
			var l = legacy.slices[i]
			var r = cached.slices[i]
			check(l.soldiers == r.soldiers,"member order")
			check(l.points == r.points,"interpolation")
			check(l.aim_squads == r.aim_squads,"aim order")
			check(l.healers == r.healers and l.healer_points == r.healer_points,"healers")
			check(l.rise_markers == r.rise_markers and l.visible_risers == r.visible_risers,"rise markers")
		var now := CombatEffects.now()
		for soldier: BattalionBattle.Soldier in arena._campaign_snapshot_poses:
			var packet: Array = arena._campaign_snapshot_poses[soldier]
			var squad := battle.squads[soldier.squad_index]
			var point := soldier.previous.lerp(soldier.position,fraction)
			var expected := TroopPose.capture_plain_body(squad,soldier,point,battle.clock,now)
			var actual: Transform2D = packet[3]
			actual.origin += point
			check(expected.size() == 5 and expected[0] == packet[0] and expected[1] == packet[1] and expected[2] == packet[2] and expected[3].is_equal_approx(actual) and expected[4].is_equal_approx(packet[4]),"body pose")

func _run() -> void:
	rng.seed = 20261208
	var arena = load("res://battlefield/arena.tscn").instantiate()
	root.add_child(arena)
	arena.set_process(false)
	arena.set_physics_process(false)
	for stage_name: String in ["duel","courtyard"]:
		arena._start_campaign_profile(stage_name,PackedStringArray(["--campaign-count=100","--campaign-mode=baseline"]))
		arena._combat_profile.enabled = false
		var battle: BattalionBattle = arena.battle
		_compare_geometry(battle)
		_compare_targets(battle)
		_compare_shared_roster(battle,arena.bodies[0])
		_compare_grave_posts(battle)
		_compare_render(arena)
		for squad in battle.squads:
			for soldier in squad.soldiers:
				if soldier.skeleton != null and soldier.active:
					soldier.hp = 0.0
					soldier.last_damage_at = battle.clock
					break
		for squad in battle.squads:
			for soldier in squad.soldiers:
				if soldier.undead and soldier.hp > 0.0:
					soldier.active = false
					soldier.rise_until = battle.clock+0.25
					break
		_compare_targets(battle)
		_compare_shared_roster(battle,arena.bodies[0])
		_compare_render(arena)
		print("CAMPAIGN_PARITY ",stage_name," comparisons=",comparisons," failures=",failures)
		arena._campaign_profile = false
		root.get_node("GameSettings").end_benchmark()
	if arena._development_maps != null:
		var courtyard_button: Button
		for button in arena._development_maps.find_children("*","Button",true,false):
			if button.text == "Engine 5 안뜰 100 vs 100 (지형 실험)":
				courtyard_button = button
				break
		check(courtyard_button != null,"Engine 5 courtyard entry exists in F10 menu")
		if courtyard_button != null:
			courtyard_button.pressed.emit()
	else:
		arena._play_engine5_courtyard()
	var fixture: Node2D = arena._engine5_fixture
	check(is_instance_valid(fixture) and bool(fixture.get("valid")),"courtyard native stage initializes")
	if is_instance_valid(fixture) and bool(fixture.get("valid")):
		check(fixture.get("current_counts") == Vector2i(100,100),"courtyard starts at 100 vs 100")
		check(not arena._combat_profile.enabled,"courtyard play mode has no automatic exit")
		check(bool(fixture.call("fire_player",arena.bodies[0],Vector2.UP)),"courtyard player shot queued")
		for tick in 120:
			arena._physics_process(1.0/60.0)
		fixture.call("present",1.0)
		var counts: Dictionary = fixture.call("statistics")
		check(int(counts.get("terrain_edges",0)) > 0,"courtyard terrain uploaded")
		check(int(counts.get("completed",0)) == 120,"courtyard native stage completes 120 ticks")
		check(float(fixture.get("current_clock")) >= 1.99,"courtyard native clock reaches two seconds")
		check(float(fixture.get("current_player_hp")) >= 0.0,"courtyard native player body active")
		print("ENGINE5_COURTYARD checks=",comparisons," failures=",failures)
	quit(1 if failures > 0 else 0)

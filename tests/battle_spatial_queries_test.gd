extends SceneTree

var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var battle := BattalionBattle.new()
	battle.setup_gate_room(Rect2(-640, -480, 1280, 960), BarrierSystem.new(), null)
	_check_pressure(battle)
	_check_point_reuse(battle)
	_check_campaign_mages()
	_check_ward(battle)
	_check_shared_navigation()
	_check_movement_reuse()
	_check_terrain(battle.cover)
	_check_personal_plan_phases()
	print("BATTLE SPATIAL QUERIES FAILURES: ", failures)
	quit(failures)

func _check_personal_plan_phases() -> void:
	const REVIEW_FROM := 8.0
	var deadlines := PackedFloat32Array()
	var valid := true
	for group in BattalionBattle.STEERING_GROUPS:
		var due := IndividualCombat._next_plan_time(REVIEW_FROM, group)
		deadlines.append(due)
		valid = valid and due > REVIEW_FROM and is_equal_approx(
			IndividualCombat._next_plan_time(due, group) - due, IndividualCombat.PLAN_INTERVAL)
	deadlines.sort()
	for index in range(1, deadlines.size()):
		valid = valid and deadlines[index] - deadlines[index - 1] > 1.0 / 120.0
	_check(valid, "simultaneous AI reviews spread across ticks and keep their periodic interval")

func _check_shared_navigation() -> void:
	var base := FormationCover.new(BarrierSystem.new(), false, false, false, true)
	var indexed := FormationCover.new(BarrierSystem.new(), false, false, false, true)
	indexed.use_shared_navigation = true
	var field := Rect2(0, 0, 800, 600)
	for cover in [base, indexed]:
		cover.add_footprint(PackedVector2Array([Vector2(350, 210), Vector2(430, 210), Vector2(430, 390), Vector2(350, 390)]))
		cover.add_footprint(PackedVector2Array([Vector2(415, 370), Vector2(465, 373), Vector2(465, 429), Vector2(415, 429)]))
		for i in FormationCover.FOOTPRINT_GRID_MIN_SIZE - 2:
			var offset := Vector2(100 + 80 * i, 70)
			cover.add_footprint(PackedVector2Array([offset, offset + Vector2(24, 0), offset + Vector2(0, 24)]))
	var rng := RandomNumberGenerator.new()
	rng.seed = 76097
	var same := true
	for i in 300:
		var from := Vector2(rng.randf_range(300.0, 480.0), rng.randf_range(160.0, 450.0))
		var to := from + Vector2(rng.randf_range(-35.0, 35.0), rng.randf_range(-35.0, 35.0))
		var radius := 14.0 if i % 2 == 0 else 55.0
		same = same and indexed.clear_travel(from, to, radius) == base.clear_travel(from, to, radius)
		same = same and indexed.outside_ruins(to, from, radius) == base.outside_ruins(to, from, radius)
	_check(same, "indexed terrain preserves sweeps and chained footprint corrections")

	var start := Vector2(160, 300)
	var goal := Vector2(640, 300)
	var first := FormationCover.Travel.new()
	indexed.routed_step(first, start, goal, 1.0, 18.0, field)
	var second := FormationCover.Travel.new()
	var shifted := goal + Vector2(12, 3)
	indexed.routed_step(second, start + Vector2(8, 6), shifted, 1.0, 18.0, field)
	_check(indexed.shared_corridor_hits == 1 and second.path.size() > 1 and second.path[-1] == shifted,
		"nearby soldiers share the detour while retaining exact destinations")
	var blocker := indexed.barriers.add_ruin(Vector2(250, -30), Vector2(250, 620))
	indexed.ruins.append(blocker)
	var blocked := FormationCover.Travel.new()
	indexed.routed_step(blocked, start, goal, 2.0, 18.0, field)
	_check(indexed.shared_corridor_hits == 1 and blocked.path.is_empty(),
		"changed terrain invalidates shared detour geometry")

func _check_movement_reuse() -> void:
	var battle := BattalionBattle.new()
	var barriers := BarrierSystem.new()
	battle.setup_gate_room(Rect2(0, 0, 800, 600), barriers, BattleSpells.new())
	battle.cover.use_shared_navigation = true
	battle._add_squad(0, BattalionBattle.Role.RANGED, Vector2(300, 300), Vector2.ZERO, 1)
	var unit := battle.squads[-1].soldiers[0]
	battle.move_unit_step(unit, 0.0)
	var origin := unit.position
	battle.cover.ruins.append(barriers.add_ruin(origin + Vector2(0, -80), origin + Vector2(0, 80)))
	battle.move_unit_step(unit, 0.0)
	_check(unit.position != origin, "moving terrain invalidates a stationary unit's clearance")
	var budget := battle.claim_firing_post_search() and battle.claim_firing_post_search() and not battle.claim_firing_post_search()
	battle.clock += 1.0 / 60.0
	_check(budget and battle.claim_firing_post_search(), "deferred firing searches get a new budget next tick")

func _check_pressure(battle: BattalionBattle) -> void:
	var safety := RearSafety.new()
	var enemies: Array[CombatTarget] = []
	for team in 2:
		var unit := CombatTarget.new()
		unit.hp = 10.0
		unit.team = team
		enemies.append(unit)
	safety.register(func(index: RearSafety, _clock: float) -> void:
		index.add_pressure(enemies[1], Vector2(-140, -120), Vector2(-20, -120), 35.0)
		index.add_pressure(enemies[1], Vector2(-140, -108), Vector2(-20, -108), 25.0, true)
		index.add_pressure(enemies[0], Vector2(-100, -116), Vector2(-100, -116), 50.0, true))
	var point := Vector2(-100, -119)
	var pressure := safety.point_threats(battle, 0, point)
	_check(Vector2(pressure.x, pressure.y) == Vector2(-100, -120) and pressure.z == 1.0,
		"nearest hostile pressure and separate imminent threat share the same query")
	var across := safety.threat(battle, 0, Vector2(-100, -220), Vector2(-100, 10), false, true)
	_check(across == Vector2(-100, -108), "a path crossing multiple negative-coordinate cells detects the attack")
	enemies[1].hp = 0.0
	_check(safety.threat(battle, 0, point, point) == Vector2.INF, "defeated threat is ignored within the same tick")

func _check_point_reuse(battle: BattalionBattle) -> void:
	var safety := RearSafety.new()
	var near := CombatTarget.new()
	var danger := CombatTarget.new()
	near.team = 1
	danger.team = 1
	near.hp = 10.0
	danger.hp = 10.0
	safety.register(func(index: RearSafety, _clock: float) -> void:
		index.add_pressure(near, Vector2(10, 0), Vector2(10, 0), 40.0)
		index.add_pressure(danger, Vector2(20, 0), Vector2(20, 0), 40.0, true))
	var point := Vector2.ZERO
	var reference := safety.point_threats(battle, 0, point)
	safety.reuse_point_queries = true
	_check(safety.threat(battle, 0, point, point) == Vector2(10, 0)
		and safety.threat(battle, 0, point, point, false, true) == Vector2(20, 0)
		and safety.point_threats(battle, 0, point) == reference,
		"cached point queries share the result and preserve imminent-only ordering")
	near.hp = 0.0
	_check(safety.threat(battle, 0, point, point) == Vector2(20, 0), "a same-tick death invalidates a cached point")
	danger.active = false
	_check(safety.threat(battle, 0, point, point) == Vector2.INF, "deactivating a source invalidates cached pressure")
	near.hp = 10.0
	_check(safety.threat(battle, 0, point, point) == Vector2(10, 0), "a same-tick revival invalidates an empty result")
	near.team = 0
	_check(safety.threat(battle, 0, point, point) == Vector2.INF, "same-tick team changes invalidate pressure")

func _check_campaign_mages() -> void:
	var arena = load("res://battlefield/arena.tscn").instantiate()
	var battle := BattalionBattle.new()
	var barriers := BarrierSystem.new()
	battle.setup_gate_room(Rect2(0, 0, 800, 600), barriers, BattleSpells.new())
	arena.battle = battle
	arena._configure_campaign_paths()
	for team in 2:
		battle._add_squad(team, BattalionBattle.Role.MAGE, Vector2(300 + 100 * team, 300), Vector2.ZERO, 1)
		battle.wards.track_projectile(team, Vector2(200, 300), Vector2(450, 0), 2.0, 1.0, battle.clock)
	battle.wards.advance(battle)
	_check(not battle.wards.enabled and battle.wards.warnings.is_empty()
		and battle.squads[0].soldiers[0].ward_points.is_empty() and battle.squads[1].soldiers[0].ward_points.is_empty()
		and not TroopRangeView.label(BattalionBattle.Role.MAGE).contains("Ward"),
		"campaign mages on both teams omit the ward and do not queue projectile tracking")
	arena.free()

func _check_ward(battle: BattalionBattle) -> void:
	battle._add_squad(0, BattalionBattle.Role.SHIELD, Vector2.ZERO, Vector2.RIGHT, 2)
	var guard := battle.squads[-1].soldiers[0]
	guard.position = Vector2(50, -195)
	guard.velocity = Vector2(0, 400)
	guard.guard_facing = Vector2.LEFT
	var defenders: Array[CombatTarget] = [guard]
	for index in 20:
		var unit := CombatTarget.new()
		unit.position = Vector2(index * 25 - 300, 280)
		defenders.append(unit)
	var warning := VolleyWarning.new(1, Vector2(-300, 0), battle.clock + 0.06, 1.6)
	warning.add_ray(Vector2(-300, 0), Vector2(800, 0), 8.0)
	warning.add_ray(Vector2(-300, 280), Vector2(800, 0), 10.0)
	warning.add_ray(Vector2(-300, -250), Vector2(800, 120), 9.0)
	var planner := WardPlanner.new()
	var full := planner._crossings(battle, warning, defenders)
	var indexed := planner._crossings(battle, warning, defenders, planner._defender_grid(defenders))
	_check(full[0].victim == guard, "fixture includes a moving shield crossing the future shot")
	for index in full.size():
		var expected := full[index]
		var actual := indexed[index]
		_check(expected.victim == actual.victim and expected.victim_center == actual.victim_center
			and expected.to == actual.to and expected.damage == actual.damage, "ward keeps exact interception result for ray %s" % index)

	# Grouped predictions must match the previous per-warning native path,
	# including warning order, spent rays, shield damage and moving targets.
	planner.use_native_victims = true
	var second := VolleyWarning.new(1,Vector2(-350,0),battle.clock+0.04,1.6)
	second.add_ray(Vector2(-350,280),Vector2(800,0),7.0)
	second.add_ray(Vector2(-350,0),Vector2(800,0),8.0)
	second.add_ray(Vector2(-350,250),Vector2(800,30),9.0)
	second.spent[1] = 1
	var eligible: Array[VolleyWarning] = [warning,second]
	var grid := planner._defender_grid(defenders)
	var expected_group: Array[WardPlanner.Crossing] = []
	for shot in eligible:
		expected_group.append_array(planner._crossings(battle,shot,defenders,grid))
	for workers in [1,2,4,6]:
		planner.native_workers = workers
		var grouped := planner._grouped_crossings(battle,eligible,defenders,grid)
		var actual_group: Array = grouped[1]
		var equal := bool(grouped[0]) and actual_group.size() == expected_group.size()
		if equal:
			for i in expected_group.size():
				var a: WardPlanner.Crossing = actual_group[i]
				var b: WardPlanner.Crossing = expected_group[i]
				equal = equal and a.warning == b.warning and a.victim == b.victim and a.to.is_equal_approx(b.to) and a.victim_center.is_equal_approx(b.victim_center) and is_equal_approx(a.damage,b.damage) and is_equal_approx(a.duration,b.duration)
		_check(equal,"grouped ward parity (%d workers)" % workers)

func _check_terrain(cover: FormationCover) -> void:
	cover.ruins.clear()
	cover.ruins.append(cover.barriers.add_ruin(Vector2(-92, -40), Vector2(-92, 40)))
	cover.ruins.append(cover.barriers.add_ruin(Vector2(0, -55), Vector2(0, 0)))
	cover.ruins.append(cover.barriers.add_ruin(Vector2(40, 55), Vector2(40, -65)))
	var rng := RandomNumberGenerator.new()
	rng.seed = 40150
	for trial in 120:
		var from := Vector2(rng.randf_range(-180, 180), rng.randf_range(-100, 100))
		var to := Vector2(rng.randf_range(-180, 180), rng.randf_range(-100, 100))
		var best := INF
		var expected := -1
		for index in cover.ruins.size():
			var edge := cover.ruins[index].points
			var hit := BulletSimulation.screen_contact(from, to, edge[0], edge[1], FormationCover.SHOT_CLEARANCE)
			if hit < best:
				best = hit
				expected = index
		if cover.firing_obstacle(from, to) != expected:
			_check(false, "terrain bounds keep the nearest exact obstruction")
			return
	_check(true, "terrain bounds keep nearest obstruction across 120 seeded paths")
	cover.ruins[0].points = PackedVector2Array([Vector2(240, 50), Vector2(240, 350)])
	_check(cover.firing_obstacle(Vector2(180, 200), Vector2(300, 200)) == 0,
		"replacing wall points refreshes the firing bounds")

func _check(ok: bool, label: String) -> void:
	if ok:
		print("PASS ", label)
	else:
		failures += 1
		push_error(label)

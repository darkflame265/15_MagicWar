extends SceneTree

var village: VillageA
var battle: BattalionBattle
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, label: String) -> void:
	if ok:
		print("PASS ", label)
	else:
		failures += 1
		printerr("FAIL ", label)

func create_village() -> void:
	village = VillageA.new()
	village.legacy_shelter_fixture=true # Historical fixed-shelter assertions only.
	var map := BattleStage.new()
	map.battle = BattalionBattle.new()
	map.barriers = BarrierSystem.new()
	map.spells = BattleSpells.new()
	village.setup(map)
	battle = map.battle

func _run() -> void:
	create_village()
	check(battle.counts.y == 28, "28 civilians")
	var all_civilians := true
	for squad in battle.squads:
		all_civilians = all_civilians and squad.role == BattalionBattle.Role.TRAVELER
	check(all_civilians, "no soldiers")
	village.advance(Vector2(230, 365), 1.0/60.0)
	var alerted := 0
	for person in village.civilians:
		if person.state != VillageA.State.WORK:
			alerted += 1
	check(alerted > 0 and alerted < 28, "local alert: %d/28" % alerted)
	# Force all six residents to detect danger, with the player fixed on the left.
	for person in village.civilians:
		person.state = VillageA.State.STARTLED
		person.notice_at = -1.0
	var escaped := false
	var overdue := false
	for i in 1800:
		battle.clock += 1.0/60.0
		village.advance(Vector2(120, 520), 1.0/60.0)
		for person in village.civilians:
			if person.state in [VillageA.State.RETREAT, VillageA.State.EVACUATE, VillageA.State.SHELTER]:
				if person.body.position.x > 1822.0 or person.body.position.y > 982.0 or person.body.position.x < 98.0 or person.body.position.y < 98.0:
					escaped = true
			if person.state == VillageA.State.RETREAT and battle.clock > person.retreat_until + 0.03:
				overdue = true
	var slots := {}
	var residents := 0
	var resist := 0
	var shelter_min_gap := INF
	for person in village.civilians:
		if VillageA.is_evacuating_job(person.job):
			print("resident ", person.shelter_slot, " state=", person.state, " pos=", person.body.position, " goal=", person.goal)
			if person.state == VillageA.State.SHELTER:
				residents += 1
			slots[person.shelter_slot] = true
			for other in village.civilians:
				if other != person and VillageA.is_evacuating_job(other.job):
					shelter_min_gap = minf(shelter_min_gap, person.body.position.distance_to(other.body.position))
		elif person.state == VillageA.State.RESIST:
			resist += 1
	check(slots.size() == 11 and not slots.has(-1), "eleven unique shelter slots")
	check(residents == 11, "all eleven noncombatants arrive: %d" % residents)
	check(shelter_min_gap >= 44.0, "shelter min gap: %.2f" % shelter_min_gap)
	check(resist == 17 and not overdue, "17 resist, retreat terminates")
	check(not escaped, "evacuation remains inside safe field")
	# Force a nearby skeleton to be the closest threat and test a completed attack.
	create_village()
	var farmer := village.civilians[0]
	battle._add_squad(0, BattalionBattle.Role.SKELETON, farmer.body.position + Vector2(42,0), Vector2.ZERO, 1, true)
	var skeleton := battle.squads[-1].soldiers[0]
	var hp := skeleton.hp
	farmer.state = VillageA.State.RESIST
	farmer.notice_at = -1.0
	village.alerted = true
	var allies: Array[BattalionBattle.Soldier] = [skeleton]
	for i in 65:
		battle.clock += 1.0/60.0
		village._resist(farmer, Vector2(1700, 900), allies, 1.0/60.0)
	check(skeleton.hp < hp, "civilian attacks skeleton: %.2f -> %.2f" % [hp, skeleton.hp])
	_test_legion_detour()
	_test_common_navigation()
	_test_route_cache()
	quit(1 if failures > 0 else 0)

func _test_legion_detour() -> void:
	create_village()
	village.raised = true
	battle._add_squad(0, BattalionBattle.Role.SKELETON, Vector2(220, 700), Vector2.ZERO, 25, true)
	var legion := battle.squads[-1].soldiers
	for i in 25:
		var point := Vector2(188.0 + (i % 8) * 26.0, 645.0 + floori(i / 8.0) * 34.0)
		if i == 0:
			point = Vector2(308, 941)
		elif i == 1:
			point = Vector2(355, 973)
		legion[i].position = battle.cover.outside_ruins(point, point, 20.0)
		legion[i].previous = legion[i].position
	for destination in [Vector2(270, 645), Vector2(418, 839), Vector2(650, 655), Vector2(1420, 610)]:
		for tick in 115:
			battle.clock += 1.0 / 60.0
			village.advance(destination, 1.0 / 60.0)
	for tick in 650:
		battle.clock += 1.0 / 60.0
		village.advance(Vector2(1420, 610), 1.0 / 60.0)
	var arrived := 0
	var clearance_ok := true
	var spacing_ok := true
	for i in legion.size():
		var unit := legion[i]
		if unit.position.x >= 1020.0:
			arrived += 1
		clearance_ok = clearance_ok and battle.cover.outside_ruins(unit.position, unit.position, unit.movement_clearance - 0.2).is_equal_approx(unit.position)
		for j in i:
			spacing_ok = spacing_ok and unit.position.distance_squared_to(legion[j].position) >= 25.0 ** 2
	check(arrived == 25, "the whole legion escapes the lower houses and follows to the square: %d/25" % arrived)
	check(clearance_ok and spacing_ok, "regrouped legion is clear of obstacles and other soldiers")

func _test_common_navigation() -> void:
	var barriers := BarrierSystem.new()
	var field := Rect2(0, 0, 800, 600)
	var fixture := BattalionBattle.new()
	fixture.setup_gate_room(field, barriers, BattleSpells.new())
	fixture.cover.add_footprint(PackedVector2Array([
		Vector2(328, 192), Vector2(422, 192), Vector2(422, 395), Vector2(328, 395)
	]))
	var units: Array[BattalionBattle.Soldier] = []
	for role: BattalionBattle.Role in [BattalionBattle.Role.SHIELD, BattalionBattle.Role.RANGED,
			BattalionBattle.Role.MAGE, BattalionBattle.Role.CLERIC, BattalionBattle.Role.KNIGHT]:
		fixture._add_squad(units.size() % 2, role, Vector2(245, 240 + units.size() * 24), Vector2.ZERO, 1)
		units.append(fixture.squads[-1].soldiers[0])
	var no_penetration := true
	for tick in 360:
		fixture.clock += 1.0 / 120.0
		for i in units.size():
			var unit := units[i]
			fixture._steer_soldier(unit, Vector2(542, 240 + i * 24), 150.0, 1.0 / 120.0)
			no_penetration = no_penetration and fixture.cover.outside_ruins(unit.position, unit.position, unit.movement_clearance - 0.2).is_equal_approx(unit.position)
	var arrivals := units.filter(func(unit): return unit.position.x > 510.0)
	check(arrivals.size() == units.size() and no_penetration,
		"both teams and six classes can share one route around terrain: %d/%d" % [arrivals.size(), units.size()])

func _test_route_cache() -> void:
	var cover := FormationCover.new(BarrierSystem.new(), false, false, false, true)
	var field := Rect2(0, 0, 800, 600)
	var start := Vector2(160, 300)
	var goal := Vector2(640, 300)
	var end_points := PackedVector2Array([goal])
	var wall := cover.barriers.add_ruin(Vector2(350, 210), Vector2(350, 390))
	cover.ruins.append(wall)
	var first := cover.route_to(start, end_points, 18.0, field)
	var graph := cover._route_graph(18.0, field)
	check(first.size() > 1 and graph.links.has(2) and cover._route_graph(18.0, field) == graph
		and cover._route_graph(26.0, field) != graph and cover._route_graph(18.0, field.grow(-20.0)) != graph,
		"static links are reused per clearance and map bounds")

	var travel := FormationCover.Travel.new()
	travel.path = first
	travel.path_goal = goal
	travel.plan_at = 15.0
	cover._route_tick = 1.0
	cover._route_requests = 2
	wall.points = PackedVector2Array([Vector2(250, -100), Vector2(250, 700)])
	var step := cover.routed_step(travel, start, goal, 1.0, 18.0, field)
	check(step == start and travel.path.is_empty() and travel.route_state == FormationCover.RouteState.WAITING,
		"a newly blocked waypoint is discarded even when this tick's routing budget is exhausted")
	check(cover.route_to(start, end_points, 18.0, field).is_empty() and cover._route_graph(18.0, field) != graph,
		"a moved wall invalidates the old links and seals the route")
	var pending := cover.begin_route(start, end_points, 18.0, field)
	check(not cover.advance_route(pending, Time.get_ticks_usec() - 1), "a blocked route can wait for the next tick")
	check(cover.advance_route(pending) and pending.result == first, "resuming yields the same path as a synchronous query")
	var blocked := cover.begin_route(start, end_points, 18.0, field)
	cover.ruins.erase(wall)
	check(cover.advance_route(blocked, Time.get_ticks_usec() + 1000000) and blocked.result == end_points,
		"a paused route rechecks an opened passage")

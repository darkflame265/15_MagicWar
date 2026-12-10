extends SceneTree

const Duel = preload("res://battlefield/lord_duel_arena.gd")
const Reveal = preload("res://ui/combat/background_collision_outline.gd")
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	if ok:
		print("PASS ", label)
	else:
		failures += 1
		printerr("FAIL ", label)

func new_stage() -> BattleStage:
	var stage := BattleStage.new()
	stage.barriers = BarrierSystem.new()
	stage.spells = BattleSpells.new()
	stage.battle = BattalionBattle.new()
	return stage

func check_stage(map: VillageA, label: String, expected_parts: int, expected_solids: int, near: Vector2, far: Vector2) -> void:
	var stage := new_stage()
	map.setup(stage)
	var obstacles := stage.background_obstacles
	check(obstacles.floor != null and obstacles.reveal.parts.size() == expected_parts, label + " loads all layered textures and parts")
	check(stage.battle.cover.solid_footprints.size() == expected_solids, label + " preserves physical footprint count")
	if obstacles.reveal.parts.size() != expected_parts:
		return
	obstacles.advance(far, 0.25)
	var none_revealed := true
	for part in obstacles.reveal.parts:
		none_revealed = none_revealed and is_zero_approx(part.reveal)
	check(none_revealed, label + " distant player does not reveal parts")
	obstacles.advance(near, 0.1)
	var count := 0
	for part in obstacles.reveal.parts:
		if part.reveal > 0.01:
			count += 1
	check(count == 1, label + " reveals only contacted part")
	obstacles.advance(far, 0.2)
	var restored := true
	for part in obstacles.reveal.parts:
		restored = restored and is_zero_approx(part.reveal)
	check(restored, label + " fades back on departure")
	obstacles.advance(near, 0.1)
	obstacles.reset_reveal()
	var reset := true
	for part in obstacles.reveal.parts:
		reset = reset and is_zero_approx(part.reveal)
	check(reset, label + " clears reveal on activation")

func check_active_maps() -> void:
	var arena: Node2D = load("res://battlefield/arena.tscn").instantiate()
	root.add_child(arena)
	arena.set_physics_process(false)
	var menu: DevelopmentMapMenu = arena._development_maps
	check(menu != null, "development menu available")
	if menu == null:
		arena.queue_free()
		return
	menu.preferences_path = "user://background_obstacles_test_" + str(Time.get_ticks_usec()) + ".cfg"
	var expected := [6, 0, 0, 0, 7, 0, 6]
	var contacts := {1: Vector2(75, 215), 5: Vector2(640, 642), 7: Vector2(1200, 1110)}
	var previous: BattleStage
	for location in range(1, expected.size() + 1):
		if not menu.visible:
			arena._open_development_maps()
		menu._select(location)
		var map: BattleStage = arena._entry_map()
		check(map != null and map != previous and map.background_obstacles.reveal.parts.size() == expected[location - 1],
			"F10 map %d activates its own obstacle manager" % location)
		previous = map
		if map != null and contacts.has(location):
			arena.bodies[0] = contacts[location]
			arena.old_player = arena.bodies[0]
			arena._process(0.1)
			var active := false
			for part in map.background_obstacles.reveal.parts:
				active = active or part.reveal > 0.01
			check(active, "F10 map %d common process reveals contacted background" % location)
		arena.show_battle_debug = true
		arena.queue_redraw()
		await process_frame
		arena.show_battle_debug = false
		arena.queue_redraw()
		await process_frame
	DirAccess.remove_absolute(menu.preferences_path)
	arena.queue_free()
	await process_frame

func check_contact_cache() -> void:
	var reveal := Reveal.new()
	var rect := Rect2(0,0,200,200)
	reveal.add_part(PackedVector2Array([Vector2(0,40),Vector2(100,40)]),0.0,rect)
	var near := Vector2(50,58)
	reveal.advance(near,0.02)
	var initial: float=reveal.parts[0].reveal
	var queries: int=reveal._contact_queries
	reveal.advance(near,0.03)
	check(queries>0 and reveal._contact_queries==queries,"same physics point reuses contact geometry")
	check(is_equal_approx(reveal.parts[0].reveal,Reveal.advance_reveal(initial,1.0,0.03)),"fade still advances per display frame")
	reveal.advance(near+Vector2(0,1),0.01)
	check(reveal._contact_queries>queries,"new physics point invalidates contact")
	queries=reveal._contact_queries
	reveal.add_part(PackedVector2Array([Vector2(0,60),Vector2(100,60)]),0.0,rect)
	reveal.advance(near+Vector2(0,1),0.03)
	check(reveal._contact_queries>queries and reveal.parts[1].reveal>0.0,"added geometry invalidates contact")
	reveal.clear()
	reveal.add_part(PackedVector2Array([Vector2(0,150),Vector2(100,150)]),0.0,rect)
	reveal.advance(near+Vector2(0,1),0.1)
	check(reveal.parts[0].reveal==0.0,"clear discards old contact targets")

func run() -> void:
	check_contact_cache()
	check_stage(Duel.new(), "duel", 6, 2, Vector2(1200, 1110), Vector2(1200, 700))
	# 0d17e9f removed independent hall obstacles; perimeter stays solid.
	var hall := LordGate.new(true,true)
	var hall_stage := new_stage()
	hall.setup(hall_stage)
	check(hall.hall_background!=null,"hall approved corridor texture")
	check(hall_stage.background_obstacles.floor==null and hall_stage.background_obstacles.reveal.parts.is_empty(),"hall has no retired layered obstacle parts")
	check(hall_stage.battle.cover.solid_footprints.size()==4,"hall preserves four perimeter collision footprints")
	hall_stage.background_obstacles.advance(Vector2(800,847),0.1)
	check(hall_stage.background_obstacles.reveal.parts.is_empty(),"hall contact does not revive deleted scenery")
	check_stage(LordGate.new(true), "courtyard", 7, 9, Vector2(640, 642), Vector2(640, 360))
	var gate := LordGate.new()
	var gate_stage := new_stage()
	gate.setup(gate_stage)
	var found := false
	for item in gate.scenery:
		if item[1] == LordGate.Prop.UPPER_WALL:
			var polygon := gate.scenery_footprint(item)
			check(is_equal_approx(gate.prop_contact_alpha(item, polygon[0]), Reveal.REVEALED_ALPHA), "gate tower contact uses common alpha")
			check(is_equal_approx(gate.prop_contact_alpha(item, Vector2(-3000, -3000)), 1.0), "gate tower distant alpha")
			found = true
			break
	check(found and gate.closed_gate != null, "gate tower and dynamic closed door retained")
	check(gate_stage.background_obstacles.floor == null, "gate does not duplicate existing separated ground")
	var empty := new_stage().background_obstacles
	empty.advance(Vector2.ZERO, 0.1)
	check(empty.reveal.parts.is_empty() and empty.floor == null, "empty stages have no background work")
	if "--dev-maps" in OS.get_cmdline_user_args():
		await check_active_maps()
	print("BACKGROUND OBSTACLE FAILURES: ", failures)
	quit(int(failures > 0))

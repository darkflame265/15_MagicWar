extends SceneTree

var checks := 0
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL ",label)

func key(code: Key, pressed := true, echo := false, ctrl := false, shift := false) -> InputEventKey:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.pressed = pressed
	event.echo = echo
	event.ctrl_pressed = ctrl
	event.shift_pressed = shift
	return event

func run() -> void:
	var pose := PlayerPose.new()
	var memory := FlightDash.new()
	check(memory.last_move_direction==Vector2.DOWN,"initial movement fallback down")
	check(pose.facing_direction().is_equal_approx(Vector2.DOWN),"initial facing down")
	for i in 8:
		var dir := Vector2.RIGHT.rotated(i*PI/4.0)
		pose.settle(dir)
		check(pose.facing_direction().is_equal_approx(dir),"displayed sector "+str(i))
		for mode in ["last_move","mouse"]:
			check(FlightDash.resolve_direction(dir,Vector2.UP,Vector2.LEFT,mode).is_equal_approx(dir),"movement priority "+mode)
		memory.remember_movement(dir)
		pose.settle(-dir)
		memory.remember_movement(Vector2.ZERO)
		check(FlightDash.resolve_direction(Vector2.ZERO,memory.last_move_direction,Vector2.LEFT,"last_move").is_equal_approx(dir),"idle remembers input despite opposite facing "+str(i))
	pose.settle(Vector2.RIGHT)
	pose.advance(0.016,Vector2.ZERO,Vector2.ZERO,false,1.0)
	check(pose.facing_direction().is_equal_approx(Vector2.RIGHT),"idle preserves heading")
	pose.advance(0.016,Vector2.RIGHT*100,Vector2.LEFT*100,false,1.1)
	check(pose.facing_direction().is_equal_approx(Vector2.LEFT),"attacking direction is actual facing")
	pose.cast(Vector2.UP*100,2.0)
	check(pose.facing_direction().is_equal_approx(Vector2.UP),"spell cast changes facing")
	var before_ritual := pose.facing_direction()
	check(pose.resurrection_progress(4.0) < 0.0,"resurrection pose starts inactive")
	pose.resurrect(4.0)
	check(is_zero_approx(pose.resurrection_progress(4.0)),"accepted resurrection starts pose immediately")
	check(pose.resurrection_progress(4.2) > 0.0 and pose.facing_direction().is_equal_approx(before_ritual),
		"resurrection pose keeps the stored heading")
	check(pose.resurrection_progress(4.5) < 0.0,"resurrection pose restores the normal render path")
	pose.resurrect(5.0)
	pose.settle(before_ritual)
	check(pose.resurrection_progress(5.1) < 0.0,"scene pose reset cancels resurrection")
	for sector in PlayerPose.DIRECTION_COUNT:
		var heading := Vector2.RIGHT.rotated(sector * PlayerPose.TURN_STEP)
		pose.settle(heading)
		pose.resurrect(6.0)
		pose.advance(0.016, -heading * 200.0, Vector2.ZERO, false, 6.016)
		check(pose._resurrection_sector == sector and pose.facing_direction().is_equal_approx(-heading),
			"resurrection keeps original sprite as ordinary facing changes " + str(sector))
	var offset := Vector2(37,91)
	check(FlightDash.resolve_direction(Vector2.ZERO,Vector2.UP,offset,"mouse").is_equal_approx(offset.normalized()),"mouse exact 360 degree direction")
	check(FlightDash.resolve_direction(Vector2.ZERO,Vector2.UP,Vector2.ZERO,"mouse").is_equal_approx(Vector2.UP),"coincident cursor fallback")
	check(FlightDash.resolve_direction(Vector2.ZERO,Vector2.ZERO,Vector2.ZERO,"invalid") == Vector2.DOWN,"invalid heading safe fallback")
	var settings = root.get_node("GameSettings")
	var saved: Dictionary = settings.values.duplicate()
	var menu = load("res://ui/settings/settings_menu.gd").new()
	root.add_child(menu)
	settings.values["dash_direction"] = "mouse"
	menu.open()
	check(menu._dash_direction.selected == 1 and menu._collect()["dash_direction"]=="mouse","UI loads saved mouse")
	menu._dash_direction.select(0)
	check(menu._collect()["dash_direction"]=="last_move","UI collects last movement")
	menu._reset_defaults()
	check(menu._collect()["dash_direction"]=="last_move","UI reset default")
	menu._locked = true
	menu._update_controls()
	check(menu._dash_direction.disabled,"benchmark locks direction")
	menu._locked = false
	menu._waiting = true
	menu._update_controls()
	check(menu._dash_direction.disabled,"display preview locks direction")
	menu.free()
	# Actual arena input, not an invented substitute controller.
	var arena = load("res://battlefield/arena.tscn").instantiate()
	root.add_child(arena)
	arena.set_process(false)
	arena.set_physics_process(false)
	arena._reset_forest()
	settings.values["dash_direction"] = "last_move"
	# The real move path samples keyboard movement before acceleration.
	arena._move_player(Vector2.LEFT,0.01,arena._wall_bounds())
	arena._move_player(Vector2.ZERO,0.01,arena._wall_bounds())
	arena.player_pose.advance(0.016,Vector2.ZERO,Vector2.RIGHT*100,false,1.0)
	check(arena.player_pose.facing_direction().is_equal_approx(Vector2.RIGHT),"attacks face opposite to movement")
	check(arena.dash.last_move_direction.is_equal_approx(Vector2.LEFT),"released movement remembered despite attack")
	var origin: Vector2 = arena.bodies[0]
	arena._input(key(KEY_SHIFT))
	check(arena.dash.remaining == FlightDash.DURATION and arena.dash.direction.is_equal_approx(Vector2.LEFT),"Shift alone uses last movement rather than aim")
	check(arena.dash.origin == origin and is_equal_approx(arena.dash.ready_at,arena.barriers.clock+FlightDash.COOLDOWN),"existing cooldown and origin")
	arena.player_pose.settle(Vector2.UP)
	check(not arena._try_player_dash(Vector2.ZERO,origin+Vector2.RIGHT*100),"active dash cannot restart")
	check(arena.dash.direction.is_equal_approx(Vector2.LEFT),"active dash direction unchanged")
	arena.dash.cancel()
	check(not arena._try_player_dash(Vector2.ZERO,origin),"cooldown unchanged")
	arena.dash.ready_at = arena.barriers.clock
	settings.values["dash_direction"] = "mouse"
	check(arena._try_player_dash(Vector2.ZERO,origin+offset) and arena.dash.direction.is_equal_approx(offset.normalized()),"arena mouse fallback")
	arena.dash.cancel()
	arena.dash.ready_at = arena.barriers.clock
	check(arena._try_player_dash(Vector2.RIGHT,origin+offset) and arena.dash.direction.is_equal_approx(Vector2.RIGHT),"arena movement overrides mouse")
	arena.dash.cancel()
	arena.dash.ready_at = arena.barriers.clock
	check(arena.dash.last_move_direction.is_equal_approx(Vector2.RIGHT),"movement priority records last input")
	check(arena._try_player_dash(Vector2.ZERO,origin) and arena.dash.direction.is_equal_approx(Vector2.RIGHT),"zero cursor falls back to last input")
	arena.dash.cancel()
	arena.dash.ready_at = arena.barriers.clock
	settings.values["dash_direction"] = "last_move"
	arena.player_pose.cast(Vector2.UP*100,10.0)
	check(arena._try_player_dash(Vector2.ZERO,origin+offset) and arena.dash.direction.is_equal_approx(Vector2.RIGHT),"cast cannot change remembered movement")
	arena.dash.cancel()
	arena.dash.ready_at = arena.barriers.clock
	arena._input(key(KEY_SHIFT,true,true))
	check(arena.dash.remaining==0.0,"held shift echo does not retrigger")
	arena._input(key(KEY_SHIFT,false))
	check(arena.dash.remaining==0.0,"release does not trigger")
	arena.pause_menu.show()
	arena._input(key(KEY_SHIFT))
	check(arena.dash.remaining==0.0,"pause menu blocks dash")
	arena.pause_menu.hide()
	var debug_before: bool = arena.show_battle_debug
	arena._input(key(KEY_F9,true,false,true))
	check(arena.show_battle_debug != debug_before and arena.dash.remaining==0.0,"Ctrl+F9 debug without dash")
	arena.player_hp = 0.0
	arena._input(key(KEY_SHIFT))
	check(arena.dash.remaining==0.0,"dead player cannot dash")
	arena._reset(false,true)
	arena._set_responsive_flight(true)
	arena.bodies[0] = arena.battle.field.get_center()
	arena.player_target.position = arena.bodies[0]
	origin = arena.bodies[0]
	settings.values["dash_direction"] = "last_move"
	check(arena.dash.last_move_direction==Vector2.DOWN,"new run resets input history")
	arena.player_pose.settle(Vector2.UP)
	arena._input(key(KEY_SHIFT))
	var protected: float = arena._move_player(Vector2.ZERO,FlightDash.DURATION,arena.battle.field)
	check(arena.bodies[0].is_equal_approx(origin+Vector2.DOWN*180.0),"stationary dash travels exactly 180 px in open field")
	check(is_equal_approx(protected,0.18) and arena.dash.remaining==0.0,"stationary dash uses original duration")
	check(arena.dash.last_move_direction==Vector2.DOWN,"dash travel does not update input history")
	arena._move_player(Vector2(-1,1).normalized(),0.01,arena.battle.field)
	arena._move_player(Vector2.ZERO,0.01,arena.battle.field)
	check(arena.dash.last_move_direction.is_equal_approx(Vector2(-1,1).normalized()),"diagonal input remembered after release")
	# Exercise real movement against a controlled terrain fixture.
	arena._reset_forest()
	arena._set_responsive_flight(true)
	var field:Rect2=arena._wall_bounds()
	var start:=field.get_center()
	var cover:=FormationCover.new(BarrierSystem.new(),true,false,false,true)
	arena.battle.cover=cover
	arena.bodies[0]=start
	arena.player_target.position=start
	cover.ruins.append(cover.barriers.add_ruin(start+Vector2(60,-100),start+Vector2(60,-14)))
	arena.dash.try_start(Vector2.RIGHT,start,arena.barriers.clock)
	var moved:float=arena._move_player(Vector2.ZERO,FlightDash.DURATION,field)
	var end:Vector2=arena.bodies[0]
	check(is_equal_approx(moved,.18) and end.x>start.x+150 and end.y>start.y,"grazing corner continues dash")
	check(end.y-start.y<=FlightDash.CORNER_LIMIT+.001 and start.distance_to(end)<=180.001,"correction within original travel and lateral budget")
	check(cover.outside_ruins(end,end).is_equal_approx(end),"corner landing legal")
	check(is_equal_approx(arena.dash.grace_remaining,.08),"corrected dash gets normal end grace")
	arena.dash.finish_tick()
	arena._move_player(Vector2.ZERO,.06,field)
	check(is_equal_approx(arena.dash.protected_time,.06) and arena.bodies[0].is_equal_approx(end),"grace protects without dash movement")
	arena.dash.cancel()
	cover.ruins.clear()
	cover.ruins.append(cover.barriers.add_ruin(start+Vector2(60,-100),start+Vector2(60,100)))
	arena.bodies[0]=start
	arena.dash.ready_at=arena.barriers.clock
	arena.dash.try_start(Vector2.RIGHT,start,arena.barriers.clock)
	arena._move_player(Vector2.ZERO,FlightDash.DURATION,field)
	check(arena.bodies[0].x<start.x+43 and arena.dash.remaining==0.0 and arena.dash.grace_remaining==0.0,"head-on wall stops dash without grace")
	cover.ruins.clear()
	arena.bodies[0]=start
	arena.dash.ready_at=arena.barriers.clock+.08
	var deadline:float=arena.dash.ready_at
	arena._try_player_dash(Vector2.UP,start)
	check(arena.dash.buffered_direction==Vector2.UP,"arena queues near-ready press")
	arena.barriers.clock=deadline-.01
	arena._move_player(Vector2.ZERO,.01,field)
	check(arena.dash.remaining==0.0,"buffer never starts early")
	arena.barriers.clock=deadline
	arena._move_player(Vector2.ZERO,.01,field)
	check(arena.dash.remaining>0.0 and arena.dash.direction==Vector2.UP and arena.dash.buffered_direction==Vector2.ZERO,"arena consumes buffered direction once")
	arena.dash.cancel()
	arena.dash.ready_at=arena.barriers.clock+.08
	arena._try_player_dash(Vector2.LEFT,start)
	arena._lose_focus()
	check(arena.dash.buffered_direction==Vector2.ZERO,"focus loss clears buffer")
	arena._try_player_dash(Vector2.LEFT,start)
	arena._pause_combat()
	check(arena.dash.buffered_direction==Vector2.ZERO,"pause clears buffer")
	arena._resume_combat()
	settings.values = saved
	arena.free()
	print("PLAYER_DASH_DIRECTION checks=",checks," failures=",failures)
	quit(int(failures>0))

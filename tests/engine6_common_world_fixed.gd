extends "res://tests/engine6_common_world_profile.gd"
func run() -> void:
	a=load("res://battlefield/arena.tscn").instantiate()
	root.add_child(a)
	a.set_process(false)
	a.set_physics_process(false)
	a.set_process_input(false)
	a.set_process_unhandled_input(false)
	a.unlocks.saves_enabled=false
	if DisplayServer.get_name()=="headless" or a._development_maps==null:
		a.free()
		quit(2)
		return
	await drawn()
	a._close_development_maps()
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_NO_FOCUS,true)
	DisplayServer.window_set_size(Vector2i(2560,1440))
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps=0
	await drawn()
	for pair in [[LOC.LORD_GATE,"gate"],[LOC.LORD_COURTYARD,"courtyard"],[LOC.LORD_HALL,"hall"]]:
		await verify_stage(pair[0],pair[1])
		if failed:break
	a._reset_forest()
	a._process(0.0)
	check(a._native_world_owner==null,"reset owner")
	a.free()
	await drawn()
	print("COMMON_WORLD_FIXED checks=",checks," failed=",failed)
	quit(int(failed))

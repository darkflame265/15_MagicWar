extends "res://tests/engine6_render_scale_test.gd"
# Identical diagnostic wrapper for historical full runtime trees.
# Uses each revision's original active scale implementation; not exact cross-version A/B.
func run() -> void:
	if DisplayServer.get_name()=="headless":
		quit(2)
		return
	seed(20261210)
	a=load("res://battlefield/arena.tscn").instantiate()
	root.add_child(a)
	a.set_process(false)
	a.set_physics_process(false)
	a.set_process_input(false)
	a.set_process_unhandled_input(false)
	a.unlocks.saves_enabled=false
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_NO_FOCUS,true)
	var resolution:=Vector2i(2560,1440) if "--resolution=1440p" in OS.get_cmdline_user_args() else Vector2i(1920,1080)
	DisplayServer.window_set_size(resolution)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps=0
	if setup_roster(1000):
		rows.append(await profile(1000,true,false,"historical_active_1000",true))
		a._stop_engine6()
		await process_frame
	else:
		failed=true
	a.free()
	var f:=FileAccess.open("user://engine6_ai_historical_dense.json",FileAccess.WRITE)
	if f==null:
		quit(1)
		return
	f.store_string(JSON.stringify(rows))
	f.close()
	quit(int(failed or rows.size()!=1))

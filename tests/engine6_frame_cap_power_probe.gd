extends SceneTree
# Diagnostic only. Keep saved user preferences and production benchmarks untouched.
func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	if DisplayServer.get_name()=="headless":
		quit(2)
		return
	var a=load("res://battlefield/arena.tscn").instantiate()
	root.add_child(a)
	a.unlocks.saves_enabled=false
	a.set_process_input(false)
	a.set_process_unhandled_input(false)
	await process_frame
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_NO_FOCUS,true)
	DisplayServer.window_set_size(Vector2i(1600,900))
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	print("CAP_PROBE_REFRESH ",DisplayServer.screen_get_refresh_rate())
	for cap in [0,240,120,0]:
		Engine.max_fps=cap
		print("CAP_PROBE_BEGIN ",cap)
		await create_timer(2.0).timeout
		var start:=Time.get_ticks_usec()
		var frames:=0
		while Time.get_ticks_usec()-start<4000000:
			await process_frame
			frames+=1
		var elapsed:=float(Time.get_ticks_usec()-start)/1000000.0
		print("CAP_PROBE_END ",cap," frames=",frames," fps=",float(frames)/elapsed," vsync=",DisplayServer.window_get_vsync_mode())
	a.free()
	print("CAP_PROBE_DONE")
	quit()

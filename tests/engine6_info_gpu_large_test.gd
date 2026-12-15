extends "res://tests/engine6_info_gpu_map_test.gd"
# Bounded large-roster raster stress. Not a 60 Hz real-time FPS measurement.
func run()->void:
	set_physics_interpolation_enabled(false)
	a=load("res://battlefield/arena.tscn").instantiate()
	root.add_child(a)
	a.set_process(false)
	a.set_physics_process(false)
	a.set_process_input(false)
	a.set_process_unhandled_input(false)
	a.unlocks.saves_enabled=false
	if DisplayServer.get_name()=="headless":a.free();quit(2);return
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_NO_FOCUS,true)
	DisplayServer.window_set_size(Vector2i(2560,1440))
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps=0
	await drawn()
	a._close_development_maps()
	for count in [2000,5000]:
		CombatEffects._profile_clock_usec=100000000
		seed(20261210)
		if not check(setup_roster(count),"large roster setup"):break
		ticks(120)
		await audit("dense"+str(count),true)
		var row:Dictionary=pairs[-1]
		check(row.gpu_frames>0,"actual large GPU batch "+str(count))
		for sample in row.samples:
			check(sample.coverage[3]==count and sample.coverage[4]==0,"all large bodies visible "+str(count))
		a._stop_engine6()
		await drawn()
	CombatEffects._profile_clock_usec=-1
	a.free()
	print("GPU_INFO_LARGE checks=",checks," failed=",failed)
	quit(int(failed or pairs.size()!=2))

extends "res://tests/engine6_village_prepare_matched.gd"
func configure(enabled: bool) -> void:
	var d=a._village_depth
	d.use_native_actor_packet=true
	d.skip_settled_static_props=enabled and feature in ["settled","static_both"]
	d.retain_empty_background=enabled and feature in ["background","static_both"]
	d.use_static_run_meshes=enabled and feature=="mesh"

func measure(location: int,label: String,kind: String) -> void:
	var d=a._village_depth
	var skips: int=d.settled_static_skips
	var background_skips: int=d.background_empty_skips
	var mesh_draws: int=d.static_mesh_draws
	var mesh_builds: int=d.static_mesh_builds
	var before:=pairs.size()
	await super.measure(location,label,kind)
	if pairs.size()==before+2:
		var skip_delta: int=d.settled_static_skips-skips
		var bg_delta: int=d.background_empty_skips-background_skips
		if kind=="mesh":
			check(d.static_mesh_draws>mesh_draws if label=="village" else d.static_mesh_draws==mesh_draws,"atlas mesh candidate / non-atlas negative control")
		else:
			check(skip_delta>0 if kind in ["settled","static_both"] else bg_delta>0,"candidate exercised")
		pairs[-1]["settled_skips"]=skip_delta
		pairs[-1]["background_skips"]=bg_delta
		pairs[-1]["mesh_draws"]=d.static_mesh_draws-mesh_draws
		pairs[-1]["mesh_builds"]=d.static_mesh_builds-mesh_builds

func run() -> void:
	a=load("res://battlefield/arena.tscn").instantiate()
	root.add_child(a)
	a.set_process(false)
	a.set_physics_process(false)
	a.set_process_input(false)
	a.set_process_unhandled_input(false)
	a.unlocks.saves_enabled=false
	if DisplayServer.get_name()=="headless" or a._development_maps==null:
		a.free();quit(2);return
	await drawn()
	a._close_development_maps()
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_NO_FOCUS,true)
	DisplayServer.window_set_size(Vector2i(2560,1440))
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps=0
	await drawn()
	feature="mesh" if "--mesh-only" in OS.get_cmdline_user_args() else "static_both" if "--combined" in OS.get_cmdline_user_args() else "settled" if "--settled-only" in OS.get_cmdline_user_args() else "background"
	if not "--timing-only" in OS.get_cmdline_user_args():
		await pixel_pair(LOC.VILLAGE_ENTRANCE,"entrance")
		await pixel_pair(LOC.VILLAGE_A,"village")
	for spec in [["village",LOC.VILLAGE_A],["entrance",LOC.VILLAGE_ENTRANCE]]:
		await measure(spec[1],spec[0],feature)
	a._perf_village_fade_delta_override=-1.0
	a.free()
	await drawn()
	var file:=FileAccess.open("user://engine6_static_prop_matched.json",FileAccess.WRITE)
	if file==null:failed=true
	else:
		file.store_string(JSON.stringify({"checks":checks,"failed":failed,"pairs":pairs,"pixels":pixels},"  "))
		file.close()
	print("STATIC_PROP_MATCHED checks=",checks," failed=",failed," pairs=",pairs.size()," pixels=",pixels.size())
	quit(int(failed or pairs.size()!=4))

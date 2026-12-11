extends "res://tests/engine6_duel_buffer_profile.gd"
const PATHS=[VillageA.GROUND_PATH,VillageA.BUILDINGS_PATH,VillageA.EXTRA_BUILDINGS_PATH,VillageA.PROPS_PATH,VillageA.BUILDING_COLLISION_PATH,VillageA.EXTRA_BUILDING_COLLISION_PATH,VillageA.PROP_COLLISION_PATH]
var lifecycle: Array=[]

func memory_state(label: String) -> Dictionary:
	var cached: Array=[]
	for path in PATHS:
		if ResourceLoader.has_cached(path):cached.append(path)
	return {"label":label,"cached":cached,"texture_bytes":int(Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED)),"video_bytes":int(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED)),"static_bytes":int(Performance.get_monitor(Performance.MEMORY_STATIC))}

func settle() -> void:
	a._process(0.0)
	for i in 5:await drawn()

func verify_lifecycle() -> void:
	for loc in [LOC.FOREST_PATH,LOC.VILLAGE_ENTRANCE,LOC.VILLAGE_A,LOC.LORD_DUEL,LOC.FOREST_PATH,LOC.VILLAGE_A,LOC.LORD_DUEL]:
		if not check(setup_normal(loc,1 if loc==LOC.LORD_DUEL else 0),"resource setup"):return
		await settle()
		var row:=memory_state(str(loc))
		lifecycle.append(row)
		print("RESOURCE_LIFECYCLE ",JSON.stringify(row))
		var expected: Array=[]
		if loc==LOC.VILLAGE_A:expected=PATHS.slice(0,4)
		elif loc==LOC.VILLAGE_ENTRANCE:expected=[PATHS[1],PATHS[3]]
		check(row.cached==expected,"stage-owned resources "+str(loc)+" "+str(row.cached))
		a._stop_engine6()
		await drawn()
	# Recreate the old permanent reference set without changing source art.
	var base:=memory_state("boss_lazy")
	var pinned: Array[Texture2D]=[]
	for path in PATHS:pinned.append(load(path) as Texture2D)
	await settle()
	var eager:=memory_state("boss_eager_control")
	pinned.clear()
	await settle()
	var released:=memory_state("boss_released")
	lifecycle.append_array([base,eager,released])
	print("RESOURCE_CONTROL ",JSON.stringify([base,eager,released]))
	check(eager.cached.size()==PATHS.size() and released.cached.is_empty(),"control releases all seven textures")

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
	await verify_lifecycle()
	if not failed:
		RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(),true)
		for spec in case_specs:
			await run_sample(spec)
			a._stop_engine6()
			await drawn()
			if failed:break
	a.free()
	await drawn()
	var f:=FileAccess.open("user://engine6_resource_lifecycle.json",FileAccess.WRITE)
	if f!=null:
		f.store_string(JSON.stringify({"lifecycle":lifecycle,"checks":checks,"failed":failed,"rendered_failed":failed,"complete":tail_rows.size()==case_specs.size(),"rows":tail_rows,"renderer":"GL Compatibility RTX 3060 Ti" if RenderingServer.get_current_rendering_method()=="gl_compatibility" and RenderingServer.get_video_adapter_name().contains("RTX 3060 Ti") else RenderingServer.get_current_rendering_method()+" "+RenderingServer.get_video_adapter_name(),"cap":Engine.max_fps,"vsync":DisplayServer.window_get_vsync_mode()},"  "))
		f.close()
	else:failed=true
	print("RESOURCE_LIFECYCLE_TEST checks=",checks," failed=",failed)
	quit(int(failed or tail_rows.size()!=case_specs.size()))

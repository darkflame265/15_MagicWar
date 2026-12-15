extends "res://tests/engine6_duel_buffer_profile.gd"
const PATHS=[VillageA.GROUND_PATH,VillageA.BUILDINGS_PATH,VillageA.EXTRA_BUILDINGS_PATH,VillageA.PROPS_PATH,VillageA.BUILDING_COLLISION_PATH,VillageA.EXTRA_BUILDING_COLLISION_PATH,VillageA.PROP_COLLISION_PATH]
const ENTRANCE_ART=[VillageEntrance.ENTRANCE_GROUND_PATH,VillageEntrance.STRUCTURES_PATH, VillageEntrance.ROADSIDE_STALL_PATH, VillageEntrance.STABLE_ART_PATH,
	VillageEntrance.ENTRANCE_REPLACEMENTS[VillageEntrance.THATCHED_HOUSE_INDEX][0], VillageEntrance.ENTRANCE_REPLACEMENTS[VillageEntrance.HAYSTACK_INDEX][0], VillageEntrance.ENTRANCE_REPLACEMENTS[VillageEntrance.HAYBALE_INDEX][0]]
const ENTRANCE_MASKS=[VillageEntrance.STRUCTURE_MASK_PATH,VillageEntrance.ROADSIDE_STALL_MASK_PATH,VillageEntrance.STABLE_MASK_PATH,
	VillageEntrance.ENTRANCE_REPLACEMENTS[VillageEntrance.THATCHED_HOUSE_INDEX][1], VillageEntrance.ENTRANCE_REPLACEMENTS[VillageEntrance.HAYSTACK_INDEX][1], VillageEntrance.ENTRANCE_REPLACEMENTS[VillageEntrance.HAYBALE_INDEX][1]]
const GATE_ART=[LordGate.APPROACH_GROUND_PATH,LordGate.GATEHOUSE_PATH,LordGate.OAK_DOOR_PATH,LordGate.WORN_GROUND_PATH,LordGate.SCENERY_TEXTURE_PATHS[1],LordGate.SCENERY_TEXTURE_PATHS[2]]
const GATE_EXTRA=[LordGate.LOW_WALL_PATH,LordGate.COURTYARD_PATH,LordGate.HALL_BACKGROUND_PATH,LordGate.LOW_WALL_MASK_PATH,LordGate.GUARD_POST_MASK_PATH]
var lifecycle: Array=[]
var regression_repeat:=false
var stage_paths: Array=PATHS+ENTRANCE_ART+ENTRANCE_MASKS+GATE_ART+GATE_EXTRA

func memory_state(label: String) -> Dictionary:
	var cached: Array=[]
	for path in stage_paths:
		if ResourceLoader.has_cached(path):cached.append(path)
	return {"label":label,"cached":cached,"texture_bytes":int(Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED)),"video_bytes":int(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED)),"static_bytes":int(Performance.get_monitor(Performance.MEMORY_STATIC))}

func settle() -> void:
	a._process(0.0)
	for i in 5:await drawn()

func verify_lifecycle() -> void:
	for loc in [LOC.FOREST_PATH,LOC.VILLAGE_ENTRANCE,LOC.VILLAGE_A,LOC.LORD_GATE,LOC.LORD_COURTYARD,LOC.LORD_HALL,LOC.LORD_DUEL,LOC.FOREST_PATH,LOC.VILLAGE_ENTRANCE,LOC.LORD_GATE,LOC.LORD_DUEL]:
		var started:=Time.get_ticks_usec()
		if not check(setup_normal(loc,1 if loc==LOC.LORD_DUEL else 0),"resource setup"):return
		var setup_ms: float=(Time.get_ticks_usec()-started)/1000.0
		await settle()
		var row:=memory_state(str(loc))
		row["setup_ms"]=setup_ms
		lifecycle.append(row)
		print("RESOURCE_LIFECYCLE ",JSON.stringify(row))
		var expected: Array=[]
		if loc==LOC.VILLAGE_A:expected=PATHS.slice(0,4)+[VillageEntrance.ROADSIDE_STALL_PATH,ENTRANCE_ART[5],ENTRANCE_ART[6]]
		elif loc==LOC.VILLAGE_ENTRANCE:expected=[PATHS[1],PATHS[3]]+ENTRANCE_ART
		elif loc==LOC.LORD_GATE:expected=GATE_ART+[LordGate.LOW_WALL_PATH]
		elif loc==LOC.LORD_COURTYARD:expected=[LordGate.LOW_WALL_PATH]
		elif loc==LOC.LORD_HALL:expected=[LordGate.HALL_BACKGROUND_PATH]
		check(row.cached==expected,"stage-owned resources "+str(loc)+" "+str(row.cached))
		a._stop_engine6()
		await drawn()
	# Recreate the old permanent reference set without changing source art.
	var base:=memory_state("boss_lazy")
	var pinned: Array[Texture2D]=[]
	for path in stage_paths:pinned.append(load(path) as Texture2D)
	await settle()
	var eager:=memory_state("boss_eager_control")
	pinned.clear()
	await settle()
	var released:=memory_state("boss_released")
	lifecycle.append_array([base,eager,released])
	print("RESOURCE_CONTROL ",JSON.stringify([base,eager,released]))
	check(eager.cached.size()==stage_paths.size() and released.cached.is_empty(),"control releases all stage textures")

func run() -> void:
	regression_repeat=false
	case_specs=[]
	if regression_repeat:
		case_specs=[["gate",LOC.LORD_GATE,4.0,0],["courtyard",LOC.LORD_COURTYARD,4.0,0],["hall",LOC.LORD_HALL,4.0,0]]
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
	if not regression_repeat:
		for cycle in 2:
			await verify_lifecycle()
			if failed:break
	if not failed:
		RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(),true)
		for spec in case_specs:
			await run_sample(spec)
			a._stop_engine6()
			await drawn()
			if failed:break
	a.free()
	await drawn()
	var f:=FileAccess.open("user://engine6_regression_repeat.json" if regression_repeat else "user://engine6_repeated_lifecycle.json",FileAccess.WRITE)
	if f!=null:
		f.store_string(JSON.stringify({"lifecycle":lifecycle,"checks":checks,"failed":failed,"rendered_failed":failed,"complete":not regression_repeat and tail_rows.size()==case_specs.size(),"regression_repeat":regression_repeat,"rows":tail_rows,"renderer":"GL Compatibility RTX 3060 Ti" if RenderingServer.get_current_rendering_method()=="gl_compatibility" and RenderingServer.get_video_adapter_name().contains("RTX 3060 Ti") else RenderingServer.get_current_rendering_method()+" "+RenderingServer.get_video_adapter_name(),"cap":Engine.max_fps,"vsync":DisplayServer.window_get_vsync_mode()},"  "))
		f.close()
	else:failed=true
	print("RESOURCE_LIFECYCLE_TEST checks=",checks," failed=",failed)
	quit(int(failed or tail_rows.size()!=case_specs.size()))

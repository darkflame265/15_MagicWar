extends "res://tests/engine6_tail_profile.gd"

func _initialize() -> void:
	case_specs=[
		["forest",LOC.FOREST_PATH,4.0,0],
		["entrance",LOC.VILLAGE_ENTRANCE,4.0,0],
		["village",LOC.VILLAGE_A,4.0,0],
		["gate",LOC.LORD_GATE,4.0,0],
		["courtyard",LOC.LORD_COURTYARD,4.0,0],
		["hall",LOC.LORD_HALL,4.0,0],
		["boss1",LOC.LORD_DUEL,8.0,1],
		["boss2",LOC.LORD_DUEL,8.0,2]]
	run.call_deferred()

func setup_normal(location: int,phase: int) -> bool:
	var ok:=super.setup_normal(location,phase)
	Engine.max_fps=0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	print("DUEL_BUFFER_RUNTIME cap=",Engine.max_fps," vsync=",DisplayServer.window_get_vsync_mode())
	return ok and Engine.max_fps==0 and DisplayServer.window_get_vsync_mode()==DisplayServer.VSYNC_DISABLED

func run_sample(spec: Array) -> void:
	await super.run_sample(spec)
	if failed:return
	if spec[1]==LOC.FOREST_PATH:
		check(a._native_world_forest_owner==a.forest and a._native_world_prefix.visible,"forest background owner")
		check(a._native_world_player.visible==a._forest_player_split_active,"forest player depth owner")
		check(a._native_world_shield.visible,"forest common shield")
		a._perf_retain_forest_world=false
		a._process(0.0)
		await drawn()
		check(not a._native_world_prefix.visible,"forest inline diagnostic")
		a._perf_retain_forest_world=true
		a._process(0.0)
		await drawn()
		check(a._native_world_prefix.visible,"forest retained restoration")
	elif spec[3]>0:
		check(a._engine6.host.has_method("campaign_duel_batch"),"new native batch present")
		check(a._engine6.use_duel_batch,"new native batch enabled")

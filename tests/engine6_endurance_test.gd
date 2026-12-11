extends "res://tests/engine6_tail_profile.gd"
# One rendered process, uncapped 1440p. Active performance fixtures deliberately
# use durable HP and scripted events; this is not a normal-play balance test.
var current_label:=""
var next_observation:=0
var releases: Array=[]
func observe() -> void:
	if current_label.is_empty() or not is_instance_valid(a._engine6):return
	var now:=Time.get_ticks_msec()
	if now<next_observation:return
	next_observation=now+10000
	memory_sample(current_label+"_during")
func reset_case(label: String) -> void:
	var refs: Array[WeakRef]=[weakref(a.battle),weakref(a._entry_map()),weakref(a._engine6),weakref(a._engine6.host if is_instance_valid(a._engine6) else null),weakref(a.village),weakref(a.field_boss)]
	a._reset_forest()
	a._process(DT)
	for i in 20:await drawn()
	var retained: Array[int]=[]
	for i in refs.size():
		if refs[i].get_ref()!=null:retained.append(i)
	releases.append({"label":label,"retained":retained})
	check(retained.is_empty(),"release "+label)
	memory_sample(label+"_reset")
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
	RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(),true)
	await drawn()
	await drawn()
	memory_sample("boot")
	process_frame.connect(observe)
	for spec in [["village",LOC.VILLAGE_A,30.0,0],["compact5000_a",-1,60.0,0],["boss2",LOC.LORD_DUEL,30.0,2],["compact5000_b",-1,60.0,0]]:
		if failed:break
		current_label=spec[0]
		next_observation=Time.get_ticks_msec()+10000
		await run_sample(spec)
		current_label=""
		await reset_case(spec[0])
	process_frame.disconnect(observe)
	a.free()
	for i in 20:await drawn()
	memory_sample("arena_free")
	var f:=FileAccess.open("user://engine6_endurance.json",FileAccess.WRITE)
	if f!=null:
		f.store_string(JSON.stringify({"rows":tail_rows,"memory":memory,"release":releases,"checks":checks,"failed":failed},"  "))
		f.close()
	else:failed=true
	print("ENGINE6_ENDURANCE rows=",tail_rows.size()," checks=",checks," failed=",failed)
	quit(int(failed or tail_rows.size()!=4))

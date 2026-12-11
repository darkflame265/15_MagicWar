extends "res://tests/engine6_scalable_profile.gd"

var matched_rows: Array=[]
func _initialize() -> void:
	run.call_deferred()

func stats(values: PackedFloat64Array) -> Dictionary:
	values.sort()
	var total:=0.0
	for value in values:total+=value
	return {"mean_ms":total/values.size(),"p99_ms":values[ceili(values.size()*.99)-1],"samples":values.size(),"fps":1000.0*values.size()/total}

func apply_mode(mode: bool,phase: int,original: Shader,optimized: Shader) -> void:
	if phase==0:
		a._perf_reuse_forest_occlusion=mode
		a._forest_occlusion_cache.clear()
	else:
		for sprite: Sprite2D in [a._lord_presentation._ground,a._lord_presentation._aura]:
			var mat: ShaderMaterial=sprite.material
			var inputs: Dictionary={}
			for name in ["clock","age","power","casting","layer_mode"]:inputs[name]=mat.get_shader_parameter(name)
			mat.shader=optimized if mode else original
			for name in inputs:mat.set_shader_parameter(name,inputs[name])
		a._lord_presentation._uniform_key.clear()

func sample(phase: int) -> void:
	if not check(setup_normal(LOC.FOREST_PATH if phase==0 else LOC.LORD_DUEL,phase),"matched setup"):return
	var control:=Shader.new()
	control.code=CONTROL_SHADER
	var optimized:=Shader.new()
	optimized.code=EXPERIMENT_SHADER
	a._hud_metrics_at=Time.get_ticks_usec()+100000000
	a._perf_render_fraction_override=.5
	CombatEffects.pause_clock()
	var checksum: String=a._engine6.statistics().checksum
	var clock: float=a.barriers.clock
	for mode in [false,true,true,false]:
		apply_mode(mode,phase,control,optimized)
		for i in 30:
			a._process(0.0)
			await drawn()
		var values:=PackedFloat64Array()
		# No physics between paired samples. Measure actual frame intervals,
		# not a wall-clock batch of queued draw calls.
		var previous:=Time.get_ticks_usec()
		var start:=previous
		while Time.get_ticks_usec()-start<2000000:
			a._process(0.0)
			await drawn()
			var now:=Time.get_ticks_usec()
			values.append((now-previous)/1000.0)
			previous=now
		var row: Dictionary={"phase":phase,"optimized":mode,"frame":stats(values)}
		matched_rows.append(row)
		print("SCALABLE_MATCHED ",JSON.stringify(row))
	check(checksum==a._engine6.statistics().checksum and clock==a.barriers.clock,"fixed simulation state")
	apply_mode(false,phase,control,optimized)
	CombatEffects.resume_clock()
	a._perf_render_fraction_override=-1.0
	a._stop_engine6()
	await drawn()

func run() -> void:
	a=load("res://battlefield/arena.tscn").instantiate()
	root.add_child(a)
	a.set_process(false)
	a.set_physics_process(false)
	a.set_process_input(false)
	a.set_process_unhandled_input(false)
	a.unlocks.saves_enabled=false
	await drawn()
	a._close_development_maps()
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_NO_FOCUS,true)
	DisplayServer.window_set_size(Vector2i(2560,1440))
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps=0
	await drawn()
	await sample(0)
	await sample(2)
	a.free()
	await drawn()
	var f:=FileAccess.open("user://engine6_scalable_matched.json",FileAccess.WRITE)
	if f!=null:f.store_string(JSON.stringify({"matched_rows":matched_rows,"checks":checks,"failed":failed},"  "))
	print("SCALABLE_MATCHED_TEST checks=",checks," failed=",failed)
	quit(int(failed or matched_rows.size()!=8))

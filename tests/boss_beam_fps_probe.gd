extends "res://tests/engine6_lord_layer_profile.gd"
# Real-time gameplay samples plus identical frozen-scene paired beam rendering.
var output: Array=[]
const Paths = preload("res://battlefield/encounters/lord_beam_paths.gd")

func uncapped() -> void:
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_NO_FOCUS,true)
	DisplayServer.window_set_size(Vector2i(1920,1080))
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps=0

func stat_frame(values: PackedFloat64Array) -> Dictionary:
	if values.is_empty():
		return {"samples":0}
	var v:=values.duplicate()
	v.sort()
	var total:=0.0
	for x in v:total+=x
	return {"samples":v.size(),"fps":1000.0*v.size()/total,"mean_ms":total/v.size(),"p50_ms":v[clampi(ceili(v.size()*.5)-1,0,v.size()-1)],"p95_ms":v[clampi(ceili(v.size()*.95)-1,0,v.size()-1)],"p99_ms":v[clampi(ceili(v.size()*.99)-1,0,v.size()-1)],"max_ms":v[-1]}

func prepare_phase(phase: int) -> bool:
	if not setup(1):
		return false
	if phase==2:
		var boss: Mage=a.field_boss
		boss.begin_awakening(a.barriers.clock)
		for i in 180:
			a._physics_process(DT)
		print("PHASE2_PREP phase=",boss.phase," awakening=",boss.awakening," hp=",boss.hp," clock=",a.barriers.clock)
		return boss.phase==2 and not boss.awakening and is_instance_valid(a._engine6)
	return true

func force_warning(boss: Mage) -> void:
	boss.active=true
	boss.awakening=false
	boss.stun_until=-INF
	boss.opening_done=true
	boss.defense=""
	boss.pattern_field.clear()
	boss.blades.clear()
	boss.convergence_queue.clear()
	boss.aiming=true
	boss.spell=Mage.Spell.BEAM
	boss.wave=0
	boss.aim=boss.position.direction_to(a.bodies[0])
	if boss.aim.is_zero_approx():boss.aim=Vector2.DOWN
	boss.cast_at=a.barriers.clock
	boss.cast_duration=float(boss.tuning.beam[2])
	boss.next_at=boss.cast_at+boss.cast_duration
	boss.beam_until=-INF
	boss.arena_field=a.battle.field
	boss._prepare_beam()

func sample_live(phase: int) -> void:
	if not prepare_phase(phase):
		check(false,"setup live "+str(phase))
		return
	uncapped()
	var boss: Mage=a.field_boss
	a._combat_profile.enabled=false
	# Warm up renderer without advancing the battle.
	for i in 180:
		a._process(0.0)
		await drawn()
	force_warning(boss)
	a.set_process(true)
	a.set_physics_process(true)
	var start:=Time.get_ticks_usec()
	var prior:=start
	var begin_steps: int=a._engine6.step_count
	var legacy: int=a._engine6.statistics().legacy_ai_ticks
	var frames:=PackedFloat64Array()
	var warning:=PackedFloat64Array()
	var beam:=PackedFloat64Array()
	var other:=PackedFloat64Array()
	var peak:=0
	var start_units: int=a.battle.counts.x
	var peak_segments:=0
	while Time.get_ticks_usec()-start<8000000:
		await process_frame
		var now:=Time.get_ticks_usec()
		var ms: float=(now-prior)/1000.0
		prior=now
		# Exclude only the first transition frame, not the warning itself.
		if now-start>100000:
			frames.append(ms)
			if boss.aiming and boss.spell==Mage.Spell.BEAM:
				warning.append(ms)
			elif a.barriers.clock<boss.beam_until:
				beam.append(ms)
			else:other.append(ms)
		peak=maxi(peak,a.bullets.count)
		peak_segments=maxi(peak_segments,boss.beam_live_segments.size()/2)
		if not is_instance_valid(a._engine6) or boss.hp<=0 or boss.phase!=phase:
			break
	a.set_process(false)
	a.set_physics_process(false)
	var valid: bool=is_instance_valid(a._engine6)
	var row: Dictionary={"kind":"live","phase":phase,"frame":stat_frame(frames),"warning":stat_frame(warning),"beam":stat_frame(beam),"other":stat_frame(other),"peak_bullets":peak,"peak_segments":peak_segments,"start_units":start_units,"end_units":a.battle.counts.x,"end_hp":boss.hp,"end_phase":boss.phase,"seconds":(Time.get_ticks_usec()-start)/1000000.0,"ticks":a._engine6.step_count-begin_steps if valid else -1,"legacy":a._engine6.statistics().legacy_ai_ticks-legacy if valid else -1}
	output.append(row)
	print("BOSS_FPS ",JSON.stringify(row))
	check(valid and row.legacy==0 and row.ticks>0 and beam.size()>0,"live native sample phase "+str(phase))

func sample_matched() -> void:
	if not prepare_phase(2):
		check(false,"setup matched")
		return
	uncapped()
	var boss: Mage=a.field_boss
	force_warning(boss)
	var origin:=boss.position
	var axis:=boss.aim
	var bounds:=boss.arena_field
	var paths: Array=[Paths.build(origin,axis,bounds,3,false),Paths.build(origin,axis,bounds,3,true)]
	var frames: Array[PackedFloat64Array]=[PackedFloat64Array(),PackedFloat64Array()]
	var trace: Array[PackedFloat64Array]=[PackedFloat64Array(),PackedFloat64Array()]
	var segment_counts: Array=[0,0]
	boss.aiming=false
	boss.beam_started=a.barriers.clock-0.5
	boss.beam_until=a.barriers.clock+1.0
	var checksum: String=a._engine6.statistics().checksum
	var tick: int=a._engine6.step_count
	var initial_bullets: int=a.bullets.count
	# Same geometry origin, allies, camera, clock and phase in both modes.
	# Alternate AB/BA blocks and omit first 10 frames per block for warmup.
	for block in 8:
		var mode:=block%2 if block%4<2 else 1-block%2
		boss.beam_paths.assign(paths[mode])
		boss.beam_warning_segments=Paths.segments(boss.beam_paths)
		boss._beam_path_revision+=1
		boss._trace_beam(Vector2.INF,a.barriers,0.0)
		segment_counts[mode]=boss.beam_live_segments.size()/2
		a._lord_layer_owner=0
		# Physics trace cost measured independently from the frozen render frames.
		for i in 180:
			var t:=Time.get_ticks_usec()
			boss._trace_beam(Vector2.INF,a.barriers,0.0)
			trace[mode].append((Time.get_ticks_usec()-t)/1000.0)
		for i in 130:
			var t:=Time.get_ticks_usec()
			a._process(0.0)
			await drawn()
			if i>=10:frames[mode].append((Time.get_ticks_usec()-t)/1000.0)
	for mode in 2:
		var row: Dictionary={"kind":"matched_render","reflection":mode==1,"segments":segment_counts[mode],"frame":stat_frame(frames[mode]),"trace_cpu":stat_frame(trace[mode]),"same_state":checksum==a._engine6.statistics().checksum and tick==a._engine6.step_count and initial_bullets==a.bullets.count,"units":a.battle.counts.x,"bullets":initial_bullets}
		output.append(row)
		print("BOSS_FPS ",JSON.stringify(row))
		check(row.same_state and row.segments==(6 if mode else 3),"matched snapshot")
	# Last AB/BA block is the direct control. Capture is not visual certification.
	var img:=root.get_texture().get_image()
	img.save_png("user://boss_beam_fps_direct_control.png")

func run() -> void:
	if DisplayServer.get_name()=="headless":
		printerr("Rendered run required")
		quit(1)
		return
	a=load("res://battlefield/arena.tscn").instantiate()
	root.add_child(a)
	a.set_process(false)
	a.set_physics_process(false)
	a.set_process_input(false)
	a.set_process_unhandled_input(false)
	a.unlocks.saves_enabled=false
	uncapped()
	await drawn()
	print("BOSS_FPS_ENV ",JSON.stringify({"window":str(DisplayServer.window_get_size()),"viewport":str(root.size),"vsync":DisplayServer.window_get_vsync_mode(),"max_fps":Engine.max_fps,"gpu":RenderingServer.get_video_adapter_name(),"api":RenderingServer.get_video_adapter_api_version()}))
	await sample_live(1)
	await sample_live(2)
	await sample_matched()
	a.free()
	var file:=FileAccess.open("user://boss_beam_fps_probe.json",FileAccess.WRITE)
	if file!=null:file.store_string(JSON.stringify({"rows":output,"checks":checks,"failed":failed},"  "))
	print("BOSS_FPS_COMPLETE checks=",checks," failed=",failed)
	quit(int(failed))

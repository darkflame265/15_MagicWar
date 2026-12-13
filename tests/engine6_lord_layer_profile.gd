extends SceneTree
const DT := 1.0/60.0
const LOC := DevelopmentMapMenu.Location
const Mage = preload("res://battlefield/encounters/lord_mage.gd")
var a
var failed := false
var checks := 0
var rows: Array = []
var captures: Array = []
var matched_rows: Array = []
var preparations: Array = []

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks+=1
	if not ok:
		failed=true
		printerr("FAIL ",label)

func drawn() -> void:
	await process_frame
	if DisplayServer.get_name()!="headless":
		await RenderingServer.frame_post_draw

func setup(phase: int) -> bool:
	seed(20261210)
	a._development_maps._campaign_ai.select(5)
	a._development_maps._campaign_record.button_pressed=false
	a._start_development_map(LOC.LORD_DUEL if phase>0 else LOC.LORD_HALL)
	a.set_process(false)
	a.set_physics_process(false)
	a.unlocks.saves_enabled=false
	a.player_target.max_hp=10000.0
	a.player_hp=10000.0
	for squad in a.battle.squads:
		for unit in squad.soldiers:
			unit.hp=10000.0
			unit.max_hp=10000.0
	a._begin_entry_combat()
	for i in 720:
		if is_instance_valid(a._engine6) or a._engine6_failed:
			break
		a._physics_process(DT)
	if not is_instance_valid(a._engine6):
		return false
	if phase==2:
		a.field_boss.personal_shield.interrupt(a.barriers.clock,a.field_boss.attack_center())
		a.bullets.spawn(a.field_boss.attack_center()+Vector2(0,8),Vector2.UP*500,0,1000,1.0,0,true)
		for i in 165:
			a._physics_process(DT)
	else:
		for i in 60:
			a._physics_process(DT)
	return phase==0 or a.field_boss.phase==phase

func verify_layers() -> void:
	var boss: Mage=a.field_boss
	var library= boss.grimoire_visual.library
	check(library.cache.size()==8 and library.cold_load_count==8,"all eight books prepared on entry")
	for pattern in library.NAMES.size():
		var tex: Texture2D=library.get_book(pattern)
		check(tex!=null and tex.get_size()==Vector2(1536,1152),"prepared spell texture %d"%pattern)
	check(library.cold_load_count==8,"all casts hit prepared book cache")
	var point: Vector2=boss.position
	a._perf_force_full_lord_draw=false
	a._refresh_lord_visual()
	await drawn()
	var prior: int=a._lord_layer_draws
	var layer: Node2D=a._lord_tick_layers[Mage.VisualLayer.BODY]
	check(layer.visible,"body visible")
	a._sync_lord_tick_layers(point+Vector2(13,7))
	check(layer.position==point+Vector2(13,7),"local interpolation independent of commands")
	check(a._lord_tick_layers[Mage.VisualLayer.PATTERN].position==Vector2.ZERO,"world layer remains absolute")
	await drawn()
	check(a._lord_layer_draws==prior,"same tick does not rebuild body")
	a._refresh_lord_visual()
	a._physics_process(DT)
	a._refresh_lord_visual()
	await drawn()
	check(a._lord_layer_draws>prior,"next tick updates body")
	a._perf_force_full_lord_draw=true
	a._refresh_lord_visual()
	for n in a._lord_tick_layers:
		check(not n.visible,"diagnostic path excludes retained layer")
	a._perf_force_full_lord_draw=false
	a._refresh_lord_visual()
	await drawn()
	check(layer.visible,"switch restores body")

func capture_pair(label: String) -> void:
	# Freeze combat and the wall-clock feedback; keep exact world and boss pose.
	var boss: Mage=a.field_boss
	boss.previous=boss.position
	a._perf_render_fraction_override=0.5
	CombatEffects.pause_clock()
	a._perf_force_full_lord_draw=true
	a._process(0.0)
	await drawn()
	var old:=root.get_texture().get_image()
	a._perf_force_full_lord_draw=false
	a._refresh_lord_visual(0.0)
	await drawn()
	var new:=root.get_texture().get_image()
	old.save_png("user://lord_layer_%s_full.png"%label)
	new.save_png("user://lord_layer_%s_retained.png"%label)
	captures.append(label)
	CombatEffects.resume_clock()
	a._perf_render_fraction_override=-1.0

func stats(values: PackedFloat64Array) -> Dictionary:
	values.sort()
	var sum:=0.0
	for v in values:
		sum+=v
	return {"samples":values.size(),"mean_ms":sum/values.size(),"p99_ms":values[ceili(values.size()*.99)-1],"max_ms":values[-1]}

func sample(phase: int, full: bool) -> void:
	# Same active-state snapshot for each adjacent pair. Explicitly advance
	# one fixed simulation tick per four rendered frames for the trace.
	if not setup(phase):
		check(false,"import phase %s"%phase)
		return
	a._perf_force_full_lord_draw=full
	var frames:=PackedFloat64Array()
	var start_draws: int=a._lord_layer_draws
	var ai_ticks: int=a._engine6.step_count
	var peak:=0
	var boss_start: float=a.field_boss.hp if phase>0 else 0.0
	var start_count: int=a.battle.counts.x+a.battle.counts.y
	a._combat_profile.begin(60.0)
	a._combat_profile.campaign_detail=true
	a._combat_profile.start_usec=Time.get_ticks_usec()-2000000
	for tick in 180:
		a._physics_process(DT)
		peak=maxi(peak,a.bullets.count)
		for f in 4:
			var start:=Time.get_ticks_usec()
			a._process(DT/4.0)
			await drawn()
			var ms: float=(Time.get_ticks_usec()-start)/1000.0
			if tick>=30:
				frames.append(ms)
	if not is_instance_valid(a._engine6):
		check(false,"native engine ended")
		return
	var m:=stats(frames)
	var metrics: Dictionary={}
	for label in ["lord_draw_cpu","lord_layer_draw_cpu","lord_visual_sync","world_draw_cpu","physics_total"]:
		var values: PackedFloat64Array=a._combat_profile.samples.get(label,PackedFloat64Array())
		if not values.is_empty():
			var st:=stats(values)
			metrics[label]=st
	var native: Dictionary=a._engine6.statistics()
	var row: Dictionary={"phase":phase,"full":full,"frame":m,"draws":a._lord_layer_draws-start_draws,"peak_bullets":peak,"start_hp":boss_start,"end_hp":a.field_boss.hp if phase>0 else 0.0,"start_units":start_count,"end_units":a.battle.counts.x+a.battle.counts.y,"ticks":a._engine6.step_count-ai_ticks,"native":native,"metrics":metrics}
	rows.append(row)
	print("LORD_LAYER_SAMPLE phase=",phase," full=",full," fps=",1000.0/m.mean_ms," p99=",m.p99_ms," max=",m.max_ms," layer_draws=",row.draws," peak=",peak," ticks=",row.ticks)
	check(row.ticks==180 and native.legacy_ai_ticks==0,"fixed ticks and native AI")
	a._combat_profile.enabled=false

# Each physics tick is executed ONCE. Both render modes consume the
# same snapshot and interpolation fractions. Alternate first/second order.
func matched_pair(phase: int) -> void:
	if not setup(phase):
		check(false,"matched setup phase %d"%phase)
		return
	var boss: Mage=a.field_boss
	var lib= boss.grimoire_visual.library
	preparations.append({"phase":phase,"textures":lib.cache.size(),"load_count":lib.cold_load_count,"total_ms":lib.cold_load_usec/1000.0,"max_ms":lib.cold_load_max_usec/1000.0})
	var frames: Array[PackedFloat64Array]=[PackedFloat64Array(),PackedFloat64Array()]
	var cpu: Array[PackedFloat64Array]=[PackedFloat64Array(),PackedFloat64Array()]
	var scopes:=["lord_draw_cpu","lord_layer_draw_cpu","lord_visual_sync"]
	var peak:=0
	var initial_steps: int=a._engine6.step_count
	var start_hp: float=boss.hp
	var start_units: int=a.battle.counts.x+a.battle.counts.y
	var exact:=true
	a._combat_profile.begin(60.0)
	a._combat_profile.campaign_detail=true
	a._combat_profile.start_usec=Time.get_ticks_usec()-2000000
	for tick in 180:
		a._physics_process(DT)
		peak=maxi(peak,a.bullets.count)
		var before: String=a._engine6.statistics().checksum
		var hp: float=boss.hp
		var bullets_count: int=a.bullets.count
		var clock: float=a.barriers.clock
		CombatEffects.pause_clock()
		for k in 2:
			var variant: int=(k+tick)%2
			a._perf_force_full_lord_draw=variant==0
			for f in 4:
				a._perf_render_fraction_override=float(f)/4.0
				var offsets: Array[int]=[]
				for label in scopes:
					offsets.append(a._combat_profile.samples.get(label,PackedFloat64Array()).size())
				var start:=Time.get_ticks_usec()
				a._process(0.0)
				await drawn()
				var ms: float=(Time.get_ticks_usec()-start)/1000.0
				var draw_ms:=0.0
				for i in scopes.size():
					var values: PackedFloat64Array=a._combat_profile.samples.get(scopes[i],PackedFloat64Array())
					for n in range(offsets[i],values.size()):
						draw_ms+=values[n]
				if tick>=30:
					frames[variant].append(ms)
					cpu[variant].append(draw_ms)
		CombatEffects.resume_clock()
		exact=exact and a._engine6.statistics().checksum==before and boss.hp==hp and a.bullets.count==bullets_count and a.barriers.clock==clock
	a._perf_render_fraction_override=-1.0
	a._perf_force_full_lord_draw=false
	a._combat_profile.enabled=false
	check(exact,"both modes same combat state phase %d"%phase)
	check(a._engine6.step_count-initial_steps==180 and a._engine6.statistics().legacy_ai_ticks==0,"matched ticks phase %d"%phase)
	check(lib.cold_load_count==8,"no grimoire cold loads during render phase %d"%phase)
	for v in 2:
		var row: Dictionary={"phase":phase,"full":v==0,"frame":stats(frames[v]),"boss_draw_and_sync":stats(cpu[v]),"peak_bullets":peak,"start_hp":start_hp,"end_hp":boss.hp,"start_units":start_units,"end_units":a.battle.counts.x+a.battle.counts.y,"ticks":180,"same_state":exact,"checksum":a._engine6.statistics().checksum}
		matched_rows.append(row)
		print("MATCHED_LORD ",JSON.stringify(row))

func run() -> void:
	a=load("res://battlefield/arena.tscn").instantiate()
	root.add_child(a)
	a.set_process(false)
	a.set_physics_process(false)
	a.set_process_input(false)
	a.set_process_unhandled_input(false)
	a.unlocks.saves_enabled=false
	if DisplayServer.get_name()!="headless":
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
		DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_NO_FOCUS,true)
		DisplayServer.window_set_size(Vector2i(1920,1080))
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		Engine.max_fps=0
	check(setup(1),"phase1 setup")
	if not failed:
		await verify_layers()
		if DisplayServer.get_name()!="headless":
			await capture_pair("phase1")
			var boss: Mage=a.field_boss
			var p: Vector2=boss.position
			boss.pattern_field.add_line(p-Vector2(300,0),p+Vector2(300,0),25,a.barriers.clock-0.2,0.6,1,Color.WHITE)
			boss.pattern_field.add_circle(p+Vector2(150,80),50,a.barriers.clock-0.1,0.8,1,Color.WHITE)
			boss.aiming=true
			boss.spell=Mage.Spell.BEAM
			boss.cast_at=a.barriers.clock-0.2
			boss.cast_duration=0.6
			boss._prepare_beam()
			a._lord_layer_owner=0
			await capture_pair("warning")
			boss.aiming=false
			boss.beam_until=a.barriers.clock+0.2
			boss.beam_started=a.barriers.clock-0.2
			boss._trace_beam(a.bodies[0],a.barriers,0.0)
			a._lord_layer_owner=0
			await capture_pair("beam")
		check(setup(2),"phase2 setup")
		if not failed and DisplayServer.get_name()!="headless":
			await capture_pair("phase2")
	if not failed:
		a._start_development_map(LOC.LORD_HALL)
		a._refresh_lord_visual()
		check(not a._lord_visual.visible and a._lord_layer_owner==0,"clear boss ownership on leaving")
	if not failed and DisplayServer.get_name()!="headless":
		if "--matched-only" in OS.get_cmdline_user_args():
			for phase in [1,2]:
				await matched_pair(phase)
				if failed:
					break
		else:
			for spec in [[0,false],[1,true],[1,false],[2,false],[2,true],[1,false],[1,true]]:
				await sample(spec[0],spec[1])
				if failed:
					break
	a.free()
	await drawn()
	var file:=FileAccess.open("user://engine6_lord_layer_headless.json" if DisplayServer.get_name()=="headless" else "user://engine6_lord_layer_profile.json",FileAccess.WRITE)
	if file!=null:
		file.store_string(JSON.stringify({"rows":rows,"matched":matched_rows,"preparations":preparations,"captures":captures,"checks":checks,"failed":failed},"  "))
		file.close()
	else:
		failed=true
	print("LORD_LAYER_TEST checks=",checks," failed=",failed," rows=",rows.size()," matched=",matched_rows.size())
	quit(int(failed))

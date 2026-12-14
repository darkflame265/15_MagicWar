extends "res://tests/engine6_boss_overlay_profile.gd"
var matched: Array=[]
var phase_traces: Dictionary={}
var impact_probe:=false
var native_impact_probe:=false
var impact_pixels: Array=[]
var mesh_probe:=false

func configure(enabled: bool) -> void:
	super.configure(true if impact_probe or native_impact_probe or mesh_probe else enabled)
	BarrierCastFx.use_shared_impact_transform=impact_probe and enabled
	BarrierCastFx.use_native_impact_commands=(native_impact_probe and enabled) or not (impact_probe or native_impact_probe)
	BarrierCastFx.use_impact_meshes=mesh_probe and enabled

# Force dense impact effects at an identical frozen state. This complements
# active traces where shields may have few or no impacts.
func verify_impact_pair(phase: int) -> void:
	if not check(setup_normal(LOC.LORD_DUEL,phase),"impact pixel setup"):return
	var boss=a.field_boss
	var shield: PlayerShield=boss.personal_shield.shield
	a._hud_metrics_at=Time.get_ticks_usec()+100000000
	a._perf_render_fraction_override=.5
	CombatEffects.pause_clock()
	shield.press(20)
	shield._raised_at=CombatEffects.now()-0.2
	shield._ripples.clear()
	for i in PlayerShield.MAX_RIPPLES:
		shield.record_impact(Vector2.from_angle(float(i)*TAU/PlayerShield.MAX_RIPPLES),CombatEffects.now()-.1)
	var images: Array[Image]=[]
	for mode in [false,true]:
		configure(mode)
		for i in 8:
			a._process(0.0)
			await drawn()
		images.append(root.get_texture().get_image())
	var x:=images[0].get_data()
	var y:=images[1].get_data()
	var max_channel:=0
	var changed:=0
	if check(x.size()==y.size(),"impact same image dimensions"):
		for i in x.size():
			var diff:=absi(int(x[i])-int(y[i]))
			max_channel=maxi(max_channel,diff)
			if diff>0:changed+=1
		impact_pixels.append({"phase":phase,"max_channel":max_channel,"changed_channels":changed})
		check(max_channel<=1,"dense shield pixel parity")
	configure(false)
	CombatEffects.resume_clock()
	a._perf_render_fraction_override=-1.0
	a._hud_metrics_at=0
	a._stop_engine6()
	await drawn()

func stats_for(values: PackedFloat64Array) -> Dictionary:
	values.sort()
	var total:=0.0
	for v in values:total+=v
	return {"samples":values.size(),"mean_ms":total/values.size(),"p99_ms":values[ceili(values.size()*.99)-1],"max_ms":values[-1]}

func compare_phase(phase: int) -> void:
	if not check(setup_normal(LOC.LORD_DUEL,phase),"matched setup"):return
	var frames: Array[PackedFloat64Array]=[PackedFloat64Array(),PackedFloat64Array()]
	var scope_rows: Array[Dictionary]=[{},{}]
	var render_cpu: Array[PackedFloat64Array]=[PackedFloat64Array(),PackedFloat64Array()]
	var render_gpu: Array[PackedFloat64Array]=[PackedFloat64Array(),PackedFloat64Array()]
	var draw_calls: Array[PackedFloat64Array]=[PackedFloat64Array(),PackedFloat64Array()]
	var trace: Array=[]
	var impact_live_ticks:=0
	var impact_cell_total:=0
	var scopes: Array[String]=["lord_draw_cpu","lord_shield_cpu","lord_shield_base_cpu","lord_marker_cpu","lord_visual_sync","hud_motion_draw_cpu","world_draw_cpu","player_draw_cpu","lord_layer_draw_cpu"]
	var peak:=0
	var start_hp: float=a.field_boss.hp
	var same:=true
	a._hud_metrics_at=Time.get_ticks_usec()+100000000
	a._combat_profile.begin(120.0)
	a._combat_profile.campaign_detail=true
	a._combat_profile.start_usec=Time.get_ticks_usec()-2000000
	for tick in 480:
		a._physics_process(DT)
		peak=maxi(peak,a.bullets.count)
		var checksum: String=a._engine6.statistics().checksum
		var hp: float=a.field_boss.hp
		var count: int=a.bullets.count
		var clock: float=a.barriers.clock
		var player_hp: float=a.player_hp
		trace.append([tick,checksum,hp,player_hp,count,clock])
		CombatEffects.pause_clock()
		var live_cells:=0
		for shield: PlayerShield in [a.field_boss.personal_shield.shield]:
			for ripple in shield._ripples:
				var age: float=(CombatEffects.now()-ripple.z)/PlayerShield.RIPPLE_LIFE
				if age>=1.0:continue
				for index in BarrierCastFx.SHIELD_RIPPLE_CELLS.size():
					var delay:=0.0 if index==0 else 0.10+(index-1)*0.04
					if age>=delay:live_cells+=1
		if tick>=30 and live_cells>0:
			impact_live_ticks+=1
			impact_cell_total+=live_cells
		for k in 2:
			var mode: int=(tick+k)%2
			configure(mode==1)
			for f in 6:
				a._perf_render_fraction_override=float(maxi(0,f-2))/4.0
				var offsets: Array[int]=[]
				for scope in scopes:offsets.append(a._combat_profile.samples.get(scope,PackedFloat64Array()).size())
				var started:=Time.get_ticks_usec()
				a._process(0.0)
				await drawn()
				var elapsed: float=(Time.get_ticks_usec()-started)/1000.0
				if tick>=30 and f>=2:
					frames[mode].append(elapsed)
					render_cpu[mode].append(RenderingServer.viewport_get_measured_render_time_cpu(root.get_viewport_rid()))
					render_gpu[mode].append(RenderingServer.viewport_get_measured_render_time_gpu(root.get_viewport_rid()))
					draw_calls[mode].append(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
					for i in scopes.size():
						var values: PackedFloat64Array=a._combat_profile.samples.get(scopes[i],PackedFloat64Array())
						var total:=0.0
						for n in range(offsets[i],values.size()):total+=values[n]
						scope_rows[mode][scopes[i]]=float(scope_rows[mode].get(scopes[i],0.0))+total
		same=same and checksum==a._engine6.statistics().checksum and hp==a.field_boss.hp and clock==a.barriers.clock and count==a.bullets.count and player_hp==a.player_hp
		CombatEffects.resume_clock()
	a._combat_profile.enabled=false
	a._perf_render_fraction_override=-1.0
	a._hud_metrics_at=0
	check(same,"identical paired simulation state")
	phase_traces[str(phase)]=trace
	for mode in 2:
		var m:=stats_for(frames[mode])
		var costs:=scope_rows[mode]
		for k in costs:costs[k]/=m.samples
		var row: Dictionary={"phase":phase,"cached":true if impact_probe or native_impact_probe or mesh_probe else mode==1,"impact_meshes":mesh_probe and mode==1,"native_impact_commands":mesh_probe or (native_impact_probe and mode==1) or not (impact_probe or native_impact_probe),"impact_transform":impact_probe and mode==1,"boss_impact_live_ticks":impact_live_ticks,"boss_impact_cell_total":impact_cell_total,"frame":m,"scopes":costs,"peak_bullets":peak,"start_hp":start_hp,"end_hp":a.field_boss.hp,"same_state":same,"render_cpu":stats_for(render_cpu[mode]),"render_gpu":stats_for(render_gpu[mode]),"draw_calls":stats_for(draw_calls[mode])}
		matched.append(row)
		print("BOSS_MATCHED ",JSON.stringify(row))
	a._stop_engine6()
	await drawn()

func run() -> void:
	impact_probe="--shield-impact-transform" in OS.get_cmdline_user_args()
	native_impact_probe="--native-shield-impacts" in OS.get_cmdline_user_args()
	mesh_probe="--shield-impact-meshes" in OS.get_cmdline_user_args()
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
	for phase in [1,2]:
		if impact_probe or native_impact_probe or mesh_probe:await verify_impact_pair(phase)
		else:await verify_pair(phase)
		await compare_phase(phase)
	configure(true)
	BarrierCastFx.use_shared_impact_transform=false
	BarrierCastFx.use_native_impact_commands=true
	BarrierCastFx.use_impact_meshes=true
	a._reset_forest()
	a._process(0.0)
	check(not a._lord_marker.visible and a._hud_hit_marker.visible,"transition clears boss overlay and keeps player marker")
	a.free()
	await drawn()
	var f:=FileAccess.open("user://engine6_shield_mesh_matched.json" if mesh_probe else "user://engine6_native_shield_impacts.json" if native_impact_probe else ("user://engine6_shield_impact_matched.json" if impact_probe else "user://engine6_boss_overlay_matched.json"),FileAccess.WRITE)
	if f!=null:
		f.store_string(JSON.stringify({"matched":matched,"phase_traces":phase_traces,"impact_probe":impact_probe,"native_impact_probe":native_impact_probe,"impact_pixels":impact_pixels,"mesh_probe":mesh_probe,"checks":checks,"failed":failed},"  "))
		f.close()
	else:failed=true
	print("BOSS_MATCHED_TEST checks=",checks," failed=",failed)
	quit(int(failed or matched.size()!=4 or ((impact_probe or native_impact_probe or mesh_probe) and impact_pixels.size()!=2)))

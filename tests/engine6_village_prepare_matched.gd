extends "res://tests/engine6_storage_perf.gd"
var pairs: Array=[]
var pixels: Array=[]
var feature: String=""

func configure(enabled: bool) -> void:
	var d=a._village_depth
	d.reuse_actor_layout=enabled and feature in ["layout","both"]
	d.use_native_static_occlusion=enabled and feature in ["occlusion","both"]
	d.reuse_compact_pose_key=enabled and feature=="pose"
	d.use_native_actor_packet=enabled and feature=="native_packet"

func pixel_pair(location: int,label: String) -> void:
	if not check(setup_normal(location,0),"pixel setup "+label):return
	a._perf_village_fade_delta_override=0.0
	a._hud_metrics_at=Time.get_ticks_usec()+100000000
	a._perf_render_fraction_override=.5
	CombatEffects.pause_clock()
	var d=a._village_depth
	for scenario in (9 if feature=="native_packet" else 5):
		# Controlled mirror positions exercise same-depth overlap, movement,
		# boundary changes and hidden actors without advancing native combat.
		if scenario>0:
			var anchor: Vector2=a.village.scenery[(scenario*3)%a.village.scenery.size()][0]
			a.bodies[0]=anchor+Vector2(0,-15)
			a.old_player=a.bodies[0]
			for i in mini(8,a.village.civilians.size()):
				var p=a.village.civilians[i]
				p.body.previous=anchor+Vector2(i*3-9,-20+(i%3)*8)
				p.body.position=p.body.previous+Vector2(3,5)
				p.body.velocity=Vector2(25,0)
				p.body.hp=0.0 if scenario==4 and i==1 else p.body.max_hp
			var points:=PackedVector2Array([a.bodies[0]])
			for u in a._engine6.records:
				if u.hp>0.0 and u.active:points.append(u.previous.lerp(u.position,.5))
			for item in a.village.scenery:
				a.village.prop_alpha[item[0]]=minf(a.village.desired_prop_alpha(item,points),a.village.prop_contact_alpha(item,a.bodies[0]))
		if feature=="native_packet" and scenario>=5:
			var person=a.village.civilians[0]
			var clock: float=a.village.area.battle.clock
			person.state=VillageA.State.RESIST
			person.body.attack_direction=Vector2(-0.5,-0.8)
			person.notice_at=clock-0.2 if scenario==5 else -INF
			person.body.hit_at=CombatEffects.now()-0.04 if scenario==6 else -INF
			person.melee.cancel()
			if scenario==7:
				person.melee.started_at=clock-0.1
				person.melee.strike_at=clock+0.2
				person.melee.facing=Vector2.LEFT
			elif scenario==8:
				person.melee.hit_at=clock-0.03
				person.melee.recover_until=clock+0.12
				person.melee.facing=Vector2.RIGHT
		d.invalidate_native_actor_packet()
		var images: Array[PackedByteArray]=[]
		for enabled in [false,true]:
			configure(enabled)
			for i in 5:
				a._process(0.0)
				await drawn()
			images.append(root.get_texture().get_image().get_data())
		var max_channel:=0
		var changed:=0
		for i in images[0].size():
			var diff:=absi(int(images[0][i])-int(images[1][i]))
			max_channel=maxi(max_channel,diff)
			changed+=int(diff>0)
		pixels.append({"label":label,"scenario":scenario,"max_channel":max_channel,"changed_channels":changed})
		check(max_channel==0,"pixel parity "+label+" "+str(scenario))
	if feature=="native_packet":
		await persistent_hit_pixels(label)
	configure(false)
	CombatEffects.resume_clock()
	a._stop_engine6()
	await drawn()

# Leave packet enabled across several rendered frames and vary only the
# effect clock. This catches hit-tint expiry without a fresh physics tick.
func persistent_hit_pixels(label: String) -> void:
	var d=a._village_depth
	var p=a.village.civilians[0]
	p.melee.cancel()
	p.notice_at=-INF
	var start_usec:=int(CombatEffects.now()*1000000.0)
	p.body.hit_at=float(start_usec)/1000000.0
	var reference: Array[PackedByteArray]=[]
	var snapshots:=0
	for enabled in [false,true]:
		configure(enabled)
		d.invalidate_native_actor_packet()
		var before: int=d.native_actor_snapshot_count
		for i in 5:
			CombatEffects._profile_clock_usec=start_usec+[0,50000,119000,121000,200000][i]
			for j in 3:
				a._process(0.0)
				await drawn()
			var data:=root.get_texture().get_image().get_data()
			if not enabled:reference.append(data)
			else:
				var max_channel:=0
				var changed:=0
				for k in data.size():
					var diff:=absi(int(data[k])-int(reference[i][k]))
					max_channel=maxi(max_channel,diff)
					changed+=int(diff>0)
				pixels.append({"label":label,"scenario":"persistent_hit_"+str(i),"max_channel":max_channel,"changed_channels":changed})
				check(max_channel==0,"persistent hit pixel parity "+label+" "+str(i))
		if enabled:snapshots=d.native_actor_snapshot_count-before
	check(snapshots==1,"persistent hit clock uses one snapshot "+label)
	CombatEffects._profile_clock_usec=-1

func measure(location: int,label: String,kind: String) -> void:
	feature=kind
	if not check(setup_normal(location,0),"paired setup "+label):return
	var d=a._village_depth
	a._perf_village_fade_delta_override=0.0
	a._hud_metrics_at=Time.get_ticks_usec()+100000000
	a._combat_profile.begin(120.0)
	a._combat_profile.campaign_detail=true
	a._combat_profile.start_usec=Time.get_ticks_usec()-2000000
	var frames: Array[PackedFloat64Array]=[PackedFloat64Array(),PackedFloat64Array()]
	var actor: Array[PackedFloat64Array]=[PackedFloat64Array(),PackedFloat64Array()]
	var prop: Array[PackedFloat64Array]=[PackedFloat64Array(),PackedFloat64Array()]
	var all_actor: Array[PackedFloat64Array]=[PackedFloat64Array(),PackedFloat64Array()]
	var calls: Array[PackedFloat64Array]=[PackedFloat64Array(),PackedFloat64Array()]
	var snapshots:=0
	var packet_frames:=0
	var same:=true
	var moved:=0
	var rebuilds:=0
	var reuses:=0
	for tick in 240:
		a._physics_process(DT)
		var checksum: String=a._engine6.statistics().checksum
		var clock: float=a.barriers.clock
		var count: int=a.bullets.count
		CombatEffects.pause_clock()
		for k in 2:
			var mode: int=(tick+k)%2
			configure(mode==1)
			for f in 6:
				a._perf_render_fraction_override=float(maxi(0,f-2))/4.0
				var snap_before: int=d.native_actor_snapshot_count
				var packet_before: int=d.native_actor_frame_count
				var rb: int=d.actor_layout_rebuilds
				var ru: int=d.actor_layout_reuses
				var actor_before: int=a._combat_profile.samples.get("village_depth_actor_prepare",PackedFloat64Array()).size()
				var prop_before: int=a._combat_profile.samples.get("village_depth_prop_prepare",PackedFloat64Array()).size()
				var stamp:=Time.get_ticks_usec()
				a._process(0.0)
				await drawn()
				var elapsed: float=(Time.get_ticks_usec()-stamp)/1000.0
				if tick>=30:
					if feature=="native_packet" and mode==1:
						snapshots+=d.native_actor_snapshot_count-snap_before
						packet_frames+=d.native_actor_frame_count-packet_before
					var samples: Dictionary=a._combat_profile.samples
					var aa: PackedFloat64Array=samples.get("village_depth_actor_prepare",PackedFloat64Array())
					var pp: PackedFloat64Array=samples.get("village_depth_prop_prepare",PackedFloat64Array())
					if aa.size()!=actor_before+1 or pp.size()!=prop_before+1:
						check(false,"missing per-frame scope")
						CombatEffects.resume_clock()
						return
					all_actor[mode].append(aa[-1])
					if f>=2:
						frames[mode].append(elapsed)
						calls[mode].append(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
						actor[mode].append(aa[-1])
						prop[mode].append(pp[-1])
						if mode==1:
							rebuilds+=d.actor_layout_rebuilds-rb
							reuses+=d.actor_layout_reuses-ru
		same=same and checksum==a._engine6.statistics().checksum and clock==a.barriers.clock and count==a.bullets.count
		for person in a.village.civilians:
			moved+=int(person.body.previous!=person.body.position)
		CombatEffects.resume_clock()
	check(same,"same combat state "+label)
	check(moved>0,"active moving civilians "+label)
	if feature=="native_packet":check(snapshots==210 and packet_frames==1260,"one snapshot per measured tick; every frame native")
	for mode in 2:
		var row={"label":label,"feature":kind,"enabled":mode==1,"frame":summarize(frames[mode]),"actor":summarize(actor[mode]),"actor_including_snapshot":summarize(all_actor[mode]),"native_snapshots":snapshots if mode==1 else 0,"native_frames":packet_frames if mode==1 else 0,"prop":summarize(prop[mode]),"mean_draw_calls":summarize(calls[mode]).mean_ms,"same_state":same,"moving_samples":moved,"layout_rebuilds":rebuilds if mode==1 else 0,"layout_reuses":reuses if mode==1 else 0}
		pairs.append(row)
		print("VILLAGE_PREPARE_PAIR ",JSON.stringify(row))
	a._combat_profile.enabled=false
	configure(false)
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
	feature="native_packet" if "--native-packet-only" in OS.get_cmdline_user_args() else "pose" if "--pose-only" in OS.get_cmdline_user_args() else "both"
	if not "--timing-only" in OS.get_cmdline_user_args():
		await pixel_pair(LOC.VILLAGE_ENTRANCE,"entrance")
		await pixel_pair(LOC.VILLAGE_A,"village")
	for spec in [["village",LOC.VILLAGE_A],["entrance",LOC.VILLAGE_ENTRANCE]]:
		for kind in (["native_packet"] if "--native-packet-only" in OS.get_cmdline_user_args() else ["pose"] if "--pose-only" in OS.get_cmdline_user_args() else ["occlusion"] if "--occlusion-only" in OS.get_cmdline_user_args() else ["layout","occlusion","both"]):
			await measure(spec[1],spec[0],kind)
	a._perf_village_fade_delta_override=-1.0
	a.free()
	await drawn()
	var file:=FileAccess.open("user://engine6_village_prepare_matched.json",FileAccess.WRITE)
	if file==null:failed=true
	else:
		file.store_string(JSON.stringify({"checks":checks,"failed":failed,"pairs":pairs,"pixels":pixels},"  "))
		file.close()
	print("VILLAGE_PREPARE_TEST checks=",checks," failed=",failed," pairs=",pairs.size()," pixels=",pixels.size())
	quit(int(failed or pairs.size()!=(4 if "--occlusion-only" in OS.get_cmdline_user_args() or "--pose-only" in OS.get_cmdline_user_args() or "--native-packet-only" in OS.get_cmdline_user_args() else 12)))

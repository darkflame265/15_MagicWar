extends SceneTree
# Single rendered process, actual courtyard geometry. Active fixtures use
# durable HP and authored skills; the culling A/B keeps one frozen snapshot.
const DT:=1.0/60.0
var a
var rows: Array=[]
var failed:=false

func _initialize() -> void:
	run.call_deferred()

func setup_roster(count: int) -> bool:
	a._start_campaign_profile("courtyard",PackedStringArray(["--campaign-mode=engine6","--campaign-count="+str(count),"--campaign-durable-roster"]))
	a.set_process(false)
	a.set_physics_process(false)
	a.unlocks.saves_enabled=false
	# Manually collect profile rows rather than auto-quit on the first run.
	a._campaign_profile=false
	a._combat_profile.enabled=false
	a.player_target.max_hp=10000.0
	a.player_hp=10000.0
	a._physics_process(DT)
	if not is_instance_valid(a._engine6):
		return false
	for i in 60:
		a._physics_process(DT)
	return a._engine6.records.size()==count

func metrics() -> Dictionary:
	var out: Dictionary={}
	for label in a._combat_profile.samples:
		var values: PackedFloat64Array=a._combat_profile.samples[label]
		if values.is_empty():
			continue
		values.sort()
		var total:=0.0
		for v in values:
			total+=v
		out[label]={"mean_ms":total/values.size(),"total_ms":total,"samples":values.size(),"p99_ms":values[ceili(values.size()*.99)-1],"max_ms":values[-1]}
	return out

func profile(count: int,active: bool,full: bool,tag: String,batch: bool=false) -> Dictionary:
	a._perf_force_native_full_draw=full
	a._perf_native_body_batch_override=int(batch)
	var h: IndependentBattleHost=a._engine6.host
	var ids: Array[int]=[]
	var enemy:=Vector2.INF
	for unit in a._engine6.records:
		if unit.team==1 and not enemy.is_finite():
			enemy=h.campaign_unit(a._engine6.ids_by_unit[unit])[1]
		if active and ids.size()<mini(40,count/10) and unit.team==0 and unit.undead:
			ids.append(a._engine6.ids_by_unit[unit])
	var before: String=h.statistics().checksum
	var tick:=0
	var min_allies: int=a._engine6.counts.x
	var raised:=false
	var shots:=0
	var physics_samples:=0
	var min_presented:=count
	var max_culled:=0
	a._combat_profile.begin(5.0)
	a._combat_profile.campaign_detail=true
	RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(),true)
	var last:=Time.get_ticks_usec()
	var acc:=0.0
	while Time.get_ticks_usec()-a._combat_profile.start_usec<7000000:
		await process_frame
		var now:=Time.get_ticks_usec()
		var delta:=minf(0.1,(now-last)/1000000.0)
		last=now
		if active:
			acc+=delta
			while acc>=DT:
				if tick==140:
					for id in ids:
						h.queue_command(1,id,100000,Vector2.RIGHT)
				if tick==175:
					a._engine6_raise()
				if tick==195:
					a.player_shield.press(a.barriers.mana[0])
				if tick==255:
					a.player_shield.release()
				if tick==220:
					a._engine6_lightning_input(true,enemy)
				if tick>=130 and tick%12==0:
					var origin: Vector2=a.bodies[0]
					a._engine6.weapon(1,origin,origin.direction_to(enemy),2.0,1280.0,1.5)
					shots+=1
				a._physics_process(DT)
				if not is_instance_valid(a._engine6):
					failed=true
					return {}
				min_allies=mini(min_allies,a._engine6.counts.x)
				if tick>175 and a._engine6.counts.x>min_allies:
					raised=true
				tick+=1
				acc-=DT
		a._process(delta)
		a._combat_profile.render_sample(root.get_viewport_rid())
		a._combat_profile.frame(a.battle.counts.x+a.battle.counts.y,a._engine6.bullet_count,a.battle.counts.x,a.battle.counts.y,a.battle.clock)
		# Sample native counters at ~1Hz, not every rendered frame.
		if tick%60==0 and physics_samples!=tick+1:
			physics_samples=tick+1
			var sample:=h.statistics()
			min_presented=mini(min_presented,int(sample.presented_bodies))
			max_culled=maxi(max_culled,int(sample.culled_bodies))
	var stats: Dictionary=a._engine6.statistics()
	var m:=metrics()
	var row: Dictionary={"tag":tag,"units":count,"active":active,"full":full,"batch":batch,"metrics":m,"min_units":a._combat_profile.min_units,"peak_bullets":a._combat_profile.peak_bullets,"metadata":a._combat_profile.initial_metadata.duplicate(),"engine6":stats,"fixture_deaths":ids.size(),"raised":raised,"shots":shots,"min_allies":min_allies,"physics_ticks":tick,"start_checksum":before,"end_checksum":stats.checksum,"view":str(a._view_bounds()),"zoom":str(a.camera.zoom),"min_presented":mini(min_presented,int(stats.presented_bodies)),"max_culled":maxi(max_culled,int(stats.culled_bodies))}
	a._combat_profile.enabled=false
	# 5000 in the small courtyard is a saturation diagnostic, not a
	# playable roster claim. Require E queue completion without weakening
	# the native safe-landing rules; report actual revival separately.
	var raise_complete: bool=int(stats.event_counts[12])>0
	row["raise_complete"]=raise_complete
	if stats.legacy_ai_ticks!=0 or (active and ((count<5000 and not raised) or not raise_complete or shots<10 or tick<350)) or (not active and before!=stats.checksum):
		failed=true
	print("RENDER_SCALE ",tag," units=",count," fps=",1000.0/m.frame_interval.mean_ms," p99=",m.frame_interval.p99_ms," max=",m.frame_interval.max_ms," presented=",stats.presented_bodies," culled=",stats.culled_bodies," ticks=",tick," batch=",batch," revived=",raised)
	return row

func capture_pair(count: int) -> void:
	if DisplayServer.get_name()=="headless":
		return
	var h: IndependentBattleHost=a._engine6.host
	var view: Rect2=a._view_bounds()
	for batch in [false,true]:
		h.present(.5,true,view,batch)
		await process_frame
		await RenderingServer.frame_post_draw
		var im:=root.get_texture().get_image()
		im.save_png("user://engine6_batch_%d_%s.png"%[count,"batch" if batch else "individual"])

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
		var resolution:=Vector2i(1920,1080) if "--resolution=1080p" in OS.get_cmdline_user_args() else Vector2i(2560,1440)
		DisplayServer.window_set_size(resolution)
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps=0
	var batch_only:bool="--batch-1000" in OS.get_cmdline_user_args()
	for count in ([1000] if batch_only else [200,500,1000]):
		if not setup_roster(count):
			printerr("roster setup failed ",count)
			failed=true
			break
		if count==2000:
			# Same compact-map camera and frozen snapshot for individual /
			# ordered triangle batching / individual. No AI or input changes.
			for batch in [false,true,false]:
				rows.append(await profile(count,false,false,"frozen_body_batch",batch))
				if failed:
					break
			await capture_pair(count)
		if failed:
			break
		rows.append(await profile(count,true,false,"active_batch_1000" if batch_only else "active_individual",batch_only))
		if failed:
			break
		a._stop_engine6()
		await process_frame
	a.free()
	var f:=FileAccess.open("user://engine6_bounded_gpu_batch.json" if batch_only else "user://engine6_bounded_gpu_scale.json",FileAccess.WRITE)
	if f!=null:
		f.store_string(JSON.stringify(rows,"  "))
		f.close()
	else:
		failed=true
	print("ENGINE6_RENDER_SCALE rows=",rows.size()," failures=",int(failed))
	quit(int(failed or rows.size()!=(1 if batch_only else 3)))

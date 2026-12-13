extends SceneTree
# Real F10 hall, two independently initialized runs; active variant uses
# fixture-only lethal commands, E/Q/RMB and player shots. Not an old/new A/B.
const DT:=1.0/60.0
var a
var failed:=false
var results: Array=[]
var captures: Array=[]

func _initialize() -> void:
	run.call_deferred()

func ticks(n: int) -> void:
	for i in n:
		a._physics_process(DT)

func choose_allies(count: int) -> Array[int]:
	var ids: Array[int]=[]
	var seen: Dictionary={}
	var h: IndependentBattleHost=a._engine6.host
	var view: Rect2=a._view_bounds().grow(-15.0)
	# Prefer nearby visible different roles, then fill by roster order.
	for unique in [true,false]:
		for unit in a._engine6.records:
			if unit.team!=0 or not unit.undead:
				continue
			var id: int=a._engine6.ids_by_unit[unit]
			if id in ids or (unique and seen.has(unit.field_role)):
				continue
			var row: Array=h.campaign_unit(id)
			if row[4]<=0 or not row[5] or not view.has_point(row[1]):
				continue
			ids.append(id)
			seen[unit.field_role]=true
			if ids.size()>=count:
				return ids
	return ids

func capture(label: String,ids: Array[int],expected: int) -> void:
	a._process(DT)
	await process_frame
	await RenderingServer.frame_post_draw
	var shot:=root.get_texture().get_image()
	var h: IndependentBattleHost=a._engine6.host
	var states: Array=[]
	var box:=Rect2()
	for id in ids:
		var row: Array=h.campaign_unit(id)
		var state:=h.campaign_visual_state(id)
		states.append(state)
		if state!=expected:
			failed=true
		var point: Vector2=a.get_canvas_transform()*row[1]
		var part:=Rect2(point-Vector2(68,100),Vector2(136,145))
		box=part if not box.has_area() else box.merge(part)
	var crop: Rect2i=Rect2i(box.grow(30).intersection(Rect2(Vector2.ZERO,Vector2(shot.get_size()))))
	if crop.has_area():
		var detail:=shot.get_region(crop)
		var ratio:=minf(1.0,960.0/detail.get_width())
		detail.resize(maxi(1,roundi(detail.get_width()*ratio)),maxi(1,roundi(detail.get_height()*ratio)),Image.INTERPOLATE_LANCZOS)
		detail.save_jpg("user://engine6_visual_%s_detail.jpg"%label,0.90)
	shot.resize(960,540,Image.INTERPOLATE_LANCZOS)
	shot.save_jpg("user://engine6_visual_%s.jpg"%label,0.88)
	captures.append({"label":label,"ids":ids,"states":states,"expected":expected,"rings":h.statistics().ring_instances})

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
	Engine.max_fps=0 if DisplayServer.get_name()!="headless" else 120
	for active in [false,true]:
		seed(20261210)
		a._development_maps._campaign_ai.select(5)
		a._development_maps._campaign_record.button_pressed=false
		a._start_development_map(DevelopmentMapMenu.Location.LORD_HALL)
		a.set_process(false)
		a.set_physics_process(false)
		a.unlocks.saves_enabled=false
		a.player_hp=10000.0
		a.player_target.max_hp=10000.0
		for squad in a.battle.squads:
			for unit in squad.soldiers:
				unit.hp=10000.0
				unit.max_hp=10000.0
		a._begin_entry_combat()
		for i in 720:
			if is_instance_valid(a._engine6) or a._engine6_failed:
				break
			ticks(1)
		if not is_instance_valid(a._engine6):
			printerr("hall import failed")
			failed=true
			break
		var h: IndependentBattleHost=a._engine6.host
		var initial: int=a.battle.counts.x+a.battle.counts.y
		ticks(60)
		a._process(DT)
		var ids:=choose_allies(8)
		if active and ids.is_empty():
			printerr("no visible allies for active fixture")
			failed=true
			break
		var enemy:=Vector2.INF
		for unit in a._engine6.records:
			if unit.team==1:
				enemy=h.campaign_unit(a._engine6.ids_by_unit[unit])[1]
				break
		a._combat_profile.begin(5.0)
		a._combat_profile.campaign_detail=true
		RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(),true)
		var last:=Time.get_ticks_usec()
		var acc:=0.0
		var tick:=0
		var raised:=false
		var min_allies: int=a._engine6.counts.x
		var shots:=0
		while Time.get_ticks_usec()-a._combat_profile.start_usec<7000000:
			await process_frame
			var now:=Time.get_ticks_usec()
			var delta:=minf(0.1,(now-last)/1000000.0)
			last=now
			acc+=delta
			while acc>=DT:
				if active:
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
				ticks(1)
				if not is_instance_valid(a._engine6):
					failed=true
					break
				min_allies=mini(min_allies,a._engine6.counts.x)
				if active and tick>175 and a._engine6.counts.x>min_allies:
					raised=true
				tick+=1
				acc-=DT
			if failed:
				break
			a._process(delta)
			a._combat_profile.render_sample(root.get_viewport_rid())
			a._combat_profile.frame(a.battle.counts.x+a.battle.counts.y,a._engine6.bullet_count,a.battle.counts.x,a.battle.counts.y,a.battle.clock)
		if failed:
			break
		var stats: Dictionary=a._engine6.statistics()
		var metrics: Dictionary={}
		for label in a._combat_profile.samples:
			var values: PackedFloat64Array=a._combat_profile.samples[label]
			if values.is_empty():
				continue
			values.sort()
			var total:=0.0
			for v in values:
				total+=v
			metrics[label]={"mean_ms":total/values.size(),"total_ms":total,"samples":values.size(),"p99_ms":values[ceili(values.size()*.99)-1],"max_ms":values[-1]}
		var row: Dictionary={"active":active,"units":initial,"min_units":a._combat_profile.min_units,"peak_bullets":a._combat_profile.peak_bullets,"metadata":a._combat_profile.initial_metadata.duplicate(),"metrics":metrics,"engine6":stats,"fixture_deaths":ids.size() if active else 0,"raised":raised,"shots":shots}
		results.append(row)
		print("VISUAL_RENDER "+JSON.stringify(row))
		a._combat_profile.enabled=false
		if stats.legacy_ai_ticks!=0 or (active and not raised):
			failed=true
		if active and DisplayServer.get_name()!="headless":
			# Outside the timing window: inspect the actual same native
			# renderer with three visible bodies through every phase.
			var sample:=choose_allies(3)
			if sample.is_empty():
				failed=true
			else:
				await capture("live",sample,1)
				for id in sample:
					h.queue_command(1,id,100000,Vector2.RIGHT)
				ticks(7)
				await capture("fall",sample,2)
				ticks(24)
				await capture("grave",sample,3)
				h.campaign_raise(Vector2.INF)
				ticks(8)
				await capture("rise",sample,4)
				ticks(26)
				await capture("restored",sample,1)
		a._stop_engine6()
		await process_frame
	a.free()
	var f:=FileAccess.open("user://engine6_visual_render_profile.json",FileAccess.WRITE)
	if f!=null:
		f.store_string(JSON.stringify({"runs":results,"captures":captures},"  "))
		f.close()
	else:
		failed=true
	print("VISUAL_RENDER_DONE runs=",results.size()," captures=",captures.size()," failed=",failed)
	quit(int(failed or results.size()!=2))

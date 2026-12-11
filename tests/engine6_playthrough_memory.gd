extends "res://tests/engine6_b_validation.gd"
# No injected damage or altered HP in the natural route. This is a
# deterministic scripted player, not a claim of human balance testing.
var natural_rows: Array=[]
var repeat_rows: Array=[]
var release_checks: Array=[]
var audio_rows: Array=[]
var normal_completed:=false
var standalone_boss_rows: Array=[]
func settle_frames(n: int=8) -> void:
	for i in n:
		await drawn()
func old_refs() -> Array[WeakRef]:
	return [weakref(a.battle),weakref(a._entry_map()),weakref(a._engine6),weakref(a._engine6.host if is_instance_valid(a._engine6) else null),weakref(a.village),weakref(a.field_boss)]
func released(refs: Array[WeakRef],label: String) -> void:
	await settle_frames()
	var retained: Array[int]=[]
	for i in refs.size():
		if refs[i].get_ref()!=null:retained.append(i)
	release_checks.append({"label":label,"retained":retained})
	check(retained.is_empty(),"released old state "+label+" "+str(retained))
func pick_target() -> Vector2:
	if a.field_boss!=null and a.field_boss.hp>0.0:
		return a.field_boss.attack_center()
	if not is_instance_valid(a._engine6):return Vector2.INF
	var best:=INF
	var point:=Vector2.INF
	for u in a._engine6.records:
		if u.team!=1:continue
		var row: Array=a._engine6.host.campaign_unit(a._engine6.ids_by_unit[u])
		if row.is_empty() or row[4]<=0.0:continue
		var gap: float=a.bodies[0].distance_squared_to(row[1])
		if gap<best:
			best=gap
			point=row[1]
	return point
func vantage_route(target: Vector2,field: Rect2) -> PackedVector2Array:
	var cover: FormationCover=a.battle.cover
	var start: Vector2=a.bodies[0]
	var goals:=PackedVector2Array()
	var axis:=target.direction_to(start)
	if axis==Vector2.ZERO:axis=Vector2.RIGHT
	for distance in [180.0,260.0,330.0]:
		for offset in [0.0,.52,-.52,1.05,-1.05,1.57,-1.57,2.1,-2.1,PI]:
			var goal: Vector2=target+axis.rotated(offset)*distance
			if field.has_point(goal) and cover._valid_route_point(goal,field,18.0,Vector2.INF) and cover.clear_travel(goal,target,4.0):
				goals.append(goal)
	return cover.route_to(start,goals,18.0,field) if not goals.is_empty() else PackedVector2Array()

func play_natural(standalone_boss:=false) -> void:
	check((a.field_boss!=null if standalone_boss else a.forest_start) and a.player_hp==20 and a._engine6_selected,"normal HP and engine")
	seed(20261211)
	a.rng.seed=20261211
	for label in (["boss"] if standalone_boss else ["forest","entrance","village","gate","courtyard","hall","boss"]):
		a.battle.cover.use_native_footprint_sweep=not "--script-sweep-control" in OS.get_cmdline_user_args()
		var entry_hp: float=a.player_hp
		var enemies: int=a.battle.counts.y
		a._begin_entry_combat()
		if not check(wait_native(),"natural native ownership "+label):return
		var target:=Vector2.INF
		var shots:=0
		var damage_trace: Array=[]
		var old_hp: float=a.player_hp
		var elapsed:=0
		var min_hp: float=a.player_hp
		var route:=PackedVector2Array()
		var route_step:=0
		var field: Rect2=a.battle.field.grow(-20.0)
		for i in 5400:
			if a.player_hp<=0.0 or a._entry_map().cleared:break
			if label!="boss" and not is_instance_valid(a._engine6):break
			if i%12==0:
				target=pick_target()
			if target.is_finite():
				var gap: float=a.bodies[0].distance_to(target)
				if i%30==0:
					route.clear()
					route_step=0
					if gap>330.0 or not a.battle.cover.clear_travel(a.bodies[0],target,4.0):
						route=vantage_route(target,field)
				if route_step<route.size():
					if a.bodies[0].distance_to(route[route_step])<12.0:route_step+=1
					if route_step<route.size():
						var start: Vector2=a.bodies[0]
						a._move_player(start.direction_to(route[route_step]),DT,a._wall_bounds(),label=="boss")
				if gap<100.0:
					a._move_player(target.direction_to(a.bodies[0]),DT,a._wall_bounds(),label=="boss")
				# Use the ordinary arcane attack reservation and actual projectile
				# path, including boss-aware projectile handling. No damage overrides.
				var before: float=a.fire_at
				a._advance_arcane_attack(true,target)
				if a.fire_at!=before:shots+=1
				if i%240==10 and a.barriers.clock>=a.spells.ready[1] and label!="boss":
					a._engine6_lightning_input(true,target)
				if i%300==30 and label not in ["forest","entrance","village","boss"]:
					a._engine6_raise()
			if i%240==100:a.player_shield.press(a.barriers.mana[0])
			if i%240==125:a.player_shield.release()
			ticks(1)
			elapsed+=1
			min_hp=minf(min_hp,a.player_hp)
			if a.player_hp<old_hp:
				damage_trace.append({"tick":i,"damage":old_hp-a.player_hp,"hp":a.player_hp,"point":str(a.bodies[0])})
			old_hp=a.player_hp
			if i%120==0 and DisplayServer.get_name()!="headless":
				a._process(DT)
				await drawn()
		a.player_shield.release()
		if a.player_hp>0.0 and label in ["forest","entrance","village"] and a.battle.counts.y==0:
			a._handle_resurrection_input(true,a.bodies[0])
			ticks(120)
		elif a.player_hp>0.0 and a._entry_map().cleared:
			ticks(180)
		var row: Dictionary={"player":str(a.bodies[0]),"target":str(target),"map":label,"entry_hp":entry_hp,"end_hp":a.player_hp,"min_hp":min_hp,"ticks":elapsed,"shots":shots,"starting_enemies":enemies,"ending_enemies":a.battle.counts.y,"allies":a.battle.counts.x,"clear":a._entry_map().cleared,"boss_hp":a.field_boss.hp if a.field_boss!=null else -1.0,"injected_damage":false,"early_combat_raise":false,"native_sweep":a.battle.cover.use_native_footprint_sweep,"damage_trace":damage_trace}
		if standalone_boss:standalone_boss_rows.append(row)
		else:natural_rows.append(row)
		print("NATURAL_ROUTE ",JSON.stringify(row))
		if DisplayServer.get_name()!="headless":await capture("natural_"+label)
		if not row.clear or a.player_hp<=0.0:
			break
		if label=="boss":
			if not standalone_boss:normal_completed=true
			break
		if not exit_stage(label):break
		await drawn()
	if a.player_hp<=0.0:
		var old_map: int=a._entry_map().get_instance_id()
		check(a._stage_exit_regions().is_empty(),"actual defeat closes exits")
		a._input(key(KEY_R))
		check(a._entry_map().get_instance_id()!=old_map and a.player_hp==20,"actual defeat R restores normal HP")
	a._reset_forest()
	await settle_frames()
func audio_probe() -> void:
	var feedback: CounterFeedback=a.counter_feedback
	feedback.stop()
	var players: Array[AudioStreamPlayer]=[feedback._guard,feedback._impact,feedback._light,feedback._hurt,feedback._shield,feedback._personal_shield,feedback._ambient,feedback._iron_will,feedback._vitality]
	for player in players:
		var stream:=player.stream as AudioStreamWAV
		var peak:=0
		var power:=0.0
		for i in range(0,stream.data.size(),2):
			var sample:=stream.data.decode_s16(i)
			peak=maxi(peak,absi(sample))
			power+=float(sample)*sample
		var rms:=sqrt(power/maxi(1,stream.data.size()/2))/32768.0
		check(stream.loop_mode==AudioStreamWAV.LOOP_DISABLED and peak>0 and peak<32767 and rms>0.0,"bounded non-looping audio "+str(players.find(player)))
		audio_rows.append({"index":players.find(player),"duration":stream.get_length(),"peak":peak,"rms":rms,"volume_db":player.volume_db})
	feedback.guard()
	feedback.impact()
	feedback.light()
	feedback.hurt()
	feedback.shield()
	feedback.personal_shield()
	feedback.ambient()
	feedback.iron_will()
	feedback.vitality_warning(4,20,true)
	check(players.all(func(p):return p.playing),"all feedback cue players start")
	check(feedback.weapon(BattleWeapons.Weapon.LASER) and not feedback.weapon(BattleWeapons.Weapon.LASER),"weapon retrigger guard")
	await create_timer(.65).timeout
	check(players.all(func(p):return not p.playing),"one shot cues finish without loop")
	feedback.stop()
	check(not feedback._weapon.playing and feedback._last_cue.is_empty(),"reset stops all feedback")
func repeat_stress() -> void:
	for cycle in 3:
		if not check(setup_roster(5000),"5000 setup "+str(cycle)):return
		a._perf_native_body_batch_override=1
		a._process(DT)
		await settle_frames()
		var h: IndependentBattleHost=a._engine6.host
		var check_before: String=h.statistics().checksum
		for i in 60:
			ticks(1)
			if i%3==0:
				a._process(DT*3)
				await drawn()
		check(a._engine6.statistics().legacy_ai_ticks==0,"native only "+str(cycle))
		memory_sample("cycle_%d_5000"%cycle)
		var refs:=old_refs()
		h=null
		a._reset_forest()
		a._process(DT)
		await released(refs,"cycle_%d_reset"%cycle)
		await settle_frames(20)
		memory_sample("cycle_%d_reset"%cycle)
		repeat_rows.append({"cycle":cycle,"initial_checksum":check_before})
	# Repeat real village and boss stage ownership, including retained layers.
	for cycle in 2:
		for location in [LOC.VILLAGE_ENTRANCE,LOC.VILLAGE_A,LOC.LORD_HALL,LOC.LORD_DUEL]:
			a._development_maps._campaign_ai.select(5)
			a._development_maps._campaign_record.button_pressed=false
			a._start_development_map(location)
			a.set_process(false)
			a.set_physics_process(false)
			a.unlocks.saves_enabled=false
			a._begin_entry_combat()
			if not check(wait_native(),"repeated map native "+str(location)):return
			ticks(60)
			a._process(DT)
			await settle_frames()
			memory_sample("repeat_%d_%d"%[cycle,location])
			var refs:=old_refs()
			a._reset_forest()
			a._process(DT)
			await released(refs,"repeat_%d_%d"%[cycle,location])
			check(a._village_depth.village==null and a._village_depth.get_child_count()==0,"depth cleared")
			memory_sample("repeat_%d_%d_reset"%[cycle,location])
func run() -> void:
	var natural_only: bool="--natural-only" in OS.get_cmdline_user_args()
	a=load("res://battlefield/arena.tscn").instantiate()
	root.add_child(a)
	a.set_process(false)
	a.set_physics_process(false)
	a.set_process_input(false)
	a.set_process_unhandled_input(false)
	a.unlocks.saves_enabled=false
	if (DisplayServer.get_name()=="headless" and not natural_only) or a._development_maps==null:
		a.free()
		quit(2)
		return
	await drawn()
	a._close_development_maps()
	if natural_only:
		await play_natural()
		a._development_maps._campaign_ai.select(5)
		a._development_maps._campaign_record.button_pressed=false
		a._start_development_map(LOC.LORD_DUEL)
		a.set_process(false)
		a.set_physics_process(false)
		a.unlocks.saves_enabled=false
		await play_natural(true)
		a.free()
		await process_frame
		var result:=FileAccess.open("user://engine6_natural_route.json",FileAccess.WRITE)
		if result!=null:
			result.store_string(JSON.stringify({"rows":natural_rows,"standalone_boss":standalone_boss_rows,"completed":normal_completed,"checks":checks,"failed":failed},"  "))
			result.close()
		print("NATURAL_ONLY checks=",checks," completed=",normal_completed," failed=",failed)
		quit(int(failed))
		return
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_NO_FOCUS,true)
	DisplayServer.window_set_size(Vector2i(1920,1080))
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps=120
	await settle_frames()
	memory_sample("boot")
	await play_natural()
	# Controlled route proves terminal behavior even if the scripted player
	# cannot complete normal combat. Keep its result distinct.
	await run_route()
	await audio_probe()
	await repeat_stress()
	a._reset_forest()
	a._process(DT)
	await settle_frames(20)
	memory_sample("final_reset")
	a.free()
	await settle_frames(20)
	memory_sample("arena_free")
	var f:=FileAccess.open("user://engine6_playthrough_memory.json",FileAccess.WRITE)
	if f!=null:
		f.store_string(JSON.stringify({"natural":natural_rows,"normal_completed":normal_completed,"controlled":route_rows,"memory":memory,"release":release_checks,"audio":audio_rows,"checks":checks,"failed":failed,"captures":captures},"  "))
		f.close()
	else:failed=true
	print("PLAYTHROUGH_MEMORY checks=",checks," failed=",failed," natural_complete=",normal_completed," released=",release_checks.size())
	quit(int(failed))

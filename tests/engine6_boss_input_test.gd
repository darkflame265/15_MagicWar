extends "res://tests/engine6_input_playthrough_test.gd"
# Test-only reactive controller. Uses existing projectile prediction,
# authored telegraphs, movement, dash and shield, never changes HP or damage.
var chosen:=Vector2.ZERO
var dash_count:=0
var shield_ticks:=0
var last_phase:=0
var phase_trace: Array=[]
func boss_control(tick: int,target: Vector2,field: Rect2) -> void:
	var boss=a.field_boss
	if boss==null:return
	if boss.phase!=last_phase:
		last_phase=boss.phase
		phase_trace.append({"tick":tick,"phase":boss.phase,"hp":boss.hp,"player_hp":a.player_hp})
	if tick%4!=0:
		a.test_move=chosen
		return
	var origin: Vector2=a.bodies[0]
	var clock: float=a.barriers.clock
	var radius: float=a._player_projectile_radius()+7.0
	var bounds: Rect2=field
	var tracks: PackedFloat32Array=a.bullets.nearby_projectile_tracks(origin,200.0,0,.45,a.player_target.get_instance_id())
	var preferred: Vector2=a.test_move
	var best_score:=INF
	var best_risk:=INF
	var best_dir:=Vector2.ZERO
	var stationary_risk:=0.0
	for k in 25:
		var dir:=Vector2.ZERO if k==24 else Vector2.from_angle(TAU*k/24.0)
		var velocity:=dir*380.0
		var future:=origin+velocity*.32
		if not bounds.has_point(future) or not a.battle.cover.clear_travel(origin,future,18.0):continue
		var risk:=0.0
		for j in range(0,tracks.size(),5):
			var offset:=Vector2(tracks[j],tracks[j+1])-origin
			var rel:=Vector2(tracks[j+2],tracks[j+3])-velocity
			var t:=clampf(-offset.dot(rel)/maxf(1.0,rel.length_squared()),0.0,minf(.32,tracks[j+4]))
			var distance: float=(offset+rel*t).length()
			if distance<radius+8: risk+=1000.0+(radius+8-distance)*20.0+(0.32-t)*300.0
			elif distance<radius+35:risk+=(radius+35-distance)*3.0
		for h in boss.pattern_field.hazards:
			if h.resolved:continue
			var time: float=h.fire-clock
			if time<-.15 or time>.65:continue
			var at:=origin+velocity*clampf(time,0.0,.32)
			var nearest: Vector2=h.a if h.shape==0 else Geometry2D.get_closest_point_to_segment(at,h.a,h.b)
			var distance: float=at.distance_to(nearest)
			if distance<h.radius+radius+18:
				risk+=2000.0+(h.radius+radius+18-distance)*12.0
		if boss.beam_until>clock:
			var nearest:=Geometry2D.get_closest_point_to_segment(future,boss.attack_center(),boss.beam_end)
			if future.distance_to(nearest)<100.0:risk+=2000.0
		var distance:=future.distance_to(target)
		var score:=risk+absf(distance-440.0)*.4+(1.0-dir.dot(preferred))*12.0
		if distance<250:score+=(250-distance)*3.0
		if k==24:stationary_risk=risk
		if score<best_score:
			best_score=score
			best_risk=risk
			best_dir=dir
	chosen=best_dir
	a.test_move=chosen
	if best_risk>=950.0 and a.barriers.mana[0]>4.0:
		a.player_shield.press(a.barriers.mana[0])
	else:
		a.player_shield.release()
	if a.player_shield.active:shield_ticks+=4
	if best_risk>=1800.0 and stationary_risk>=1000 and chosen!=Vector2.ZERO:
		if a._try_player_dash(chosen,target):dash_count+=1

func run() -> void:
	a=load("res://tests/engine6_scripted_input_arena.tscn").instantiate()
	root.add_child(a)
	a.set_process(false)
	a.set_physics_process(false)
	a.set_process_input(false)
	a.set_process_unhandled_input(false)
	a.unlocks.saves_enabled=false
	await process_frame
	if a._development_maps!=null:a._close_development_maps()
	var rendered: bool=DisplayServer.get_name()!="headless" and "--capture-input-run" in OS.get_cmdline_user_args()
	if rendered:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
		DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_NO_FOCUS,true)
		DisplayServer.window_set_size(Vector2i(1920,1080))
		Engine.max_fps=120
		await drawn()
	check(a.forest_start and a.player_hp==20 and a._engine6_selected,"default start")
	seed(20261211)
	a.rng.seed=20261211
	for label in ["forest","entrance","village","gate","courtyard","hall","boss"]:
		var entry_souls: int=a._souls.balance
		var row:=await combat(label)
		check(a.battle.native_world._world_storage==null and a.battle.native_skeletons._runtime_storage==null,"unused diagnostic runtimes not allocated "+label)
		row["entry_souls"]=entry_souls
		row["end_souls"]=a._souls.balance
		diagnostics.append(row)
		if rendered:await capture("input_"+label)
		if not row.clear:break
		completed_maps.append(label)
		if label=="boss":break
		if not check(walk_exit(label),"walked exit "+label):break
		await process_frame
	check(completed_maps.size()>=6 and diagnostics.size()==7,"boss reached")
	var win: bool=a._entry_map().cleared and a.player_hp>0 and a.field_boss!=null and a.field_boss.hp<=0
	if win:
		check(a._active_map().soul_ledger.boss_paid,"boss ledger paid")
		check(int(diagnostics[-1].end_souls)-int(diagnostics[-1].entry_souls)==SoulEconomy.BOSS_REWARD,"boss reward exact")
		var souls: int=a._souls.balance
		ticks(180)
		check(a._entry_map().cleared and a.field_boss.hp<=0 and not is_instance_valid(a._engine6),"victory settles native owner")
		check(a._souls.balance==souls,"victory reward not duplicated")
	elif a.player_hp<=0:
		var old: int=a._entry_map().get_instance_id()
		a._input(key(KEY_R))
		check(a.player_hp==20 and a._entry_map().get_instance_id()!=old,"defeat restart")
	check(a.script_ticks_with_native==0,"no legacy army tick with native owner")
	check(a.script_army_ticks==0,"normal campaign does not use legacy dispatcher")
	check(a.transition_phase_ticks.get("duel_deployment",0)>0 and a.entry_deployment_ticks>0,"shared deployment phases exercised")
	if win:check(a.transition_phase_ticks.get("duel_settle",0)>0,"shared victory settle exercised")
	var ownership: Dictionary={"shared_preparation_ticks":a.shared_preparation_ticks,"script_army_ticks":a.script_army_ticks,"script_ticks_with_native":a.script_ticks_with_native,"transition_phase_ticks":a.transition_phase_ticks,"entry_deployment_ticks":a.entry_deployment_ticks}
	if rendered:
		check(captures.has("input_boss_phase_1") and captures.has("input_boss_phase_2"),"both actual phases captured")
	a.free()
	await process_frame
	var f:=FileAccess.open("user://engine6_boss_input.json",FileAccess.WRITE)
	if f!=null:
		f.store_string(JSON.stringify({"maps":completed_maps,"rows":diagnostics,"win":win,"phase_trace":phase_trace,"dashes":dash_count,"shield_ticks":shield_ticks,"ownership":ownership,"captures":captures,"checks":checks,"failed":failed},"  "))
		f.close()
	else:failed=true
	print("BOSS_INPUT_OWNERSHIP ",JSON.stringify(ownership))
	print("BOSS_INPUT checks=",checks," failed=",failed," win=",win," maps=",completed_maps," dashes=",dash_count," phases=",phase_trace)
	quit(int(failed))

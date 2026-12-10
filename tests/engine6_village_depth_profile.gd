extends "res://tests/engine6_village_focus_profile.gd"
var depth_rows: Array=[]
func frozen_depth(label: String,inline: bool) -> void:
	a._perf_force_inline_village=inline
	a._perf_render_fraction_override=.5
	a._process(0.0)
	await drawn()
	await drawn()
	var checksum: String=a._engine6.statistics().checksum
	var before: Dictionary=a._village_depth.draw_counts.duplicate()
	a._combat_profile.begin(4.0)
	a._combat_profile.campaign_detail=true
	var start:=Time.get_ticks_usec()
	var last:=start
	while Time.get_ticks_usec()-start<6000000:
		await process_frame
		var now:=Time.get_ticks_usec()
		a._process((now-last)/1000000.0)
		last=now
		a._combat_profile.render_sample(root.get_viewport_rid())
		a._combat_profile.frame(a.battle.counts.x+a.battle.counts.y,a._engine6.bullet_count,a.battle.counts.x,a.battle.counts.y,a.battle.clock)
	var m:=metrics()
	a._combat_profile.enabled=false
	var after: Dictionary=a._village_depth.draw_counts.duplicate()
	var draws: Dictionary={}
	for key in before:
		draws[key]=after[key]-before[key]
	var row: Dictionary={"label":label,"inline":inline,"metrics":m,"checksum":checksum,"draws":draws}
	depth_rows.append(row)
	check(a._engine6.statistics().checksum==checksum,"frozen checksum "+label)
	check(a._village_depth.visible!=inline,"single depth owner "+label)
	print("VILLAGE_DEPTH ",label," fps=",1000.0/m.frame_interval.mean_ms," p99=",m.frame_interval.p99_ms," draws=",draws)
	await capture("depth_"+label)
# Render-only pose/fade fixture; no native state stepping or production rules.
func capture_pose_pair() -> void:
	var v: VillageA=a.village
	var chosen:=Vector2.INF
	for item in v.scenery:
		var bounds:=VillageA.prop_rect(item)
		for y in range(1,8):
			for x in range(1,8):
				var point:=bounds.position+bounds.size*Vector2(x/8.0,y/8.0)
				if v.prop_occludes(item,point):
					chosen=point
					break
			if chosen.is_finite(): break
		if chosen.is_finite(): break
	if not check(chosen.is_finite(),"occluding player fixture"):
		return
	a.bodies[0]=chosen
	a.old_player=chosen
	a._perf_render_fraction_override=.5
	a.show_battle_debug=true
	for i in mini(8,v.civilians.size()):
		var p: VillageA.Civilian=v.civilians[i]
		p.melee.cancel()
		p.body.previous=chosen+Vector2(42*(i%4-1.5),42*(i/4.0-1.0))
		p.body.position=p.body.previous+Vector2(5,8)
		p.body.velocity=Vector2(25,5) if i%2==0 else Vector2.ZERO
		p.body.attack_direction=Vector2(-1,-.5) if i%2==0 else Vector2.RIGHT
		p.body.hit_at=-INF
		p.state=VillageA.State.SHELTER if i%3==0 else VillageA.State.RESIST
		p.notice_at=v.area.battle.clock-.1 if i==0 else -INF
	var points:=PackedVector2Array([chosen])
	for unit in a._engine6.records:
		if unit.hp>0.0 and unit.active:
			points.append(unit.previous.lerp(unit.position,.5))
	for item in v.scenery:
		v.prop_alpha[item[0]]=minf(v.desired_prop_alpha(item,points),v.prop_contact_alpha(item,chosen))
	a._perf_force_inline_village=true
	await capture("pose_inline")
	a._perf_force_inline_village=false
	await capture("pose_retained")
	a.show_battle_debug=false
	a._perf_render_fraction_override=-1.0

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
	if check(setup_normal(LOC.VILLAGE_A,0),"frozen native village"):
		await frozen_depth("village_inline_a",true)
		await frozen_depth("village_retained",false)
		await frozen_depth("village_inline_b",true)
		check(depth_rows[0].checksum==depth_rows[1].checksum and depth_rows[1].checksum==depth_rows[2].checksum,"same village state")
		await capture_pose_pair()
	a._stop_engine6()
	if check(setup_normal(LOC.VILLAGE_ENTRANCE,0),"frozen entrance"):
		await frozen_depth("entrance_inline",true)
		await frozen_depth("entrance_retained",false)
	a._stop_engine6()
	a._perf_force_inline_village=false
	a._perf_render_fraction_override=-1.0
	case_specs=[["village",LOC.VILLAGE_A,12.0,0],["compact5000",-1,30.0,0]]
	for spec in case_specs:
		if failed:
			break
		await run_sample(spec)
		a._stop_engine6()
		await drawn()
	a._reset_forest()
	await drawn()
	check(a._village_depth.village==null and not a._village_depth.visible,"reset clears depth layer")
	a.free()
	await drawn()
	var f:=FileAccess.open("user://engine6_village_depth.json",FileAccess.WRITE)
	if f!=null:
		f.store_string(JSON.stringify({"depth":depth_rows,"rows":tail_rows,"checks":checks,"failed":failed},"  "))
		f.close()
	else:
		failed=true
	print("ENGINE6_VILLAGE_DEPTH rows=",tail_rows.size()," frozen=",depth_rows.size()," checks=",checks," failed=",failed)
	quit(int(failed or tail_rows.size()!=2 or depth_rows.size()!=5))

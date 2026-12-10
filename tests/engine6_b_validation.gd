extends "res://tests/engine6_render_lifetime_profile.gd"
# One rendered window: normal-HP route trace, scripted progression, scale
# and boss stress. Deliberate fixture kills are recorded, not human play.
var route_rows: Array=[]
var checks:=0
var memory: Array=[]
var spikes: Array=[]
var render_comparisons: Array=[]
var captures: Array=[]
var audio_ok:=false
var route_only:=false
var stress_only:=false
var skip_frozen:=false
var test_size:=Vector2i(1920,1080)
var display: Dictionary={}

func check(ok: bool,label: String) -> bool:
	checks+=1
	if not ok:
		failed=true
		printerr("FAIL ",label)
	return ok

func memory_sample(label: String) -> void:
	var row: Dictionary={"label":label,"ticks_msec":Time.get_ticks_msec(),"pid":OS.get_process_id(),
		"static_bytes":int(Performance.get_monitor(Performance.MEMORY_STATIC)),
		"static_peak_bytes":int(Performance.get_monitor(Performance.MEMORY_STATIC_MAX)),
		"video_bytes":int(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED)),
		"texture_bytes":int(Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED)),
		"buffer_bytes":int(Performance.get_monitor(Performance.RENDER_BUFFER_MEM_USED)),
		"objects":int(Performance.get_monitor(Performance.OBJECT_COUNT)),
		"resources":int(Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT)),
		"nodes":int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))}
	memory.append(row)
	print("B_MEMORY ",JSON.stringify(row))

func capture(label: String) -> void:
	a._process(0.0)
	await drawn()
	await drawn()
	var im:=root.get_texture().get_image()
	check(im.save_png("user://engine6_b_%s.png"%label)==OK,"capture "+label)
	captures.append(label)

func ticks(n: int) -> void:
	for i in n:
		a._physics_process(DT)

func wait_native() -> bool:
	for i in 720:
		if is_instance_valid(a._engine6) or a._engine6_failed:
			break
		ticks(1)
	return is_instance_valid(a._engine6)

func key(code: Key,alt:=false) -> InputEventKey:
	var e:=InputEventKey.new()
	e.physical_keycode=code
	e.keycode=code
	e.pressed=true
	e.alt_pressed=alt
	return e

func exit_stage(label: String) -> bool:
	var zones: Array[Rect2]=a._stage_exit_regions()
	if not check(zones.size()==1,"one forward exit "+label):
		return false
	a.bodies[0]=zones[0].get_center()
	var old: int=a._entry_map().get_instance_id()
	check(not a._advance_stage_exit(.15),"short dwell "+label)
	var changed: bool=a._advance_stage_exit(.11)
	return check(changed and a._entry_map().get_instance_id()!=old,"actual exit dispatcher "+label)

func run_route() -> void:
	seed(20261210)
	check(a.forest_start and a._engine6_selected and a.player_hp==20.0,"normal F5 start")
	for label in ["forest","entrance","village","gate","courtyard","hall","boss"]:
		if failed:
			return
		var hp: float=a.player_hp
		a._begin_entry_combat()
		if not check(wait_native(),"native ownership "+label):
			return
		var starting: int=a.battle.counts.x+a.battle.counts.y
		var shots:=0
		var active_ticks:=0
		a.weapons.selected=BattleWeapons.Weapon.LASER
		# Authored weapon costs/intervals, normal HP, no durable roster.
		for i in 90:
			if not is_instance_valid(a._engine6) or a.player_hp<=0.0:
				break
			if label!="boss" and a.barriers.clock>=a.fire_at and i%6==0:
				for u in a._engine6.records:
					if u.team==1:
						var pose: Array=a._engine6.host.campaign_unit(a._engine6.ids_by_unit[u])
						if not pose.is_empty() and pose[4]>0.0:
							a._engine6_fire_weapon(a.bodies[0].direction_to(pose[1]))
							shots+=1
							break
			if i==12:
				a.player_shield.press(a.barriers.mana[0])
			if i==36:
				a.player_shield.release()
			ticks(1)
			active_ticks+=1
			if i%5==0:
				a._process(DT*5)
				await drawn()
		var trace: Dictionary={"map":label,"start_hp":hp,"end_hp":a.player_hp,"normal_ticks":active_ticks,"starting_units":starting,"ending_units":a.battle.counts.x+a.battle.counts.y,"weapon_requests":shots,"forced_clear":label!="boss"}
		route_rows.append(trace)
		print("B_ROUTE ",JSON.stringify(trace))
		await capture("route_"+label)
		memory_sample("route_"+label)
		if not check(a.player_hp>0.0,"normal HP survives "+label):
			return
		if label=="boss":
			check(is_instance_valid(a._engine6) and a._engine6.statistics().legacy_ai_ticks==0,"boss ordinary ownership")
			# Functional terminal phase fixture, not ordinary victory.
			var before: int=a._souls.balance
			a.field_boss.personal_shield.interrupt(a.barriers.clock,a.field_boss.attack_center())
			a.bullets.spawn(a.field_boss.attack_center()+Vector2(0,8),Vector2.UP*500,0,1000,1.0,0,true)
			ticks(3)
			check(a.field_boss.awakening,"boss actual projectile starts awakening")
			await capture("boss_awakening")
			# Do not use durable HP in this route. Record if normal combat
			# prevents completing the terminal fixture.
			for i in 165:
				ticks(1)
				if i%8==0:
					a._process(DT*8)
					await drawn()
			check(a.field_boss.phase==2 and a.player_hp>0.0,"normal HP reaches phase2")
			if failed:
				return
			await capture("boss_phase2")
			a.field_boss.personal_shield.interrupt(a.barriers.clock,a.field_boss.attack_center())
			a.bullets.spawn(a.field_boss.attack_center()+Vector2(0,8),Vector2.UP*500,0,1000,1.0,0,true)
			ticks(3)
			check(a._active_map().cleared and a._souls.balance==before+SoulEconomy.BOSS_REWARD,"terminal projectile and one boss award")
			await capture("boss_victory")
			break
		var forced:=0
		if is_instance_valid(a._engine6):
			for u in a._engine6.records:
				if u.team==1:
					var pose: Array=a._engine6.host.campaign_unit(a._engine6.ids_by_unit[u])
					if not pose.is_empty() and pose[4]>0.0:
						a._engine6.host.queue_command(1,a._engine6.ids_by_unit[u],100000,Vector2.RIGHT)
						forced+=1
			ticks(1)
		trace["forced_kill_count"]=forced
		if label in ["forest","entrance","village"]:
			a._handle_resurrection_input(true,a.bodies[0])
			ticks(90)
		else:
			ticks(180)
		if not check(a._entry_map().cleared,"scripted clear "+label):
			return
		await capture("clear_"+label)
		if not exit_stage(label):
			return
		await drawn()
	# Real menu drawing and audio-player behavior, not subjective listening.
	a._input(key(KEY_TAB))
	check(a.upgrade_menu.visible and paused,"TAB opens")
	a.upgrade_menu._elapsed=1.0
	a.upgrade_menu.self_modulate.a=1.0
	a.upgrade_menu.queue_redraw()
	await capture("status")
	a.upgrade_menu._input(key(KEY_TAB,true))
	check(a.upgrade_menu.visible,"Alt+Tab preserves status")
	a.upgrade_menu._input(key(KEY_ESCAPE))
	check(not a.upgrade_menu.visible and not paused,"ESC resumes")
	a.counter_feedback.stop()
	audio_ok=a.counter_feedback.weapon(BattleWeapons.Weapon.LASER) and not a.counter_feedback.weapon(BattleWeapons.Weapon.LASER)
	check(audio_ok,"weapon cue plays without rapid restart")
	a.counter_feedback.stop()
	a._reset_forest()
	await drawn()
	memory_sample("after_route_reset")

func record_sample(label: String,row: Dictionary) -> void:
	var f: Array=a._combat_profile.frame_rows.duplicate()
	f.sort_custom(func(x,y):return x.frame_ms>y.frame_ms)
	var top: Array=f.slice(0,mini(8,f.size()))
	var over_8:=0
	var over_16:=0
	for item in f:
		over_8+=int(item.frame_ms>8.3333)
		over_16+=int(item.frame_ms>16.6667)
	spikes.append({"label":label,"top":top,"over_8_33":over_8,"over_16_67":over_16,"frames":f.size()})
	row["over_8_33"]=over_8
	row["over_16_67"]=over_16
	memory_sample(label)

func run() -> void:
	route_only="--route-only" in OS.get_cmdline_user_args()
	stress_only="--stress-only" in OS.get_cmdline_user_args()
	skip_frozen="--skip-frozen" in OS.get_cmdline_user_args()
	if "--b-1440p" in OS.get_cmdline_user_args():
		test_size=Vector2i(2560,1440)
	a=load("res://battlefield/arena.tscn").instantiate()
	root.add_child(a)
	a.set_process(false)
	a.set_physics_process(false)
	a.set_process_input(false)
	a.set_process_unhandled_input(false)
	a.unlocks.saves_enabled=false
	if DisplayServer.get_name()=="headless":
		print("B_RENDER requires rendered window")
		a.free()
		quit(2)
		return
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_NO_FOCUS,true)
	DisplayServer.window_set_size(test_size)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps=0
	RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(),true)
	# Autoload can still apply its startup settings on the first frame.
	await drawn()
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	DisplayServer.window_set_size(test_size)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps=0
	await drawn()
	await drawn()
	display={"window":str(DisplayServer.window_get_size()),"viewport":str(root.get_texture().get_size()),"gpu":RenderingServer.get_video_adapter_name()}
	print("B_DISPLAY ",JSON.stringify(display))
	memory_sample("boot")
	if not stress_only:
		if a._development_maps!=null and a._development_maps.visible:
			a._close_development_maps()
		await run_route()
	# Separate controlled normal route result from durable stress even if
	# normal play did not survive; report both, never hide a route failure.
	var route_failed:=failed
	failed=false
	var scale_counts: Array=[] if route_only else [200,500,1000,2000,5000]
	for count in scale_counts:
		if not setup_roster(count):
			failed=true
			break
		if not skip_frozen and count in [500,5000]:
			for batch in [false,true,false]:
				var r:=await profile(count,false,false,"frozen_body_batch",batch)
				if failed:
					break
				record_sample("frozen_%d_%s_%d"%[count,str(batch),render_comparisons.size()],r)
				render_comparisons.append(r)
			await capture_pair(count)
		if failed:
			break
		var r:=await profile(count,true,false,"active_default",count>=1000)
		if failed:
			break
		check(DisplayServer.window_get_size()==test_size,"scale sample actual window size "+str(count))
		record_sample("active_%d"%count,r)
		rows.append(r)
		await capture("scale_%d"%count)
		a._stop_engine6()
		await drawn()
	if not failed and not route_only:
		for phase in [1,2]:
			await actual_boss(phase)
			if failed:
				break
			record_sample("boss_phase_%d"%phase,boss_rows[-1])
			await capture("stress_boss_%d"%phase)
	a._reset_forest()
	await drawn()
	await drawn()
	memory_sample("after_stress_reset")
	a.free()
	await drawn()
	await drawn()
	memory_sample("after_arena_free")
	var f:=FileAccess.open("user://engine6_b_validation.json",FileAccess.WRITE)
	if f!=null:
		f.store_string(JSON.stringify({"display":display,"route_only":route_only,"stress_only":stress_only,"route":route_rows,"route_failed":route_failed,"checks":checks,"scale":rows,"boss":boss_rows,"frozen_comparisons":render_comparisons,"memory":memory,"spikes":spikes,"captures":captures,"audio_ok":audio_ok,"stress_failed":failed},"  "))
		f.close()
	else:
		failed=true
	print("B_RENDER checks=",checks," route_failed=",route_failed," scale=",rows.size()," boss=",boss_rows.size()," pairs=",render_comparisons.size()," stress_failed=",failed)
	quit(int(route_failed or failed or (not route_only and (rows.size()!=5 or boss_rows.size()!=2))))

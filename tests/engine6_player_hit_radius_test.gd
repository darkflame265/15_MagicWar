extends "res://tests/engine6_campaign_practice_parity_test.gd"

func native_projectile() -> void:
	var dt:=1.0/60.0
	var h:=IndependentBattleHost.new()
	var field:=Rect2(0,0,1200,800)
	var ids:=PackedInt64Array([1,2])
	var points:=PackedVector2Array([Vector2(600,300),Vector2(300,300)])
	var faces:=PackedVector2Array([Vector2.LEFT,Vector2.RIGHT])
	var meta:=PackedFloat64Array([1,ROLE.RANGED,0,0,0,100,14,100,1,1,0,ROLE.SHIELD,1,0,0,100,17,100,1,1])
	for spec in [[14.0,10.0,true],[3.0,10.0,false],[3.0,5.0,true],[3.0,0.0,true]]:
		check(h.setup(ids,points,faces,meta,field,false,false,true,true),"archer fixture")
		check(h.campaign_player_init(Vector2(100,100),30,14,spec[0]),"independent native radius accepted")
		for i in 21:
			h.request_tick()
			h.campaign_sync()
		var shot:=Vector2.INF
		for event in h.campaign_events():
			if event[0]==5:shot=event[4]
		check(shot.is_finite() and h.frame_info().bullets==1,"real hostile arrow in flight")
		if not shot.is_finite():continue
		var axis:=Vector2.LEFT
		var origin:=shot+axis*710.0*dt
		var center:=origin+axis*4.0+Vector2.DOWN*float(spec[1])
		check(h.campaign_player_init(center,30,14,spec[0]) and h.campaign_player_body(center,14,false,0,spec[0]),"split radius init and body update")
		h.request_tick()
		h.campaign_sync()
		var expected:=29.0 if spec[2] else 30.0
		check(h.frame_info().player_hp==expected and h.frame_info().bullets==(0 if spec[2] else 1),"arrow contact at offset "+str(spec))
		# Same segment in the boss projectile owner.
		var sim:=BulletSimulation.new()
		sim.spawn(origin,axis*710.0,1,1,1.0,0)
		var result:=sim.advance(dt,PackedVector2Array([center]),PackedVector4Array(),PackedVector4Array(),3.5,field,PackedVector4Array([Vector4.ZERO]),true,PackedFloat32Array([spec[0]]))
		check(result[0]==(1.0 if spec[2] else 0.0) and sim.get_count()==(0 if spec[2] else 1),"boss projectile owner same geometry")
	h.shutdown()

func melee_boundary() -> void:
	var h:=IndependentBattleHost.new()
	for radius in [14.0,3.0]:
		check(h.setup(PackedInt64Array([1]),PackedVector2Array([Vector2(200,500)]),PackedVector2Array([Vector2.RIGHT]),PackedFloat64Array([1,ROLE.WARRIOR,0,0,0,12,14,12,1,1]),Rect2(0,0,2400,1200),false,false,true,true),"sword boundary setup")
		var player:=Vector2(320,500)
		check(h.campaign_player_init(player,100,radius,3),"sword body radius")
		var locked:=false
		var dashed:=false
		for i in 60:
			h.campaign_player_body(player,radius,false,0,3)
			h.request_tick()
			h.campaign_sync()
			var pose:=h.campaign_special_visual(1)
			if not locked and pose[0]==6 and pose[5]:
				locked=true
				player.y+=38.0
			if pose[0]==7:dashed=true
			elif dashed:break
		check(locked and dashed,"sword locks and dashes")
		check(h.frame_info().player_hp==(97.0 if radius==14.0 else 100.0),"38px lateral contact uses body radius "+str(radius))
	h.shutdown()

func verify_marker(a,label: String) -> void:
	a._queue_combat_hud(0.0)
	var radius:float=a._player_projectile_radius()
	var point:Vector2=a.get_global_transform_with_canvas()*a.old_player.lerp(a.bodies[0],a._render_fraction())
	check(radius==3.0 and a._hud_hit_marker.visible,label+" 3px marker visible")
	check(a._hud_hit_marker.position.is_equal_approx(point),label+" actual interpolated player position")
	check(is_equal_approx(a._hud_hit_key[0],3.0*a.get_canvas_transform().get_scale().x),label+" exact zoom-scaled radius")
	check(a._hud_hit_key[1]==a._precision_flight(),label+" precision styling unchanged")

func run() -> void:
	native_projectile()
	melee_boundary()
	var a=load("res://tests/engine6_scripted_input_arena.tscn").instantiate()
	root.add_child(a)
	a.set_process(false)
	a.set_physics_process(false)
	a._campaign_unlocks=BattleUnlocks.new()
	a._campaign_unlocks.saves_enabled=false
	for loc in Route.ORDER:
		for practice in [false,true]:
			setup_mode(a,loc,practice)
			var label: String=str(loc)+"/"+str(practice)
			verify_marker(a,label+" default")
			check(a._entry_map().player_body_radius()==(3.0 if loc==LOC.LORD_DUEL else 14.0),label+" existing body policy")
			a._set_camera_zoom(a._zoom_default*1.5)
			a._process(.12)
			verify_marker(a,label+" zoom")
			a._perf_retain_hit_marker=false
			a._queue_combat_hud(0.0)
			check(not a._hud_hit_marker.visible and a._hud_motion_commands_live,label+" reference draw path")
			a._perf_retain_hit_marker=true
			verify_marker(a,label+" retained restored")
			a._begin_entry_combat()
			for i in 720:
				if is_instance_valid(a._engine6) or a._engine6_failed:break
				ticks(a,1)
			check(is_instance_valid(a._engine6),label+" native ownership")
			if is_instance_valid(a._engine6):
				check(a._engine6._player_body_radius==a._entry_map().player_body_radius(),label+" native body radius preserved")
			a.battle.collect_bodies(a.bodies[0],a.field_boss,a._player_projectile_radius())
			check(a.battle.collision_radii[0]==3.0 and a.player_target.hit_radius==14.0,label+" projectile vs player body")
	a.free()
	await process_frame
	print("PLAYER_HIT_RADIUS checks=",checks," failures=",failures)
	quit(int(failures>0))

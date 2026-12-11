extends "res://tests/engine6_post_operation_matched.gd"
const Ledger=preload("res://systems/operation_ledger.gd")
var kernel_rows: Array=[]

func route_case(location: int,label: String) -> void:
	CombatEffects._profile_clock_usec=100000000
	if not check(setup_normal(location,0),"route corpus setup"):return
	var cover: FormationCover=a.battle.cover
	var ledger:=Ledger.new()
	ledger.initialize(FormationCover.ROUTE_DETAIL_METRICS)
	cover.route_detail_ledger=ledger
	cover._detail_seen_sweeps.clear()
	var target:=Vector2.INF
	for u in a._engine6.records:
		if u.team==1:
			target=a._engine6.host.campaign_unit(a._engine6.ids_by_unit[u])[1]
			break
	for tick in TICKS:
		if tick==90:a.player_shield.press(a.barriers.mana[0])
		if tick==150:a.player_shield.release()
		if target.is_finite() and tick%36==0 and a.barriers.clock>=a.fire_at:
			a.weapons.selected=BattleWeapons.Weapon.LASER
			a._engine6_fire_weapon(a.bodies[0].direction_to(target))
		ticks(1)
	var queries: Array=cover._detail_seen_sweeps.keys()
	cover.route_detail_ledger=null
	cover.operation_ledger=null
	check(queries.size()>100,"actual query corpus")
	# Use fixed current static geometry and original exact query coordinates.
	# Graph snapshot paths not reproduced; compare only direct sweep kernels.
	cover.begin_shot_queries(1.0)
	var reference:=PackedByteArray()
	for q in queries:reference.append(int(cover.clear_travel(q[0],q[1],q[2])))
	var repeats:=maxi(6,ceili(15000.0/queries.size()))
	for feature in (["prepared","extended"] if label=="village" else ["prepared"]):
		var off:=PackedFloat64Array()
		var on:=PackedFloat64Array()
		for round_index in 6:
			for mode in [false,true] if round_index%2==0 else [true,false]:
				cover.use_prepared_footprint_edges=mode if feature=="prepared" else true
				cover.use_extended_sweep_grid=mode if feature=="extended" else true
				var result:=PackedByteArray()
				for q in queries:result.append(int(cover.clear_travel(q[0],q[1],q[2])))
				check(result==reference,"sweep corpus parity "+feature)
				var stamp:=Time.get_ticks_usec()
				var passes:=0
				for repeat in repeats:
					for q in queries:passes+=int(cover.clear_travel(q[0],q[1],q[2]))
				var elapsed: float=(Time.get_ticks_usec()-stamp)/float(repeats*queries.size())
				check(passes==reference.count(1)*repeats,"timed sweep result parity")
				if mode:on.append(elapsed)
				else:off.append(elapsed)
		kernel_rows.append({"label":label,"feature":feature,"unit":"us/query","queries":queries.size(),"repeats":repeats,"off":Array(off),"on":Array(on)})
	cover.use_prepared_footprint_edges=true
	cover.use_extended_sweep_grid=true
	var off:=PackedFloat64Array()
	var on:=PackedFloat64Array()
	for round_index in 6:
		for mode in [false,true] if round_index%2==0 else [true,false]:
			cover.reuse_navigation_wall_list=mode
			cover.begin_shot_queries(1.0)
			var reference_walls:=cover._navigation_walls.duplicate()
			var stamp:=Time.get_ticks_usec()
			for i in 2000:
				cover.end_shot_queries()
				cover.begin_shot_queries(float(i))
			var elapsed: float=(Time.get_ticks_usec()-stamp)/2000.0
			check(cover._navigation_walls==reference_walls,"scope parity")
			if mode:on.append(elapsed)
			else:off.append(elapsed)
	kernel_rows.append({"label":label,"feature":"scope","unit":"us/scope","walls":cover.ruins.size(),"off":Array(off),"on":Array(on)})
	cover.end_shot_queries()
	a._stop_engine6()

func bullet_case() -> void:
	CombatEffects._profile_clock_usec=100000000
	if not check(setup_normal(LOC.LORD_DUEL,2),"boss terrain setup"):return
	var bodies:=PackedVector2Array([a.bodies[0]])
	var units:=PackedVector4Array([Vector4.ZERO])
	for u in a._engine6.records:
		if u.hp<=0 or not u.active:continue
		bodies.append(u.position)
		units.append(Vector4(u.team,0,0,0))
	var edges:=PackedVector4Array()
	var walls:=PackedVector4Array()
	for wall in a.barriers.walls:
		if wall.hp<=0 or wall.deploy_at>a.barriers.clock:continue
		var first:=edges.size()
		for i in range(1,wall.points.size()):
			var p: Vector2=wall.points[i-1]
			var q: Vector2=wall.points[i]
			edges.append(Vector4(p.x,p.y,q.x,q.y))
		walls.append(Vector4(-2 if wall.background_terrain else wall.team,wall.hp,first,edges.size()))
	check(walls.size()>20 and bodies.size()>40,"authored wall and body coverage")
	var rng:=RandomNumberGenerator.new()
	rng.seed=90231
	var schedule: Array=[]
	for i in 1000:
		var pos:=Vector2(rng.randf_range(100,2500),rng.randf_range(100,1400))
		var velocity:=Vector2.from_angle(rng.randf_range(0,TAU))*rng.randf_range(160,700)
		schedule.append([pos,velocity,0 if i%20==0 else 1,0 if i%20==0 else BulletField.BOSS_RAIN+i%7])
	var reference:=""
	for feature in ["wall","touched","sparse","all"]:
		var off:=PackedFloat64Array()
		var on:=PackedFloat64Array()
		for round_index in 8:
			for mode in [false,true] if round_index%2==0 else [true,false]:
				var sim:=BulletSimulation.new()
				sim.set_wall_filtering(mode if feature in ["wall","all"] else true)
				sim.set_touched_grid(mode if feature in ["touched","all"] else true)
				sim.set_sparse_grid(mode if feature in ["sparse","all"] else true)
				for q in schedule:sim.spawn(q[0],q[1],q[2],3.0,2.5,q[3],0,false,0,q[2]==0)
				var elapsed:=0
				var trace:=HashingContext.new()
				trace.start(HashingContext.HASH_SHA256)
				for tick in 120:
					# Replenish identically, keep timing exclusive to native advance.
					for i in 10:
						var q: Array=schedule[(tick*10+i)%schedule.size()]
						sim.spawn(q[0],q[1],q[2],3.0,2.5,q[3],0,false,0,q[2]==0)
					var stamp:=Time.get_ticks_usec()
					var result:=sim.advance(DT,bodies,edges,walls,BarrierSystem.HALF_WIDTH,Rect2(-300,-300,3600,2400),units,true,PackedFloat32Array())
					elapsed+=Time.get_ticks_usec()-stamp
					trace.update(var_to_bytes([result,sim.get_impacts(),sim.get_player_damage(),sim.render_buffers(sim.get_count())]))
				var hash:=trace.finish().hex_encode()
				if reference.is_empty():reference=hash
				check(hash==reference,"native kernel exact parity "+feature)
				if mode:on.append(float(elapsed)/120.0)
				else:off.append(float(elapsed)/120.0)
		kernel_rows.append({"label":"boss2_terrain_synthetic_bullets","feature":feature,"unit":"us/advance","walls":walls.size(),"bodies":bodies.size(),"initial_bullets":1000,"off":Array(off),"on":Array(on),"trace":reference})
	a._stop_engine6()

func run() -> void:
	if DisplayServer.get_name()!="headless":quit(2);return
	a=load("res://battlefield/arena.tscn").instantiate()
	root.add_child(a)
	a.set_process(false)
	a.set_physics_process(false)
	a.set_process_input(false)
	a.set_process_unhandled_input(false)
	a.unlocks.saves_enabled=false
	await process_frame
	a._close_development_maps()
	route_case(LOC.FOREST_PATH,"forest")
	route_case(LOC.VILLAGE_ENTRANCE,"entrance")
	route_case(LOC.VILLAGE_A,"village")
	bullet_case()
	CombatEffects._profile_clock_usec=-1
	a.free()
	await process_frame
	var file:=FileAccess.open("user://engine6_post_operation_kernels.json",FileAccess.WRITE)
	if file==null:failed=true
	else:
		file.store_string(JSON.stringify({"checks":checks,"failed":failed,"rows":kernel_rows},"  "))
		file.close()
	print("KERNEL_REVIEW checks=",checks," failed=",failed," rows=",JSON.stringify(kernel_rows))
	quit(int(failed))

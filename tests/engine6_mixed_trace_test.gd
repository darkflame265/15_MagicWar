extends SceneTree
# Diagnostic, not a claim that approximate AI is already equivalent.
const FIXTURE = preload("res://tests/crowd_spacing_test.gd")
const ROLE := BattalionBattle.Role
const DT := 1.0/60.0
const TICKS := 360
var fixture := FIXTURE.new()
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL ",label)

func make_battle(terrain: bool) -> BattalionBattle:
	var b: BattalionBattle=fixture.make_battle(false)
	b.pursuit_enabled=false
	var roles := [ROLE.SHIELD,ROLE.RANGED,ROLE.MAGE,ROLE.CLERIC,ROLE.KNIGHT,ROLE.SKELETON,ROLE.GIANT_SKELETON]
	for team in 2:
		for k in roles.size():
			var role: int=roles[k]
			var count := 1 if role==ROLE.KNIGHT or role==ROLE.GIANT_SKELETON else 3 if role==ROLE.CLERIC else 5
			var center := Vector2(1000+team*470,500+k*75)
			b._add_squad(team,role,center,Vector2.ZERO,count,team==0)
			for i in count:
				var unit := b.squads[-1].soldiers[i]
				unit.position=center+Vector2((i%3)*30.0,floori(i/3.0)*34.0)
				unit.previous=unit.position
	if terrain:
		b.cover.ruins.append(b.cover.barriers.add_ruin(Vector2(1235,610),Vector2(1235,875)))
	return b

func sample(units: Array, states: Array, initial: PackedVector2Array, shots: PackedInt32Array, distance: PackedFloat64Array) -> Dictionary:
	var groups := {}
	for i in units.size():
		var u: BattalionBattle.Soldier=units[i]
		var row: Array=states[i]
		var key := "%d:%d" % [u.team,u.field_role]
		if not groups.has(key):
			groups[key]={"alive":0,"hp":0.0,"shots":0,"distance":0.0,"displacement":0.0}
		var g: Dictionary=groups[key]
		g.alive+=int(row[1]>0.0)
		g.hp+=float(row[1])
		g.shots+=shots[i]
		g.distance+=distance[i]
		g.displacement+=initial[i].distance_to(row[0])
	return groups

func trial(native: bool, terrain: bool) -> Dictionary:
	seed(20261210)
	var b:=make_battle(terrain)
	var units: Array=[]
	var ids:=PackedInt64Array()
	var points:=PackedVector2Array()
	var faces:=PackedVector2Array()
	var meta:=PackedFloat64Array()
	for squad in b.squads:
		for u in squad.soldiers:
			units.append(u)
			ids.append(units.size())
			points.append(u.position)
			faces.append(squad.facing)
			meta.append_array(PackedFloat64Array([u.team,u.field_role,u.squad_index,u.formation_index,int(u.undead),u.max_hp,u.hit_radius,u.hp,int(u.active),1.0]))
	var h:=IndependentBattleHost.new()
	var bullets:=BulletField.new()
	root.add_child(bullets)
	if native:
		check(h.setup(ids,points,faces,meta,b.field,false,false,true,true),"native setup")
		var edges:=PackedVector2Array()
		for wall in b.cover.ruins:
			edges.append_array(wall.points)
		check(h.configure_terrain(edges,true,true,true),"same terrain")
		h.campaign_set_pursuit(false)
		h.campaign_sync()
	var player:=Vector2(-1100,-1100)
	var shots:=PackedInt32Array()
	var distance:=PackedFloat64Array()
	var last_fire:=PackedFloat64Array()
	shots.resize(units.size())
	distance.resize(units.size())
	last_fire.resize(units.size())
	var last:=points.duplicate()
	var initial: Array=[]
	for u in units:
		initial.append([u.position,u.hp])
	var samples: Array=[{"tick":0,"roles":sample(units,initial,points,shots,distance)}]
	var elapsed:=0.0
	for tick in TICKS:
		var started:=Time.get_ticks_usec()
		if native:
			check(h.request_tick(),"native tick")
			h.campaign_sync()
		else:
			b.advance(DT,bullets,player,null,0.0)
			b.collect_bodies(player)
			bullets.advance(DT,b.cover.barriers,b.collision_positions,false,b.collision_units,b.field,b.field,b.collision_radii,null,player,Callable(),b.collision_ids,b.collision_defensive_contributions)
			b.apply_damage(bullets.damage_by_body,bullets.absorbed,player,bullets.player_damage_by_body)
		elapsed+=(Time.get_ticks_usec()-started)/1000.0
		var states: Array=[]
		if native:
			for event in h.campaign_events():
				if event[0]==5 and event[1]>0:
					shots[event[1]-1]+=1
			for row in h.campaign_roster():
				states.append([row[1],row[4]])
		else:
			for i in units.size():
				var u: BattalionBattle.Soldier=units[i]
				if u.shot_flash_until>last_fire[i]:
					shots[i]+=1
					last_fire[i]=u.shot_flash_until
				states.append([u.position,u.hp])
		check(states.size()==units.size(),"stable roster")
		for i in states.size():
			check(states[i][0].is_finite() and is_finite(states[i][1]),"finite state")
			distance[i]+=last[i].distance_to(states[i][0])
			last[i]=states[i][0]
		if (tick+1) in [60,180,360]:
			samples.append({"tick":tick+1,"roles":sample(units,states,points,shots,distance)})
	var result: Dictionary={"native":native,"terrain":terrain,"units":units.size(),"mean_step_ms":elapsed/TICKS,"legacy_ticks":b._tick,"samples":samples}
	if native:
		var f:=h.frame_info()
		check(f.wards==0 and f.volley_cycles==0 and f.volley_shots==0,"retired tactics absent")
		check(b._tick==0,"no legacy AI on native side")
		h.shutdown()
	bullets.free()
	return result

func run() -> void:
	var results: Array=[]
	for terrain in [false,true]:
		var old:=trial(false,terrain)
		var candidate:=trial(true,terrain)
		check(old.samples[0]==candidate.samples[0],"identical starting role state")
		results.append(old)
		results.append(candidate)
		print("MIXED_TRACE "+JSON.stringify({"terrain":terrain,"legacy":old.samples[-1],"native":candidate.samples[-1]}))
	var f:=FileAccess.open("user://engine6_mixed_trace.json",FileAccess.WRITE)
	check(f!=null,"write report")
	if f!=null:
		f.store_string(JSON.stringify(results,"  "))
		f.close()
	fixture.free()
	print("ENGINE6_MIXED_TRACE failures=",failures)
	quit(int(failures>0))

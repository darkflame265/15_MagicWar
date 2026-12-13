extends "res://tests/engine6_campaign_practice_parity_test.gd"
# Authored gate formation, directional damage, and bounded route probes.
# Route probes use ordinary movement/fire input and report outcomes, not balance assertions.

func formation(a) -> void:
	setup_mode(a,LOC.LORD_GATE,true)
	var roles: Dictionary={}
	var shields: Array[Vector2]=[]
	var archers: Array[Vector2]=[]
	for s in a.battle.squads:
		for u in s.soldiers:
			if u.team!=1:continue
			roles[u.field_role]=roles.get(u.field_role,0)+1
			check(a.battle.cover.clear_travel(u.position,u.position+Vector2(0.1,0),u.hit_radius),"enemy spawn clear")
			if u.field_role==ROLE.SHIELD:shields.append(u.position)
			if u.field_role==ROLE.RANGED:archers.append(u.position)
	check(roles=={ROLE.SHIELD:8,ROLE.RANGED:6},"exact gate roster")
	check(shields.size()==8 and archers.size()==6,"exact positions")
	if shields.size()==8 and archers.size()==6:
		for pt in shields:check(is_equal_approx(pt.x,1008.0),"single shield line")
		for pt in archers:check(pt.x>1008.0,"archers behind shield line")
		shields.sort_custom(func(x,y):return x.y<y.y)
		check(is_equal_approx(shields[-1].y-shields[0].y,217.0),"shield line width")
	for y in [367.0,610.0]:
		check(a.battle.cover.clear_travel(Vector2(610,y),Vector2(1250,y),18.0),"open flank "+str(y))
	var roster: Dictionary={}
	for group in Start.build(LOC.LORD_COURTYARD).roster:roster[group.role]=group.health.size()
	check(roster.get(ROLE.SHIELD,0)==8 and roster.get(ROLE.RANGED,0)==8 and roster.get(ROLE.MAGE,0)==0,"courtyard Practice roster follows new gate")

func directional_hit(direction: Vector2,expected: float,guarded: bool) -> void:
	var h:=IndependentBattleHost.new()
	check(h.setup(PackedInt64Array([1]),PackedVector2Array([Vector2(500,400)]),PackedVector2Array([Vector2.LEFT]),PackedFloat64Array([1,ROLE.SHIELD,0,0,0,80,17,80,1,1]),Rect2(0,0,1600,960),false,false,true,true),"directional shield fixture")
	h.campaign_player_init(Vector2(100,400),20,14)
	check(h.queue_command(1,1,10.0,direction),"directional hit command")
	check(h.request_tick(),"directional native tick")
	h.campaign_sync()
	var matched:=false
	for event in h.campaign_events():
		if event[0]==1 and event[2]==1:
			matched=event[3]==expected and event[7]==guarded
	check(matched and h.campaign_unit(1)[4]==80.0-expected,"directional damage and guarded feedback "+str(direction))
	print("GATE_DIRECTION direction=",direction," loss=",80.0-h.campaign_unit(1)[4]," expected_guard=",guarded)
	h.shutdown()

func probe(a,label: String,waypoints: Array[Vector2]) -> void:
	setup_mode(a,LOC.LORD_GATE,true)
	a._begin_entry_combat()
	for i in 720:
		if is_instance_valid(a._engine6) or a._engine6_failed:break
		ticks(a,1)
	if not is_instance_valid(a._engine6):
		check(false,"route probe native start "+label)
		return
	var hp: float=a.player_hp
	var min_hp:=hp
	var index:=0
	var peak:=0
	var elapsed:=0
	var end:=a.bodies[0] as Vector2
	for i in 900:
		if a.player_hp<=0 or a._entry_map().cleared or paused or not is_instance_valid(a._engine6):break
		if index<waypoints.size() and a.bodies[0].distance_to(waypoints[index])<18.0:index+=1
		a.test_move=(waypoints[index]-a.bodies[0]).normalized() if index<waypoints.size() else Vector2.ZERO
		var aim:=Vector2.INF
		var best:=INF
		for u in a._engine6.records:
			if u.team!=1:continue
			var row: Array=a._engine6.host.campaign_unit(a._engine6.ids_by_unit[u])
			if row.is_empty() or not row[5]:continue
			var point: Vector2=row[1]
			if not a.battle.cover.clear_travel(a.bodies[0],point,1.0):continue
			var dist: float=a.bodies[0].distance_squared_to(point)
			if dist<best:best=dist;aim=point
		a.test_fire=aim.is_finite()
		if a.test_fire:a.test_aim=aim
		ticks(a,1)
		elapsed+=1
		min_hp=minf(min_hp,a.player_hp)
		end=a.bodies[0]
		if is_instance_valid(a._engine6):
			var f: Dictionary=a._engine6.host.frame_info()
			peak=maxi(peak,f.pursuing+f.pressure_local)
	a.test_move=Vector2.ZERO
	a.test_fire=false
	print("GATE_PROBE route=",label," seconds=",float(elapsed)/60.0," cleared=",a._entry_map().cleared," enemies=",a.battle.counts.y," hp_loss=",hp-min_hp," peak_response=",peak," waypoints=",index,"/",waypoints.size()," end=",end)

func run() -> void:
	var a=load("res://tests/engine6_scripted_input_arena.tscn").instantiate()
	root.add_child(a)
	a.set_process(false)
	a.set_physics_process(false)
	a._campaign_unlocks=BattleUnlocks.new()
	a._campaign_unlocks.saves_enabled=false
	formation(a)
	directional_hit(Vector2.RIGHT,2.0,true)
	directional_hit(Vector2.UP,10.0,false)
	directional_hit(Vector2.LEFT,10.0,false)
	probe(a,"front",[Vector2(850,480)])
	probe(a,"flank",[Vector2(610,610),Vector2(1050,610)])
	probe(a,"rear",[Vector2(610,610),Vector2(1230,610),Vector2(1230,480)])
	a.free()
	print("ENGINE6_GATE_FORMATION checks=",checks," failures=",failures)
	quit(int(failures>0))

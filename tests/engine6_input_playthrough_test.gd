extends "res://tests/engine6_playthrough_memory.gd"
var route: PackedVector2Array
var planned_target:=Vector2.INF
var next_plan:=0
var last_point:=Vector2.INF
var stuck:=0
var diagnostics: Array=[]
var completed_maps: Array=[]
var movement_ticks:=0
func new_plan() -> void:
	route=PackedVector2Array()
	planned_target=Vector2.INF
	next_plan=0
	last_point=Vector2.INF
	stuck=0
func step_route() -> void:
	while not route.is_empty() and a.bodies[0].distance_to(route[0])<10.0:
		route.remove_at(0)
	a.test_move=a.bodies[0].direction_to(route[0]) if not route.is_empty() else Vector2.ZERO
func choose_vantage(target: Vector2,field: Rect2,retreat: bool) -> PackedVector2Array:
	var cover: FormationCover=a.battle.cover
	var start: Vector2=a.bodies[0]
	var goals:=PackedVector2Array()
	var axis:=target.direction_to(start)
	if axis==Vector2.ZERO:axis=Vector2.RIGHT
	for distance in ([300.0,420.0,500.0] if retreat else [180.0,260.0,330.0,420.0,100.0,80.0,60.0]):
		for offset in [0.0,.35,-.35,.7,-.7,1.05,-1.05,1.57,-1.57,2.1,-2.1,PI]:
			var goal: Vector2=target+axis.rotated(offset)*distance
			if field.has_point(goal) and cover._valid_route_point(goal,field,18.0,Vector2.INF) and cover.clear_travel(goal,target,4.0):
				goals.append(goal)
	return cover.route_to(start,goals,18.0,field) if not goals.is_empty() else PackedVector2Array()
func boss_control(_tick: int, _target: Vector2, _field: Rect2) -> void:
	pass

func combat(label: String) -> Dictionary:
	new_plan()
	var entry_hp: float=a.player_hp
	var start_enemies: int=a.battle.counts.y
	var field: Rect2=a.battle.field.grow(-25)
	var target:=Vector2.INF
	var shots:=0
	var blinks:=0
	var elapsed:=0
	var trace: Array=[]
	var before_hp: float=a.player_hp
	var native_seen:=false
	var legacy_ticks:=0
	var early_e_checked:=false
	for i in 10800:
		if a.player_hp<=0.0 or a._entry_map().cleared or (label in ["forest","entrance","village"] and a.battle.counts.y==0):break
		if is_instance_valid(a._engine6):
			if not native_seen or i%60==0:
				legacy_ticks=maxi(legacy_ticks,int(a._engine6.statistics().legacy_ai_ticks))
			native_seen=true
			if not early_e_checked and label in ["forest","entrance","village"] and a.battle.counts.y>0:
				var before_ready: float=a.spells.ready[2]
				a._input(key(KEY_E))
				check(a.spells.ready[2]==before_ready,"early E input blocked "+label)
				early_e_checked=true
		if i%6==0:
			target=pick_target()
			if not target.is_finite() and not is_instance_valid(a._engine6):
				for u in a.battle.living_targets(1):
					target=u.attack_center()
					break
		a.test_move=Vector2.ZERO
		a.test_fire=target.is_finite()
		if target.is_finite():
			a.test_aim=target
			var gap: float=a.bodies[0].distance_to(target)
			var line: bool=a.battle.cover.clear_travel(a.bodies[0],target,4.0)
			var retreat: bool=label in ["gate","courtyard","hall","boss"] and gap<240.0
			if last_point.is_finite() and a.bodies[0].distance_to(last_point)<.1 and not route.is_empty():stuck+=1
			else:stuck=0
			last_point=a.bodies[0]
			if i>=next_plan and (route.is_empty() or planned_target.distance_to(target)>70 or stuck>12):
				next_plan=i+24
				planned_target=target
				route=choose_vantage(target,field,retreat) if not line or gap>400 or retreat else PackedVector2Array()
				if not route.is_empty() and (stuck>12 or (not line and route.size()>1)) and a.barriers.clock>=a.spells.ready[3]:
					if a._try_blink(route[-1]):
						blinks+=1
						route.clear()
			step_route()
			# Circle during the boss duel rather than remaining on telegraphs.
			if label=="boss" and line and route.is_empty():
				var side: Vector2=target.direction_to(a.bodies[0]).orthogonal()
				var desired: Vector2=a.bodies[0]+side*100
				if not field.has_point(desired):side=-side
				a.test_move=side
			if i%180==12 and a.barriers.clock>=a.spells.ready[1]:
				if label=="boss":
					a._handle_lightning_input(true,target)
					a._handle_lightning_input(false,target)
				else:
					a._engine6_lightning_input(true,target)
					a._engine6_lightning_input(false,target)
			if i%180==30 and label not in ["forest","entrance","village"]:
				a._input(key(KEY_E))
			if i%120==10 and label in ["gate","courtyard","hall","boss"]:
				a.player_shield.press(a.barriers.mana[0])
			if i%120==65:a.player_shield.release()
			if label=="boss":boss_control(i,target,field)
			if i%600==0:
				trace.append({"tick":i,"player":str(a.bodies[0]),"target":str(target),"gap":gap,"line":line,"route":route.size(),"hp":a.player_hp,"enemies":a.battle.counts.y})
		var fire_before: float=a.fire_at
		var point_before: Vector2=a.bodies[0]
		ticks(1)
		if a.fire_at!=fire_before:shots+=1
		if point_before.distance_to(a.bodies[0])>.01:movement_ticks+=1
		elapsed+=1
		if a.player_hp<before_hp:
			trace.append({"tick":i,"hp":a.player_hp,"damage":before_hp-a.player_hp})
		before_hp=a.player_hp
		if i%120==0:
			if "--capture-input-run" in OS.get_cmdline_user_args() and DisplayServer.get_name()!="headless":
				a._process(DT)
				await drawn()
				if label=="boss" and a.field_boss.active and not a.field_boss.awakening:
					var tag: String="input_boss_phase_"+str(a.field_boss.phase)
					if not captures.has(tag):await capture(tag)
			else:await process_frame
	a.test_fire=false
	a.test_move=Vector2.ZERO
	a.player_shield.release()
	if a.player_hp>0 and a.battle.counts.y==0 and label in ["forest","entrance","village"]:
		a._input(key(KEY_E))
		ticks(180)
	check(native_seen and legacy_ticks==0,"native active ownership "+label)
	var result: Dictionary={"native_seen":native_seen,"legacy_ticks_sampled":legacy_ticks,"map":label,"ticks":elapsed,"entry_hp":entry_hp,"hp":a.player_hp,"start_enemies":start_enemies,"enemies":a.battle.counts.y,"allies":a.battle.counts.x,"clear":a._entry_map().cleared,"shots":shots,"blinks":blinks,"trace":trace,"boss_hp":a.field_boss.hp if a.field_boss!=null else -1}
	if not result.clear and is_instance_valid(a._engine6):
		var remain: Array=[]
		for u in a._engine6.records:
			var row: Array=a._engine6.host.campaign_unit(a._engine6.ids_by_unit[u])
			if u.team==1 and not row.is_empty() and row[4]>0:
				remain.append({"id":row[0],"position":str(row[1]),"hp":row[4],"role":u.field_role})
		result.remaining=remain
	print("INPUT_COMBAT ",JSON.stringify(result))
	return result
func walk_exit(label: String) -> bool:
	var map_id: int=a._entry_map().get_instance_id()
	var cover: FormationCover=a.battle.cover
	var field: Rect2=a.battle.field.grow(-20)
	new_plan()
	for i in 1800:
		if a._entry_map().get_instance_id()!=map_id:
			a.test_move=Vector2.ZERO
			print("WALK_EXIT ",label," ticks=",i)
			return true
		var zones: Array[Rect2]=a._stage_exit_regions()
		a.test_move=Vector2.ZERO
		if not zones.is_empty():
			var goal: Vector2=zones[0].get_center()
			if i%60==0 or route.is_empty():
				route=cover.route_to(a.bodies[0],PackedVector2Array([goal]),18.0,field)
			if StageExitZone.index_at(a.bodies[0],zones)<0:step_route()
		ticks(1)
	a.test_move=Vector2.ZERO
	print("WALK_EXIT_BLOCKED ",label," point=",a.bodies[0]," zones=",a._stage_exit_regions())
	return false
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
	check(a.forest_start and a._engine6_selected and a.player_hp==20,"default start")
	seed(20261211)
	a.rng.seed=20261211
	for label in ["forest","entrance","village","gate","courtyard","hall","boss"]:
		var row:=await combat(label)
		diagnostics.append(row)
		if not row.clear:break
		completed_maps.append(label)
		if label=="boss":break
		if not check(walk_exit(label),"walked exit "+label):break
		await process_frame
	check(completed_maps.size()>=6 and diagnostics.size()==7,"six stages clear and boss reached")
	if a.player_hp<=0:
		var old: int=a._entry_map().get_instance_id()
		a._input(key(KEY_R))
		check(a.player_hp==20 and a._entry_map().get_instance_id()!=old,"defeat restart")
	a.free()
	await process_frame
	var f:=FileAccess.open("user://engine6_input_playthrough.json",FileAccess.WRITE)
	if f!=null:
		f.store_string(JSON.stringify({"maps":completed_maps,"rows":diagnostics,"movement_ticks":movement_ticks,"checks":checks,"failed":failed},"  "))
		f.close()
	else:failed=true
	print("INPUT_PLAYTHROUGH checks=",checks," failed=",failed," maps=",completed_maps," moved_ticks=",movement_ticks)
	quit(int(failed))

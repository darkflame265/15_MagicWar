extends SceneTree

var failures := 0

func check(ok: bool, label: String) -> void:
	if ok:
		print("PASS ", label)
	else:
		failures += 1
		printerr("FAIL ", label)

func _initialize() -> void:
	call_deferred("_run")

func fixture(v: VillageA) -> void:
	var map := BattleStage.new()
	map.battle = BattalionBattle.new()
	map.barriers = BarrierSystem.new()
	map.spells = BattleSpells.new()
	v.setup(map)
	map.prepare_entry(v.entry_point)

func _run() -> void:
	var anvil := Workstation.new()
	anvil.configure(Workstation.Kind.ANVIL,Vector2(100,100),Vector2(80,100),Vector2(90,90),1,0.0)
	anvil.advance(0.0,true)
	anvil.advance(0.81,true)
	check(anvil.impact_count==0,"no contact before downstroke")
	anvil.advance(0.83,true)
	check(anvil.frame(0.83)==1 and anvil.impact_count==1 and anvil.effect_age(0.83)==0.0,"anvil contact matches strike frame")
	check(anvil.take_sound() and not anvil.take_sound(),"sound event consumed only once")
	anvil.advance(0.95,true)
	check(anvil.impact_count==1,"one impact per cycle")
	anvil.advance(2.94,true)
	check(anvil.impact_count==2,"next cycle strikes once")
	anvil.stop(2.94)
	check(not anvil.active and is_inf(anvil.effect_age(2.94)) and not anvil.take_sound(),"stop clears visual and sound events")
	check(anvil.position==Vector2(100,100),"anvil position persists")
	var missed := Workstation.new()
	missed.configure(Workstation.Kind.ANVIL,Vector2.ZERO,Vector2.ZERO,Vector2.ZERO,3,0.0)
	missed.advance(0.0,true)
	missed.advance(1.6,true)
	check(missed.impact_count==0 and not missed.take_sound(),"skipped contact pose does not emit a late hit")

	var wood := Workstation.new()
	var standing := Vector2(100,100)
	var contact := CivilianPose.firewood_contact(standing)
	wood.configure(Workstation.Kind.CHOP_FIREWOOD,Vector2(115,118),standing,contact,9,0.0)
	var pixel := CivilianPose.FIREWOOD_WORK.get_image().get_pixelv(Vector2i(320,160)+Vector2i(CivilianPose.FIREWOOD_EDGE))
	check(pixel.a>0.9 and contact.is_equal_approx(standing+Vector2(15,5.7)),"firewood contact is authored on the actual axe edge")
	wood.advance(0.0,true)
	wood.advance(0.6,true)
	check(wood.frame(0.6)==1 and not wood.log_split and wood.impact_count==0,"raise axe without splitting the log")
	wood.advance(1.31,true)
	check(wood.frame(1.31)==2 and wood.log_split and wood.impact_count==1 and wood.take_sound(),"strike frame splits log and emits one contact sound")
	wood.advance(1.42,true)
	check(wood.impact_count==1 and not wood.take_sound() and not wood.load_firewood(1.42),"no duplicate contact or restock during hit")
	wood.advance(1.8,true)
	check(wood.frame(1.8)==3,"recover axe after split")
	wood.advance(4.11,true)
	check(wood.frame(4.11)==0 and wood.impact_count==1 and wood.log_split,"split log persists without magical automatic replacement")
	wood.advance(5.61,true)
	check(wood.load_firewood(5.61) and not wood.log_split,"explicit restock while idle permits next chop")
	wood.advance(6.91,true)
	check(wood.log_split and wood.impact_count==2,"restocked log splits only at next contact")
	wood.stop(6.92)
	check(wood.log_split and not wood.active and not wood.take_sound() and is_inf(wood.effect_age(6.92)) and not wood.load_firewood(6.92),"combat cancellation preserves log state and clears effects")
	wood.advance(10.0,false)
	check(wood.impact_count==2 and wood.log_split,"disabled workstation never resumes")
	check(not VillageA.legacy_work_pose(VillageA.Job.CARPENTER) and VillageA.legacy_work_pose(VillageA.Job.FARMER),"unbound axe workers no longer play legacy empty-air swings")

	var hay := Workstation.new()
	hay.configure(Workstation.Kind.HAY,Vector2(100,100),Vector2(76,86),Vector2(100,100),2,0.0)
	hay.advance(0.0,true)
	hay.advance(0.55,true)
	check(hay.frame(0.55)==0 and hay.impact_count==1 and not hay.carrying,"fork penetrates pile before lifting")
	hay.advance(1.2,true)
	check(hay.frame(1.2)==1 and hay.carrying and hay.carried_point.is_finite(),"independent cargo lifts with fork")
	var lift := hay.carried_point
	hay.advance(2.0,true)
	check(hay.frame(2.0)==2 and hay.carrying and hay.carried_point.x>lift.x,"cargo moves to deposit point")
	hay.advance(2.5,true)
	check(hay.deposited and not hay.carrying,"deposit remains on ground")
	hay.advance(3.1,true)
	hay.advance(3.6,true)
	hay.advance(4.2,true)
	check(hay.carrying,"second transfer in progress")
	hay.stop(4.2)
	check(not hay.carrying and hay.deposited and hay.dropped_at.is_finite() and hay.dropped_at.y==hay.contact_point.y,"interrupted cargo falls to ground and prior deposit persists")
	var drop := hay.dropped_at
	hay.stop(5.0)
	check(hay.dropped_at==drop and hay.impact_count==2,"repeated cancellation never duplicates cargo or contacts")
	hay.advance(5.1,true)
	check(not hay.carrying and hay.impact_count==2,"resume after contact does not create phantom cargo")

	for v in [VillageEntrance.new(),VillageA.new()]:
		fixture(v)
		var map: BattleStage = v.area
		var expected := 2 if v is VillageEntrance else 7
		check(v.workstations.size()==expected,"each worker has a separate object state")
		var ids := {}
		var points := {}
		for person in v.civilians:
			if person.station==null:
				continue
			var station: Workstation = person.station
			ids[station.worker_id]=true
			points[station.position]=true
			check(station.worker_id==person.body.get_instance_id() and station.worker_position==person.home and station.contact_point==person.work_target,"worker linked to assigned object and contact")
			if station.kind==Workstation.Kind.ANVIL:
				var found := false
				for item in v.scenery:
					if not item[3] and item[1]==2 and item[0]==station.position:
						found = not v.scenery_footprint(item).is_empty()
				check(found,"anvil remains a collidable scenery object")
			elif station.kind in [Workstation.Kind.HAY,Workstation.Kind.TILL_SOIL]:
				check(map.battle.cover.outside_ruins(station.position,station.position,0.0).is_equal_approx(station.position),"loose hay introduces no collision")
		check(ids.size()==expected and points.size()==expected,"unique workers and object coordinates")
		for i in 420:
			map.battle.clock += 1.0/60.0
			v.advance_preparation(1.0/60.0,v.entry_point)
		var impacts := 0
		for station in v.workstations:
			impacts += station.impact_count
		check(impacts>=4,"both stations repeatedly interact during preparation")
		map.begin_combat(v.entry_point)
		v.advance(v.entry_point,1.0/60.0)
		var canceled := true
		for person in v.civilians:
			if person.station!=null:
				canceled = canceled and not person.station.active and not v.work_ready(person,person.home)
		check(canceled,"combat stops work even before local awareness")
		for i in 240:
			map.battle.clock += 1.0/60.0
			v.advance(v.entry_point,1.0/60.0)
		var after := 0
		for station in v.workstations:
			after += station.impact_count
		check(after==impacts and v.workstations.size()==expected,"no new work after combat; objects persist")

	var arena = load("res://battlefield/arena.tscn").instantiate()
	root.add_child(arena)
	await process_frame
	arena.set_physics_process(false)
	arena._reset_forest()
	for i in 180:
		arena._physics_process(1.0/60.0)
	var forest: ForestPath = arena.forest
	check(forest.tree_station.impact_count>0 and is_finite(forest.tree_hit_at),"forest woodcutter uses common contact event")
	var count := forest.tree_station.impact_count
	arena.bodies[0] = Vector2(350,420)
	arena._physics_process(1.0/60.0)
	check(forest.area.combat_started and not forest.tree_station.active and forest.tree_sway(arena.battle.clock)==0.0,"leaving entry immediately stops distant woodcutter")
	for i in 180:
		arena._physics_process(1.0/60.0)
	check(forest.tree_station.impact_count==count,"forest does not restart chopping during combat")
	print("WORKSTATION FAILURES: ",failures)
	quit(1 if failures else 0)

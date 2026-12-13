extends SceneTree

var failures := 0
func check(ok: bool, label: String) -> void:
	if ok:
		print("PASS ",label)
	else:
		failures += 1
		printerr("FAIL ",label)

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var map := BattleStage.new()
	map.battle = BattalionBattle.new()
	map.barriers = BarrierSystem.new()
	map.spells = BattleSpells.new()
	var v := VillageA.new()
	v.setup(map)
	map.prepare_entry(v.entry_point)
	var farmer: VillageA.Civilian
	var cook: VillageA.Civilian
	for person in v.civilians:
		if person.job == VillageA.Job.FIELD_WORKER:
			farmer = person
		elif person.job == VillageA.Job.COOK:
			cook = person
	check(v.civilians.size()==28 and map.battle.counts.y==28,"two new civilians and population")
	check(farmer!=null and cook!=null,"distinct professions deployed")
	if farmer==null or cook==null:
		quit(1)
		return
	check(farmer.body.hp==1.0 and farmer.melee.power==1.0 and farmer.melee.interval==1.8,"farmer combat stats")
	check(cook.body.hp==1.0 and cook.melee.power==1.0 and not cook.melee.attack_enabled and VillageA.is_evacuating_job(cook.job),"cook evacuates")
	check(v.shelter_owners.size()==12,"additional shelter capacity")
	check(farmer.station.kind==Workstation.Kind.TILL_SOIL and cook.station.kind==Workstation.Kind.COOK,"independent workstations")
	check(is_equal_approx(farmer.station.period,3.2) and is_equal_approx(cook.station.period,5.6),"work cycle durations")
	var hearth := [VillageA.HEARTH_FOOT,VillageA.COOK_HEARTH_INDEX,VillageA.HEARTH_SIZE,false]
	var rect := VillageA.prop_rect(hearth)
	var polygon := v.scenery_footprint(hearth)
	var center := Vector2.ZERO
	for p in polygon:
		center+=p
	center/=polygon.size()
	check(v.scenery.has(hearth) and polygon.size()>=3 and map.battle.cover.outside_ruins(center,center,18.0)!=center,"hearth collision registered")
	check(map.battle.cover.firing_obstacle(center-Vector2(50,0),center+Vector2(50,0))>=0,"hearth blocks projectiles")
	check(map.battle.cover.outside_ruins(cook.home,cook.home,18.0).is_equal_approx(cook.home),"cook standing position clear")
	var field_clear := true
	for p in VillageA.FIELD_POSTS:
		field_clear=field_clear and VillageA.FIELD_PLOT.has_point(CivilianPose.soil_contact(p)) and map.battle.cover.outside_ruins(p,p,18.0).is_equal_approx(p)
	check(field_clear and map.battle.cover.clear_travel(VillageA.FIELD_POSTS[0],VillageA.FIELD_POSTS[1],18.0),"soil targets and walking path stay inside clear field")
	var atlas := CivilianPose.FARMCOOK.get_image()
	check(atlas.get_size()==Vector2i(3584,384),"two-row atlas with 256 by 192 cells")
	for y in 2:
		var valid:=true
		for x in 14:
			var region:=atlas.get_region(Rect2i(x*256,y*192,256,192))
			var bounds:=region.get_used_rect()
			valid=valid and bounds.size.y>=95 and bounds.position.x>0 and bounds.position.y>0 and bounds.end.x<256 and bounds.end.y<192
		check(valid,"complete frame bounds row "+str(y))
	var blade := atlas.get_pixelv(Vector2i(CivilianPose.SOIL_CONTACT_PIXEL.round())+Vector2i(9*256,0))
	check(blade.a>0.9 and blade.r>0.5 and absf(blade.r-blade.g)<0.12,"soil contact socket lies on visible metal blade")
	var held := true
	for i in 5:
		var g := CivilianPose.cook_socket(cook.home,i,false)
		var tip := CivilianPose.cook_socket(cook.home,i,true)
		var uv := (tip-rect.position)/rect.size
		var pixel: Vector2 = CivilianPose.COOK_GRIPS[CivilianPose.COOK_FRAMES[i]]
		var painted := atlas.get_pixelv(Vector2i(pixel.round())+Vector2i((6+i)*256,192))
		held=held and painted.a>0.9 and painted.r>0.5 and painted.r>painted.b and uv.x>0.35 and uv.x<0.65 and uv.y>0.18 and uv.y<0.36 and tip.y>g.y
	check(held,"every cook pose grips the spoon and places tip inside pot")
	var initial := farmer.home
	var moved := false
	var worked_while_moving := false
	var last_hit := 0
	for i in 1500:
		map.battle.clock+=1.0/60.0
		v.advance_preparation(1.0/60.0,v.entry_point)
		moved=moved or farmer.home!=initial
		if farmer.body.velocity.length_squared()>9.0:
			worked_while_moving=worked_while_moving or v.work_ready(farmer,farmer.body.position) or farmer.station.impact_count!=last_hit
		last_hit=farmer.station.impact_count
	check(farmer.station.impact_count>=5 and farmer.station.worked_ground.size()>=2 and moved,"four strikes then relocation and continued tilling")
	check(not worked_while_moving,"no hoe contact during travel")
	check(cook.station.active and cook.station.impact_count>=3 and cook.body.position==cook.home,"cook stirs in place")
	check(farmer.station.contact_point.is_equal_approx(CivilianPose.soil_contact(farmer.home)),"relocated contact remains tool-bound")
	check(map.battle.counts.y==28 and not v.alerted,"preparation cannot start combat")
	var n := farmer.station.impact_count
	var c := cook.station.impact_count
	map.begin_combat(v.entry_point)
	v.end_preparation()
	check(not farmer.station.active and not cook.station.active and not v.work_ready(farmer,farmer.home),"battle immediately ends both jobs")
	for i in 180:
		map.battle.clock+=1.0/60.0
		v.advance(v.entry_point,1.0/60.0)
	check(farmer.station.impact_count==n and cook.station.impact_count==c,"no work resumes in combat")
	check(v.scenery.has(hearth) and farmer.station.worked_ground.size()>=2,"objects and tilled soil persist")
	print("FARMCOOK FAILURES: ",failures)
	quit(1 if failures else 0)

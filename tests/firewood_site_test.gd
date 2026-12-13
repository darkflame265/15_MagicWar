extends SceneTree

var failures := 0
func check(ok: bool, label: String) -> void:
	if ok:
		print("PASS ",label)
	else:
		failures+=1
		printerr("FAIL ",label)
func _initialize() -> void:
	call_deferred("_run")
func _run() -> void:
	var village := VillageA.new()
	var map := BattleStage.new()
	map.battle = BattalionBattle.new()
	map.barriers = BarrierSystem.new()
	map.spells = BattleSpells.new()
	village.setup(map)
	map.prepare_entry(village.entry_point)
	# Use the actual packaged resources loaded by normal map setup.
	check(ResourceLoader.exists(VillageA.FIREWOOD_ART_PATH) and ResourceLoader.exists(VillageA.FIREWOOD_MASK_PATH),"production art and mask present")
	check(village.firewood_sites.size()==3,"normal map setup activates three real firewood stations")
	check(village.civilians.size()==28,"population unchanged")
	var count := village.scenery.size()
	check(count==30 and map.battle.cover.solid_footprints.size()==30,"three persistent collidable firewood props")
	check(village.install_firewood_sites(null,null)==0 and village.scenery.size()==count,"duplicate installation rejected")
	var wood: Array[Workstation] = []
	var reload_image := CivilianPose.FIREWOOD_RELOAD.get_image()
	for i in 4:
		var p := Vector2i(CivilianPose.FIREWOOD_GRIPS[i])+Vector2i(i*160,0)
		check(reload_image.get_pixelv(p).a>0.9,"reload socket lies on painted hand "+str(i))
	for person in village.civilians:
		if person.job!=VillageA.Job.CARPENTER:
			continue
		var station := person.station
		check(station!=null and station.kind==Workstation.Kind.CHOP_FIREWOOD and station.firewood_auto,"real carpenter assigned to repeating workstation")
		if station==null:
			continue
		wood.append(station)
		check(station.contact_point.is_equal_approx(CivilianPose.firewood_contact(person.home)),"axe edge aligned")
		check(map.battle.cover.outside_ruins(person.home,person.home,person.body.movement_clearance).is_equal_approx(person.home),"worker clearance")
		for item in village.scenery:
			if item[3] or item[1]!=VillageA.FIREWOOD_INDEX or item[0]!=station.position:
				continue
			var rect := VillageA.prop_rect(item)
			check((rect.position+VillageA.FIREWOOD_SIZE*VillageA.FIREWOOD_CONTACT_UV).is_equal_approx(station.contact_point),"actual log top at axe contact")
			check(village.firewood_pixels.get_pixel(128,59).a>0.95,"intact log contact opaque")
			var held := VillageA.firewood_cargo_rect(CivilianPose.firewood_grip(person.home,2),2)
			var placed := rect.position+Vector2(64.0/256,41.0/256)*rect.size
			check(held.position.distance_to(placed)<0.15,"carried log and placed log use same world position")
			var split := VillageA.firewood_cargo_rect(CivilianPose.firewood_grip(person.home,3),1)
			var taken := rect.position+Vector2(46.0/256,40.0/256)*rect.size
			check(split.position.distance_to(taken)<0.15,"split pickup matches on-stump art")
			var polygon := VillageA.prop_footprint(item)
			var center := Vector2.ZERO
			for vertex in polygon:
				center+=vertex
			center/=polygon.size()
			check(map.battle.cover.firing_obstacle(center-Vector2(40,0),center+Vector2(40,0))>=0,"stump blocks projectiles")
			check(not map.battle.cover.clear_travel(center-Vector2(40,0),center+Vector2(40,0),0.0),"stump blocks crossing")
	check(wood.size()==3,"all three axe workers have independent sites")
	if wood.size()!=3:
		quit(1)
		return
	var shed_worker := false
	var smiths := 0
	for person in village.civilians:
		if person.job==VillageA.Job.SMITH:
			smiths += 1
			check(person.station!=null and person.station.kind==Workstation.Kind.ANVIL,"every smith has an anvil")
		if person.job==VillageA.Job.CARPENTER and person.home.x>1650 and person.home.y<440:
			shed_worker = person.body.max_hp==1.0 and person.melee.power==1.0 and person.melee.attack_enabled
	check(smiths==2 and shed_worker,"former idle smith relocated by shed with carpenter stats")
	check(is_equal_approx(wood[0].firewood_start_delay,0.0) and is_equal_approx(wood[1].firewood_start_delay,1.8) and is_equal_approx(wood[2].firewood_start_delay,3.6),"three independently staggered starts")
	var states := {}
	var cargos := {}
	var strike_pose := true
	for i in 3601:
		map.battle.clock+=1.0/60.0
		village.advance_preparation(1.0/60.0,village.entry_point)
		for station in wood:
			states[station.firewood_surface]=true
			cargos[station.firewood_cargo]=true
			if station.effect_age(map.battle.clock)==0.0:
				strike_pose=strike_pose and station.frame(map.battle.clock)==2
	check(states.size()==3 and cargos.size()==3,"intact, split, empty and both carried states observed")
	check(strike_pose,"contact only on axe downstroke")
	for station in wood:
		check(station.impact_count>=10 and station.firewood_deposits>=9,"worker repeats chopping and reloading for sixty seconds")
	# Stop during an actual carried state; do not just stop while idle.
	var target := wood[0]
	for i in 360:
		if target.firewood_cargo!=0:
			break
		map.battle.clock+=1.0/60.0
		village.advance_preparation(1.0/60.0,village.entry_point)
	check(target.firewood_cargo!=0,"interruption occurs during loaded hand pose")
	var hits := target.impact_count
	var surface := target.firewood_surface
	map.begin_combat(village.entry_point)
	village.advance(village.entry_point,1.0/60.0)
	check(target.firewood_drop_at.is_finite() and target.firewood_drop_kind!=0,"held piece dropped on combat start")
	for station in wood:
		check(not station.active and station.firewood_cargo==0 and not station.take_sound(),"combat stops work and sound")
	for i in 360:
		map.battle.clock+=1.0/60.0
		village.advance(village.entry_point,1.0/60.0)
	check(target.impact_count==hits and target.firewood_surface==surface,"no work resumes in combat")
	check(village.scenery.size()==count,"work objects remain after combat")
	check(map.battle.cover.clear_travel(Vector2(205,550),Vector2(1790,550),18.0),"central combat lane stays clear")
	print("FIREWOOD SITE FAILURES: ",failures)
	quit(1 if failures else 0)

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
	check(village.firewood_sites.is_empty(),"missing production art leaves sites inactive")
	check(village.civilians.size()==28,"population unchanged")
	var count := village.scenery.size()
	# Test-only in-memory textures. Not production assets.
	var art := Image.create_empty(512,256,false,Image.FORMAT_RGBA8)
	art.fill_rect(Rect2i(72,50,112,180),Color.WHITE)
	art.fill_rect(Rect2i(328,80,112,150),Color.WHITE)
	var mask := Image.create_empty(256,256,false,Image.FORMAT_RGBA8)
	mask.fill_rect(Rect2i(83,194,90,35),Color.WHITE)
	var tex := ImageTexture.create_from_image(art)
	var m := ImageTexture.create_from_image(mask)
	check(village.install_firewood_sites(null,m)==0 and village.scenery.size()==count,"reject missing art")
	check(village.install_firewood_sites(m,m)==0 and village.scenery.size()==count,"reject wrong atlas dimensions")
	check(village.install_firewood_sites(tex,m)==2,"two carpenters assigned independently")
	check(village.scenery.size()==count+2 and village.firewood_sites.size()==2,"two persistent scenery props")
	check(village.install_firewood_sites(tex,m)==0,"duplicate installation rejected")
	var wood: Array[Workstation] = []
	for person in village.civilians:
		if person.job!=VillageA.Job.CARPENTER:
			continue
		var station := person.station
		check(station!=null and station.kind==Workstation.Kind.CHOP_FIREWOOD,"worker linked to chopping site")
		if station==null:
			continue
		wood.append(station)
		check(station.contact_point.is_equal_approx(CivilianPose.firewood_contact(person.home)),"axe socket aligned")
		check(map.battle.cover.outside_ruins(person.home,person.home,person.body.movement_clearance).is_equal_approx(person.home),"worker clearance preserved")
		for item in village.scenery:
			if item[3] or item[1]!=VillageA.FIREWOOD_INDEX or item[0]!=station.position:
				continue
			var point := VillageA.prop_rect(item).position+VillageA.FIREWOOD_SIZE*VillageA.FIREWOOD_CONTACT_UV
			check(point.is_equal_approx(station.contact_point),"log top matches axe strike")
			check(village.firewood_source(item).position.x==0,"intact atlas frame before impact")
			var polygon := VillageA.prop_footprint(item)
			var center := Vector2.ZERO
			for vertex in polygon:
				center+=vertex
			center/=polygon.size()
			check(map.battle.cover.firing_obstacle(center-Vector2(40,0),center+Vector2(40,0))>=0,"stump blocks projectiles")
			check(not map.battle.cover.clear_travel(center-Vector2(40,0),center+Vector2(40,0),0.0),"stump blocks crossing")
	for i in 480:
		map.battle.clock+=1.0/60.0
		village.advance_preparation(1.0/60.0,village.entry_point)
	for station in wood:
		check(station.impact_count==1 and station.log_split and station.frame(map.battle.clock)==0,"one chop then pause without fake reload")
		for item in village.scenery:
			if not item[3] and item[1]==VillageA.FIREWOOD_INDEX and item[0]==station.position:
				check(village.firewood_source(item).position.x==256,"split atlas frame selected")
	map.begin_combat(village.entry_point)
	village.advance(village.entry_point,1.0/60.0)
	for station in wood:
		check(not station.active and station.log_split and not station.take_sound(),"combat preserves split log and stops work")
	check(village.scenery.size()==count+2,"work objects remain after combat")
	check(map.battle.cover.clear_travel(Vector2(205,550),Vector2(1790,550),18.0),"central combat lane stays clear")
	print("FIREWOOD SITE FAILURES: ",failures)
	quit(1 if failures else 0)

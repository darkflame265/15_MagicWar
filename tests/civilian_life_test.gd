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

func fixture(v: VillageA) -> void:
	var map := BattleStage.new()
	map.battle=BattalionBattle.new()
	map.barriers=BarrierSystem.new()
	map.spells=BattleSpells.new()
	v.setup(map)
	map.prepare_entry(v.entry_point)

func _run() -> void:
	var village := VillageA.new()
	fixture(village)
	check(village.civilians.size()==28 and village.area.battle.counts.y==28,"twenty-eight village residents")
	check(village.daily_life.size()==4,"rest, trade, stock and well routines")
	var jobs := {}
	for person in village.civilians:
		if person.job in [VillageA.Job.ELDER,VillageA.Job.ELDER_WOMAN,VillageA.Job.SHOPPER,VillageA.Job.WATER_CARRIER]:
			jobs[person.job]=true
			check(VillageA.is_evacuating_job(person.job) and not person.melee.attack_enabled and person.melee.power==1.0 and person.body.hp==1.0,"new civilian has peaceful combat behavior")
			check(village.area.battle.cover.outside_ruins(person.home,person.home,18.0).is_equal_approx(person.home),"new civilian stands outside collision footprints")
	check(jobs.size()==4 and village.shelter_owners.size()==12,"four unique roles and twelve shelter slots")
	var rest := village.daily_life[0]
	var trade := village.daily_life[1]
	var stock := village.daily_life[2]
	var well := village.daily_life[3]
	for i in 420:
		village.area.battle.clock+=1.0/60.0
		village.advance_preparation(1.0/60.0,village.entry_point)
	check(rest.active and rest.pose(rest.participants[0])==6,"elder rests beside elder woman")
	check(rest.participants[0].position==rest.positions[0] and rest.participants[1].position==rest.positions[1],"rest participants stay stationary")
	check(rest.participants[0].attack_direction.dot(rest.participants[1].attack_direction)<-0.99,"elderly villagers face each other")
	check(trade.active and trade.cycle_count==0 and trade.conversation.active and trade.gesture_frame()==0,"merchant talks without simulated goods transfer")
	check(stock.active and stock.cycle_count==0 and stock.gesture_frame()==0,"merchant inspects counter without floating goods")
	check(well.active and well.cycle_count>=1 and well.bucket_point().is_finite(),"well bucket cycle completes")
	var atlas := CivilianPose.WELL_WORKER.get_image()
	var contact_ok := true
	var frames := {}
	var visible := false
	var hidden := false
	var aligned := true
	var last_time := well.started_at + 7.0
	for i in range(141):
		well.advance(last_time + i*0.05,true)
		var frame := well.well_frame()
		frames[frame]=true
		var hands := well.well_hand_points(well.positions[0])
		for h in 2:
			var pixel: Vector2 = CivilianPose.WELL_HANDS[frame][h]
			var actual := atlas.get_pixelv(Vector2i(pixel.round())+Vector2i(frame*192,0))
			contact_ok = contact_ok and actual.a>0.6 and hands[h].is_equal_approx(well.positions[0]+CivilianPose.BODY.position+pixel*0.25)
		aligned = aligned and is_equal_approx(well.bucket_point().x,well.pulley_point().x) and well.bucket_rope_end().y<=well.rim_point().y+0.001
		visible = visible or well.bucket_visible()
		hidden = hidden or not well.bucket_visible()
	check(contact_ok and frames.size()==3,"all well hand sockets land on visible painted hands using the same sprite transform")
	check(aligned and visible and hidden,"bucket stays vertically attached to pulley and hides below rim")
	check(SpriteSocket.world(Vector2(100,100),Vector2(144,96),CivilianPose.CELL,CivilianPose.BODY,Vector2.LEFT).is_equal_approx(Vector2(88,94)),"socket mirrors with sprite facing")
	var rear := VillageA.WELL_REAR.get_image()
	var front := VillageA.WELL_FRONT.get_image()
	var separated := true
	for y in range(256):
		for x in range(256):
			if rear.get_pixel(x,y).a>0.0 and front.get_pixel(x,y).a>0.0:
				separated = false
	check(separated and front.get_pixel(131,180).a>0.9 and front.get_pixel(131,150).a==0.0,"front wall masks submerged bucket without double opacity")
	check(CivilianPose.SHOPPER_BASKET.get_size()==Vector2(192,192),"shopper basket is part of the original held pose")
	# Interrupt the actual lowering phase, rather than an idle phase.
	well.advance(last_time+7.0+1.6,true)
	var bucket_before_stop := well.bucket_point()
	village.area.battle.clock=last_time+7.0+1.6
	check(village.area.battle.counts.y==28 and not village.alerted,"daily routines cannot start combat")
	village.area.begin_combat(village.entry_point)
	village.end_preparation()
	check(not rest.active and not trade.active and not stock.active and not well.active,"all daily routines stop immediately")
	check(rest.pose(rest.participants[0])==-1 and not trade.conversation.active,"sitting and conversation poses released")
	check(well.bucket_rest_point.is_equal_approx(bucket_before_stop) and well.bucket_point().is_equal_approx(bucket_before_stop) and trade.basket_dropped_at.is_finite(),"combat interruption preserves exact suspended bucket location and grounds basket")
	var dropped:=well.bucket_rest_point
	var count:=well.cycle_count
	for i in 180:
		village.area.battle.clock+=1.0/60.0
		village.advance(village.entry_point,1.0/60.0)
	check(well.bucket_rest_point==dropped and well.cycle_count==count and not rest.active,"combat does not restart routines or duplicate props")
	var entrance := VillageEntrance.new()
	fixture(entrance)
	check(entrance.daily_life.size()==1 and entrance.daily_life[0].kind==CivilianLife.Kind.STOCK and entrance.area.battle.counts.y==7,"entrance merchant stock without adding population")
	var chiefs := entrance.civilians.filter(func(c): return c.job == VillageA.Job.CHIEF)
	check(chiefs.size()==1 and entrance.civilians.size()==5,"one chief and four working residents")
	if chiefs.size()==1:
		var chief: VillageA.Civilian = chiefs[0]
		var planted := true
		var poses := {}
		for i in 1560:
			entrance.area.battle.clock+=1.0/60.0
			entrance.advance_preparation(1.0/60.0,entrance.entry_point)
			poses[CivilianPose.chief_frame(entrance.area.battle.clock)] = true
			planted = planted and chief.body.position==chief.home and chief.body.attack_direction==Vector2.LEFT and chief.body.velocity==Vector2.ZERO
		check(planted and poses.size()==4,"chief keeps footing facing the forest through all four poses")
	entrance.end_preparation()
	check(not entrance.daily_life[0].active and not entrance.conversation.active,"entrance cancels both merchant and archer activities")
	if chiefs.size()==1:
		entrance.area.combat_started=true
		entrance.advance(chiefs[0].home+Vector2.LEFT*50,1.0/60.0)
		check(chiefs[0].state!=VillageA.State.WORK,"chief releases idle pose when threatened")
	var forest:=ForestPath.new()
	var b:=BattalionBattle.new()
	b.setup_gate_room(ForestPath.FIELD,BarrierSystem.new(),BattleSpells.new())
	forest.deploy_travelers(b)
	var positions:=forest.travel_conversation.positions.duplicate()
	for i in 420:
		b.clock+=1.0/60.0
		forest.advance_preparation(b,1.0/60.0)
	check(forest.travel_conversation.active and forest.travelers[0].body.position==positions[0] and forest.travelers[3].body.position==positions[1],"forest merchant and guide stand and converse")
	check(forest.travelers[0].body.attack_direction.dot(forest.travelers[3].body.attack_direction)<-0.99,"forest pair faces each other")
	check(forest.tree_station.impact_count>0,"forest woodcutting unchanged")
	forest.travelers[3].body.stun_until=b.clock+2.0
	forest.advance_preparation(b,1.0/60.0)
	check(not forest.travel_conversation.active,"stunned conversation participant stops activity")
	var img:=CivilianPose.RESIDENTS.get_image()
	check(img.get_size()==Vector2i(1920,768),"new resident atlas size")
	for y in 4:
		var valid:=true
		for x in 10:
			var tile:=img.get_region(Rect2i(x*192,y*192,192,192))
			var bounds:=tile.get_used_rect()
			valid=valid and bounds.size.y>=100 and bounds.position.x>0 and bounds.position.y>0 and bounds.end.x<192 and bounds.end.y<192
		check(valid,"resident row has complete visible frames "+str(y))
	print("CIVILIAN LIFE FAILURES: ",failures)
	quit(1 if failures else 0)

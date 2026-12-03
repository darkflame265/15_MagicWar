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
	check(village.civilians.size()==26 and village.area.battle.counts.y==26,"twenty-six village residents")
	check(village.daily_life.size()==4,"rest, trade, stock and well routines")
	var jobs := {}
	for person in village.civilians:
		if person.job >= VillageA.Job.ELDER:
			jobs[person.job]=true
			check(VillageA.is_evacuating_job(person.job) and person.melee.power==0.0 and person.body.hp>0,"new civilian has peaceful combat behavior")
			check(village.area.battle.cover.outside_ruins(person.home,person.home,18.0).is_equal_approx(person.home),"new civilian stands outside collision footprints")
	check(jobs.size()==4 and village.shelter_owners.size()==10,"four unique roles and ten shelter slots")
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
	check(trade.active and trade.cycle_count>=1 and trade.conversation.active,"market trade completes visual exchange")
	check(stock.active and stock.cycle_count>=1,"merchant stock cycle completes")
	check(well.active and well.cycle_count>=1 and well.bucket_point().is_finite(),"well bucket cycle completes")
	check(village.area.battle.counts.y==26 and not village.alerted,"daily routines cannot start combat")
	village.area.begin_combat(village.entry_point)
	village.end_preparation()
	check(not rest.active and not trade.active and not stock.active and not well.active,"all daily routines stop immediately")
	check(rest.pose(rest.participants[0])==-1 and not trade.conversation.active,"sitting and conversation poses released")
	check(well.dropped_at.is_finite() and trade.basket_dropped_at.is_finite(),"bucket and basket stay on ground")
	var dropped:=well.dropped_at
	var count:=well.cycle_count
	for i in 180:
		village.area.battle.clock+=1.0/60.0
		village.advance(village.entry_point,1.0/60.0)
	check(well.dropped_at==dropped and well.cycle_count==count and not rest.active,"combat does not restart routines or duplicate props")
	var entrance := VillageEntrance.new()
	fixture(entrance)
	check(entrance.daily_life.size()==1 and entrance.daily_life[0].kind==CivilianLife.Kind.STOCK and entrance.area.battle.counts.y==8,"entrance merchant stock without adding population")
	entrance.end_preparation()
	check(not entrance.daily_life[0].active and not entrance.conversation.active,"entrance cancels both merchant and archer activities")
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

extends SceneTree

const VIEW:=Rect2(0,0,1280,720)
var failures:=0

func _initialize() -> void:
	run.call_deferred()

func check(ok:bool, label:String) -> void:
	if not ok:
		failures+=1
		push_error(label)

func run() -> void:
	var fx:=preload("res://battlefield/ground_response.gd").new()
	root.add_child(fx)
	var village:=VillageEntrance.new()
	var map:=BattleStage.new()
	map.battle=BattalionBattle.new()
	map.barriers=BarrierSystem.new()
	map.spells=BattleSpells.new()
	village.setup(map)
	map.prepare_entry(village.entry_point)
	fx.reset(false,village)
	var life:=fx._village_life
	var flock:=life.flock
	check(flock.feet.size()==7,"flock population")
	var origin:=flock.feet[0]
	for i in 120:fx.advance(0.033,Vector2.ZERO,Vector2.ZERO,false,VIEW)
	check(flock.feet[0]!=origin and not flock.hidden[0],"foraging")
	map.combat_started=true
	for i in 60:fx.advance(0.033,Vector2.ZERO,Vector2.ZERO,false,VIEW)
	check(flock.startled==[-INF,-INF,-INF],"distant combat leaves the yard quiet")
	var unit:=village.civilians[0].body
	unit.position=origin
	unit.velocity=Vector2.RIGHT*40
	for i in 5:fx.advance(0.033,Vector2.ZERO,Vector2.ZERO,false,VIEW)
	check(flock.frames[0]==4 and not is_finite(flock.startled[1]),"local family alarm")
	unit.velocity=Vector2.ZERO
	unit.position=Vector2.ZERO
	unit.previous=unit.position
	for i in 60:fx.advance(0.033,Vector2.ZERO,Vector2.ZERO,false,VIEW)
	check(flock.hidden==[true,false,false],"only nearby family sheltered")
	for i in 210:fx.advance(0.033,Vector2.ZERO,Vector2.ZERO,false,VIEW)
	check(not flock.hidden[0] and flock.feet[0].distance_to(origin)<40,"return during distant combat")
	fx.advance(0.033,origin,origin,true,VIEW)
	check(flock.frames[0]==4,"player dash alert")
	var guard:BattalionBattle.Soldier
	for squad in map.battle.squads:
		for soldier in squad.soldiers:
			if soldier.field_role!=BattalionBattle.Role.TRAVELER:guard=soldier
	check(guard!=null,"entrance guard fixture")
	if guard:
		guard.position=flock.feet[2]
		guard.hp=0
		for i in 6:fx.advance(0.033,Vector2.ZERO,Vector2.ZERO,false,VIEW)
		check(not is_finite(flock.startled[2]),"dead guard ignored")
		guard.hp=guard.max_hp
		for i in 6:fx.advance(0.033,Vector2.ZERO,Vector2.ZERO,false,VIEW)
		check(is_finite(flock.startled[2]),"guard scares rooster")
		guard.team=0
		guard.position=flock.feet[1]
		for i in 6:fx.advance(0.033,Vector2.ZERO,Vector2.ZERO,false,VIEW)
		check(is_finite(flock.startled[1]),"allied soldier scares second hen")
	map.cleared=true
	var effects:=CombatEffects.new()
	effects.terrain_contact.connect(life.impact)
	for prop in life.props:
		if prop[2] not in [VillageEntrance.HAYBALE_INDEX,VillageEntrance.ROADSIDE_STALL_INDEX,VillageEntrance.COTTAGE]:continue
		fx.advance(0.12,Vector2.ZERO,Vector2.ZERO,false,VIEW)
		var before:=fx._motes.size()
		effects.emit_terrain_impact(prop[1][0],Vector2.RIGHT,life.clock)
		check(fx._motes.size()>before,"visible impact %d"%prop[2])
	check(life.wind.materials[1].get_shader_parameter("struck_at")>0,"cloth response")
	var town:=VillageA.new()
	var area:=BattleStage.new()
	area.battle=BattalionBattle.new()
	area.barriers=BarrierSystem.new()
	area.spells=BattleSpells.new()
	town.setup(area)
	area.prepare_entry(town.entry_point)
	fx.reset(false,town)
	check(town.wind.canopy(833)!=town.wind.canopy(1100),"independent stall response")
	check(life.market!=null and life.crops.visible and life.laundry.visible,"market dressing")
	for i in 300:
		area.battle.clock+=1.0/60
		town.advance_preparation(1.0/60,town.entry_point)
		fx.advance(1.0/60,town.entry_point,town.entry_point,false,VillageA.FIELD)
		if i%60==0:await process_frame
	check(life.market.drip_at<INF,"bucket lifting triggers droplets")
	check(not is_finite(life.market.flight) and not is_finite(life.market.cat_at),"quiet square")
	fx.advance(0.1,Vector2(950,590),Vector2(950,590),false,VillageA.FIELD)
	check(is_finite(life.market.flight) and not is_finite(life.market.cat_at),"pigeons scatter locally")
	fx.advance(0.1,Vector2(496,310),Vector2(496,310),false,VillageA.FIELD)
	check(is_finite(life.market.cat_at),"cat startles")
	for prop in life.props:
		if prop[3] or prop[2] not in [1,2,6]:continue
		fx.advance(0.12,Vector2.ZERO,Vector2.ZERO,false,VillageA.FIELD)
		var before:=fx._motes.size()
		effects.emit_terrain_impact(prop[1][0],Vector2.RIGHT,life.clock)
		check(fx._motes.size()>before,"market impact %d"%prop[2])
	fx.reset(false,village)
	check(life.market==null and not life.crops.visible and not life.laundry.visible,"clear town props")
	fx.reset(false,null)
	check(life.flock==null and not life.visible,"stage release")
	fx.free()
	print("VILLAGE_LIFE failures=",failures)
	quit(int(failures>0))

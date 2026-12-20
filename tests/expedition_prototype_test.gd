extends SceneTree
const LOC=DevelopmentMapMenu.Location
const NEW=[LOC.IMPERIAL_ROAD,LOC.ADVENTURER_GUILD,LOC.IMPERIAL_BRIDGE,LOC.EXPEDITION_CAMP,LOC.DUEL_PLAIN]
var failures:=0
var checks:=0
func _initialize()->void:run.call_deferred()
func check(ok:bool,label:String)->void:
	checks+=1
	if not ok:failures+=1;printerr("FAIL ",label)
func ticks(a:Node,n:int)->void:
	for i in n:a._physics_process(1.0/60.0)
func choose(a:Node,id:int)->void:
	a._open_development_maps()
	a._development_maps._select(id)
func walk_exit(a:Node)->bool:
	ticks(a,120)
	var zones:Array[Rect2]=a._stage_exit_regions()
	check(zones.size()==1,"one open exit")
	if zones.size()!=1:return false
	var point:Vector2=zones[0].get_center()
	check(a.battle.cover.clear_travel(point,point+Vector2(.1,0),14),"exit clearance")
	a.bodies[0]=point
	return a._advance_stage_exit(0.5)
func run()->void:
	var a=load("res://tests/engine6_scripted_input_arena.tscn").instantiate()
	root.add_child(a);a.set_process(false);a.set_physics_process(false)
	var menu:DevelopmentMapMenu=a._development_maps
	check(menu!=null and menu._buttons.size()==14 and DevelopmentMapMenu.CHOICE_LOCATIONS.size()==14,"all 14 menu entries")
	for id:int in NEW:
		choose(a,id)
		check(a._campaign_location()==id and a._practice and not a.unlocks.saves_enabled,"direct menu selection "+str(id))
		check(a._entry_map().cleared and a.battle.counts.y==0 and not a._engine6_wants_map(),"empty prototype cleared without combat")
		check(a.battle.cover.clear_travel(a.bodies[0],a.village.exit_point,14),"walkable central route")
		if id==LOC.IMPERIAL_ROAD:
			var obstacles=a._entry_map().background_obstacles
			check(obstacles.floor!=null and obstacles.floor.get_size()==Vector2(2600,1440),"dressed imperial road art loaded")
			var layout:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://art/environment/imperial_road/road_obstacles.json"))
			var part_count:int=layout["parts"].size()
			var counts:Dictionary={}
			for part in layout.parts:counts[part.name]=counts.get(part.name,0)+1
			check(part_count==82 and counts.get("road_mantlet")==3 and counts.get("cheval_de_frise")==4 and counts.get("road_barricade")==1,"two temporary defense lines with shields and timber barriers")
			check(counts.get("road_elm")==18 and counts.get("road_fir")==13 and counts.get("road_thicket")==23,"mixed roadside woodland")
			for retired in ["woodland_oak","logistics_wood","guard_post","stone_wall","palisade"]:
				check(not counts.has(retired),"retired road scenery: "+retired)
			check(obstacles.reveal.parts.size()==part_count and a.battle.cover.solid_footprints.size()==part_count and a.village.blocks.is_empty(),"matching road artwork and collision footprints, no placeholder geometry")
			check(a.battle.cover.clear_travel(Vector2(230,720),Vector2(2370,720),225),"450px main formation corridor")
			check(a.battle.cover.clear_travel(Vector2(230,630),Vector2(2470,630),14) and a.battle.cover.clear_travel(Vector2(230,850),Vector2(2470,850),14),"both sides of central lane remain open")
			for part in obstacles.reveal.parts:
				var footprint:=Rect2(part.polygon[0],Vector2.ZERO)
				for vertex in part.polygon:footprint=footprint.expand(vertex)
				var center:=footprint.get_center()
				check(not a.battle.cover.clear_travel(Vector2(center.x,footprint.position.y-40),Vector2(center.x,footprint.end.y+40),14),"prop physically blocks crossing")
				obstacles.advance(part.polygon[0],0.1)
				check(part.reveal>0.99,"shared proximity reveal")
			obstacles.reset_reveal()
		var balance:int=a._souls.balance
		ticks(a,120)
		check(a._souls.balance==balance and not a.run_exchange.visible and not a._engine6_failed,"no prototype rewards")
	# Use real boss terminal dispatcher; forced HP is not a combat test.
	choose(a,LOC.LORD_DUEL)
	a._begin_entry_combat()
	for i in 600:
		if is_instance_valid(a._engine6):break
		ticks(a,1)
	check(is_instance_valid(a._engine6),"boss owner")
	if not is_instance_valid(a._engine6):a.free();quit(1);return
	a.field_boss.hp=0.0;ticks(a,1)
	check(a._entry_map().cleared,"boss clear")
	if a.run_exchange.visible:a._close_run_exchange()
	var souls:int=a._souls.balance
	var allies:int=a.battle.counts.x
	for id:int in NEW:
		check(walk_exit(a),"forward transition "+str(id))
		check(a._campaign_location()==id and a._entry_map().cleared and a.battle.counts.y==0,"correct destination")
		check(a._souls.balance==souls and a.battle.counts.x==allies,"carry army and souls, no rewards")
		check(not a._engine6_failed,"no combat fallback")
	ticks(a,120)
	check(a._stage_exit_regions(true).is_empty(),"plain is current endpoint")
	choose(a,LOC.REAPER_CORRIDOR)
	check(a._reaper_corridor!=null and a._practice and not a.unlocks.saves_enabled and not a._reaper_opening.active,"direct isolated tutorial corridor")
	a._restart_from_keyboard()
	check(a._reaper_corridor!=null and a._practice and not a.unlocks.saves_enabled,"tutorial practice retry stays isolated")
	var corridor=a._reaper_corridor
	corridor.apply_hit(corridor.seal.hp,a.barriers.clock,a.barriers)
	a.bodies[0]=corridor.PORTAL
	a.old_player=a.bodies[0]
	for i in 120:
		if a._reaper_corridor==null:break
		a._advance_reaper_corridor(1.0/60.0,Vector2.ZERO,false,Vector2.ZERO)
	check(a.forest_start and a._practice and not a.unlocks.saves_enabled,"tutorial exit enters isolated forest")
	a.free();print("EXPEDITION_PROTOTYPE checks=",checks," failures=",failures);quit(int(failures>0))

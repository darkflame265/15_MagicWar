extends SceneTree
var a
func _initialize():run.call_deferred()
func probe(edges: PackedVector2Array,enabled: bool) -> Dictionary:
	var h:=IndependentBattleHost.new()
	var ally:=Vector2(486.66,383.0008)
	var enemy:=Vector2(486.66,410)
	var ids:=PackedInt64Array([1,2])
	var points:=PackedVector2Array([ally,enemy])
	var meta:=PackedFloat64Array([0,BattalionBattle.Role.SKELETON,0,0,1,100,14,100,1,1,1,BattalionBattle.Role.TRAVELER,1,0,0,100,14,100,1,1])
	if not h.setup(ids,points,PackedVector2Array([Vector2.DOWN,Vector2.UP]),meta,Rect2(0,0,1920,1080),false,false,true,true):
		printerr("FAIL setup")
		return {}
	if not h.configure_terrain(edges if enabled else PackedVector2Array(),true,true,true):
		printerr("FAIL terrain")
		return {}
	h.campaign_player_init(Vector2(110,520),100,14)
	h.campaign_sync()
	# Same native ExternalHit command as the authored civilian melee adapter.
	# A diagnostic injected hit, not a natural scripted civilian windup.
	var accepted:=h.campaign_external_hit(2,1,1.5,ally,Vector2.UP)
	var enemy_hits:=0
	var ally_hits:=0
	for i in 180:
		h.request_tick()
		h.campaign_sync()
		for ev in h.campaign_events():
			if ev[0]==1 and ev[2]==1:ally_hits+=1
			if ev[0]==1 and ev[2]==2:enemy_hits+=1
	var body:=h.campaign_unit(1)
	var ms:=h.campaign_melee_state(1)
	var result={"terrain":enabled,"input_accepted":accepted,"ally_hp":body[4],"ally_damage_events":ally_hits,"ally_moved":ally.distance_to(body[1]),"target":ms[0],"civilian_hp":h.campaign_unit(2)[4],"civilian_damage_events":enemy_hits}
	h.shutdown()
	return result
func run():
	a=load("res://battlefield/arena.tscn").instantiate()
	root.add_child(a)
	a.set_process(false)
	a.set_physics_process(false)
	a._start_development_map(DevelopmentMapMenu.Location.VILLAGE_A)
	if not a.village is VillageA or a.village is VillageEntrance:
		printerr("FAIL wrong diagnostic map")
		a.free()
		quit(1)
		return
	var edges:=PackedVector2Array()
	for wall in a.battle.cover.ruins:edges.append_array(wall.points)
	var stuck:=probe(edges,true)
	var control:=probe(edges,false)
	var clear: bool=a.battle.cover.clear_travel(Vector2(486.66,383.0008),Vector2(486.66,410),14)
	print("CIVILIAN_HIT_PROBE ",JSON.stringify({"script_clear":clear,"actual_geometry":stuck,"no_terrain_control":control}))
	a.free()
	await process_frame
	quit()

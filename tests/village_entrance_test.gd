extends SceneTree

var failures := 0
var arena

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, label: String) -> void:
	if ok:
		print("PASS ",label)
	else:
		failures += 1
		printerr("FAIL ",label)

func press(key: int) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = key
	event.pressed = true
	arena._input(event)

func eliminate() -> void:
	for squad in arena.battle.squads:
		if squad.team != 1:
			continue
		squad.count = 0
		for unit in squad.soldiers:
			unit.hp = 0.0
	arena.battle.counts.y = 0

func raise_all() -> void:
	arena._handle_resurrection_input(true,arena.bodies[0])
	arena.battle.clock += SkeletonInfantry.RISE_TIME + 0.1
	arena.battle._finish_resurrections()

func roster() -> Vector2i:
	var count := Vector2i.ZERO
	for squad in arena.battle.squads:
		if squad.team != 0:
			continue
		for unit in squad.soldiers:
			if unit.hp > 0 and unit.undead:
				if squad.role == BattalionBattle.Role.SKELETON:
					count.x += 1
				elif squad.role == BattalionBattle.Role.RANGED:
					count.y += 1
	return count

func _run() -> void:
	arena = load("res://battlefield/arena.tscn").instantiate()
	root.add_child(arena)
	await process_frame
	arena.set_physics_process(false)
	arena._reset_forest()
	arena.bodies[0] = VillageA.FOREST_GATE
	press(KEY_G)
	check(arena.forest_start,"forest exit locked before resurrection")
	eliminate()
	raise_all()
	press(KEY_G)
	check(arena._village_active and arena.village is VillageEntrance and not arena.forest_start,"actual forest G gate enters village entrance")
	var entrance: VillageEntrance = arena.village
	check(arena.battle.field == Rect2(0,0,1280,720) and arena.battle.counts == Vector2i(5,9),"compact map with five allies and nine opponents")
	check(entrance.civilians.size()==8 and entrance.archer.field_role==BattalionBattle.Role.RANGED,"eight civilians plus exactly one royal archer")
	var professions := {}
	var soldiers := 0
	var spawn_clear := true
	for person in entrance.civilians:
		professions[person.job] = int(professions.get(person.job,0))+1
		spawn_clear = spawn_clear and arena.battle.cover.outside_ruins(person.body.position,person.body.position,person.body.movement_clearance).is_equal_approx(person.body.position)
	for squad in arena.battle.squads:
		if squad.team==1 and squad.role!=BattalionBattle.Role.TRAVELER:
			soldiers += squad.count
	check(professions.get(VillageA.Job.GATEKEEPER)==1 and professions.get(VillageA.Job.STONEMASON)==2 and professions.get(VillageA.Job.STABLEHAND)==2 and professions.get(VillageA.Job.SHEPHERD)==1 and soldiers==1,"new profession counts and only one soldier")
	check(spawn_clear and arena.battle.cover.outside_ruins(entrance.archer.position,entrance.archer.position,entrance.archer.movement_clearance).is_equal_approx(entrance.archer.position),"all new spawns outside terrain")
	var appearance_rows: Array[int] = []
	for person in entrance.civilians:
		if person.job in [VillageA.Job.STONEMASON, VillageA.Job.STABLEHAND]:
			var style := int(person.job)-int(VillageA.Job.GATEKEEPER)
			appearance_rows.append(CivilianPose.entrance_profession_row(style,person.appearance_variant))
			check(CivilianPose.entrance_texture(style)==CivilianPose.ENTRANCE_PROFESSIONS,"new profession uses dedicated art")
	appearance_rows.sort()
	check(appearance_rows == [0,1,2,3],"four independently assigned profession appearances")
	check(CivilianPose.entrance_texture(0)==CivilianPose.ENTRANCE_ATLAS and CivilianPose.entrance_texture(3)==CivilianPose.ENTRANCE_ATLAS,"other entrance professions retain existing art")
	var new_art := CivilianPose.ENTRANCE_PROFESSIONS.get_image()
	check(new_art.get_size()==Vector2i(2880,768),"new profession atlas 15 by 4 cells")
	var frames_valid := true
	for y in 4:
		for x in 15:
			var tile := new_art.get_region(Rect2i(x*192,y*192,192,192))
			var bounds := tile.get_used_rect()
			frames_valid = frames_valid and bounds.size.x>20 and bounds.size.y>80 and bounds.position.x>0 and bounds.position.y>0 and bounds.end.x<192 and bounds.end.y<192
	check(frames_valid,"all new profession frames have complete silhouettes and transparent margins")
	for y in [0,2]:
		check(new_art.get_region(Rect2i(0,y*192,192,192)).get_data()!=new_art.get_region(Rect2i(0,(y+1)*192,192,192)).get_data(),"same profession has different original art per NPC")
	var cover: FormationCover = arena.battle.cover
	check(cover.firing_obstacle(Vector2(420,190),Vector2(640,190))>=0 and cover.firing_obstacle(Vector2(420,380),Vector2(640,380))<0,"wooden wall blocks fire; entrance passage is open")
	check(not cover.route_to(Vector2(420,190),PackedVector2Array([Vector2(640,190)]),18.0,entrance.map_field).is_empty(),"navigation detours through open entrance")
	var size: Vector2 = arena.get_viewport_rect().size
	check(arena.camera.position.is_equal_approx(entrance.map_field.get_center()) and is_equal_approx(arena.camera.zoom.x,minf(size.x/1280.0,size.y/720.0)),"compact camera matches forest")
	var hp: float = arena.player_hp
	var start: Vector2 = entrance.archer.position
	for i in 180:
		arena._physics_process(1.0/60.0)
	check(arena._entry_preparing() and arena.battle.counts==Vector2i(5,9) and arena.player_hp==hp and arena.bullets.count==0,"preparation prevents all enemy attacks")
	check(entrance.archer.position.distance_to(start)>1.0,"archer patrols during preparation")
	arena.bodies[0]=entrance.exit_point
	press(KEY_G)
	check(arena.village==entrance,"entrance exit locked while enemies remain")
	arena.bodies[0]=Vector2(405,378)
	arena.player_hp=1000.0
	arena.player_target.max_hp=1000.0
	var fired := false
	for i in 480:
		arena._physics_process(1.0/60.0)
		if entrance.archer.shot_flash_until>arena.battle.clock:
			fired=true
			break
	check(not arena._entry_preparing() and entrance.alerted,"leaving preparation alerts entrance defenders")
	check(fired,"royal archer fires through existing ranged AI")
	eliminate()
	arena.bodies[0]=entrance.exit_point
	press(KEY_G)
	check(arena.village==entrance and entrance.can_raise(),"clear still requires E resurrection")
	raise_all()
	check(roster()==Vector2i(13,1) and arena.battle.counts==Vector2i(14,0),"eight civilians and one undead archer raised exactly once")
	raise_all()
	check(roster()==Vector2i(13,1),"repeated resurrection cannot duplicate recruits")
	arena.bodies[0]=entrance.entry_point
	press(KEY_G)
	check(arena.village==entrance,"entry cannot return to forest")
	arena.bodies[0]=entrance.exit_point
	press(KEY_G)
	check(arena.village is VillageA and not arena.village is VillageEntrance and arena.battle.counts==Vector2i(14,20) and roster()==Vector2i(13,1),"entrance to Village A preserves both unit roles")
	check(arena._entry_preparing() and arena.bullets.count==0,"Village A has fresh preparation and no old projectiles")
	eliminate()
	raise_all()
	check(roster()==Vector2i(33,1) and arena.battle.counts.x==34,"Village A adds twenty weak skeletons without changing archer")
	arena.bodies[0]=VillageA.EXIT_GATE
	press(KEY_G)
	check(not arena._village_active and arena.battle.counts.x==34 and roster()==Vector2i(33,1),"forward battlefield receives all thirty-four allies")
	arena._reset_forest()
	check(arena.village==null and arena.battle.counts==Vector2i(0,5),"new run resets entrance progression")
	print("VILLAGE ENTRANCE FAILURES: ",failures)
	quit(1 if failures else 0)

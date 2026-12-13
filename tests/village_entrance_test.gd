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
	arena._entry_map().combat_started = true
	arena._auto_civilian_victory()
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

func check_worker(v: VillageA, person: VillageA.Civilian, contact_offset: Vector2) -> void:
	var unit := person.body
	check(person.work_target.is_finite() and person.work_target.is_equal_approx(person.home+contact_offset)
		and v.area.battle.cover.outside_ruins(person.home,person.home,unit.movement_clearance).is_equal_approx(person.home),
		"work contact aligned at a clear standing position")
	check(v.work_ready(person,person.home) and not v.work_ready(person,person.home+Vector2(8,0)),
		"work animation only at the assigned station")
	var old_velocity := unit.velocity
	unit.velocity = Vector2(20,0)
	check(not v.work_ready(person,person.home),"walking suppresses work animation")
	unit.velocity = old_velocity
	var old_state := person.state
	person.state = VillageA.State.STARTLED
	check(not v.work_ready(person,person.home),"alert interrupts work animation")
	person.state = old_state
	var old_stun := unit.stun_until
	unit.stun_until = v.area.battle.clock+1.0
	check(not v.work_ready(person,person.home),"stun interrupts work animation")
	unit.stun_until = old_stun

func _run() -> void:
	arena = load("res://battlefield/arena.tscn").instantiate()
	root.add_child(arena)
	await process_frame
	arena.set_physics_process(false)
	arena.unlocks.saves_enabled = false
	# This suite deliberately manipulates script-owned soldier HP and fire
	# timers. Native authority is covered independently by the Engine 6
	# recruitment route test, not by writing into dormant mirror records.
	arena._engine6_selected = false
	arena._reset_forest()
	arena.bodies[0] = VillageA.FOREST_GATE
	arena._advance_stage_exit(0.26)
	check(arena.forest_start,"forest exit locked before resurrection")
	eliminate()
	raise_all()
	arena._advance_stage_exit(0.26)
	check(arena._village_active and arena.village is VillageEntrance and not arena.forest_start,"forest floor zone enters village entrance")
	var entrance: VillageEntrance = arena.village
	check(arena.battle.field == Rect2(0,0,1280,720) and arena.battle.counts == Vector2i(5,8),"compact map with five allies and eight opponents")
	check(entrance.civilians.size()==6 and entrance.archers.size()==2 and entrance.archers[0].field_role==BattalionBattle.Role.RANGED and entrance.archers[1].field_role==BattalionBattle.Role.RANGED,"six civilians plus exactly two royal archers")
	var stalls := entrance.scenery.filter(func(item: Array) -> bool: return item[1] == VillageEntrance.ROADSIDE_STALL_INDEX)
	check(stalls.size() == 1, "one entrance roadside stall")
	if stalls.size() == 1:
		var stall: Array = stalls[0]
		var footprint := entrance.scenery_footprint(stall)
		var foot := VillageEntrance.ROADSIDE_STALL_FOOT
		var cover: FormationCover = arena.battle.cover
		check(Geometry2D.is_point_in_polygon(foot - Vector2(0, 4), footprint)
			and not Geometry2D.is_point_in_polygon(foot - Vector2(0, 45), footprint),
			"roadside stall blocks the base, leaving the canopy outside its footprint")
		check(cover.firing_obstacle(foot + Vector2(0, 30), foot - Vector2(0, 25)) >= 0,
			"the grounded stall intercepts shots")
		var seller := entrance.civilians[-1]
		check(seller.life.kind == CivilianLife.Kind.STOCK and seller.life.anchor == foot
			and cover.outside_ruins(seller.home, seller.home, 18.0).is_equal_approx(seller.home),
			"merchant stands clear beside the new stall")
		check(cover.clear_travel(Vector2(1015, 370), entrance.exit_point, 18.0),
			"road stays open from the stall to the exit")
	var stables := entrance.scenery.filter(func(item: Array) -> bool: return item[1] == VillageEntrance.STABLE_INDEX)
	check(stables.size()==1,"one new stable on entrance map")
	if stables.size()==1:
		var stable: Array = stables[0]
		var polygon := entrance.scenery_footprint(stable)
		var foot := VillageEntrance.STABLE_FOOT
		var cover: FormationCover = arena.battle.cover
		check(polygon.size()>=3 and Geometry2D.is_point_in_polygon(foot-Vector2(0,30),polygon),"stable ground footprint registered")
		check(not Geometry2D.is_point_in_polygon(foot-Vector2(0,90),polygon),"roof is not a ground obstacle")
		check(not cover.clear_travel(foot-Vector2(0,80),foot+Vector2(0,35),0.0) and cover.firing_obstacle(foot-Vector2(0,80),foot+Vector2(0,35))>=0,"stable blocks crossing and shots")
		check(cover.clear_travel(Vector2(635,350),Vector2(1160,350),18.0),"central road remains open")
		check(cover.clear_travel(Vector2(805,610),Vector2(805,565),18.0),"lower shelter remains accessible")
		var fades := false
		for y in range(430,510,3):
			for x in range(690,830,3):
				var point := Vector2(x,y)
				if entrance.prop_occludes(stable,point) and cover.outside_ruins(point,point,18.0).is_equal_approx(point):
					fades = is_equal_approx(entrance.desired_prop_alpha(stable,PackedVector2Array([point])),0.38)
					if fades:
						break
			if fades:
				break
		check(fades,"stable uses existing unified alpha on roof occlusion")
	var replacement_count := 0
	for item in entrance.scenery:
		if not VillageEntrance.ENTRANCE_REPLACEMENTS.has(item[1]):
			continue
		replacement_count += 1
		var polygon := entrance.scenery_footprint(item)
		check(polygon.size()>=3,"replacement has independent collision footprint")
		var center := Vector2.ZERO
		for vertex in polygon:
			center += vertex
		center /= polygon.size()
		check(Geometry2D.is_point_in_polygon(center,polygon) and arena.battle.cover.firing_obstacle(center-Vector2(100,0),center+Vector2(100,0))>=0,"replacement blocks shots at ground base")
		check(not arena.battle.cover.clear_travel(center-Vector2(100,0),center+Vector2(100,0),0.0),"replacement blocks movement at ground base")
	check(replacement_count==3,"one new house and two different hay props replace old entrance sprites")
	check(VillageA.HAY_PILE.get_size()==Vector2(384,160) and VillageA.HAY_BUNDLE.get_size()==Vector2(192,108),"higher resolution straw work and cargo textures")
	var entry_cover: FormationCover = arena.battle.cover
	check(entry_cover.clear_travel(Vector2(460, 350), Vector2(609, 350), 18.0),
		"main opening remains walkable at the existing width")
	check(entry_cover.firing_obstacle(Vector2(480, 220), Vector2(594, 220)) >= 0
		and entry_cover.firing_obstacle(Vector2(480, 590), Vector2(594, 590)) >= 0,
		"both stretches of new palisade still block shots")
	var cottages := entrance.scenery.filter(func(item: Array) -> bool: return item[1] == VillageEntrance.COTTAGE)
	check(cottages.size() == 1, "entrance uses a distinct cottage")
	if cottages.size() == 1:
		var cottage: Array = cottages[0]
		var footprint := entrance.scenery_footprint(cottage)
		check(Geometry2D.is_point_in_polygon(Vector2(810, 242), footprint)
			and not Geometry2D.is_point_in_polygon(Vector2(810, 159), footprint),
			"cottage footprint covers the foundation and allows walking behind the roof")
	var professions := {}
	var soldiers := 0
	var spawn_clear := true
	for person in entrance.civilians:
		professions[person.job] = int(professions.get(person.job,0))+1
		spawn_clear = spawn_clear and arena.battle.cover.outside_ruins(person.body.position,person.body.position,person.body.movement_clearance).is_equal_approx(person.body.position)
	for squad in arena.battle.squads:
		if squad.team==1 and squad.role!=BattalionBattle.Role.TRAVELER:
			soldiers += squad.count
	check(professions.get(VillageA.Job.GATEKEEPER)==1 and professions.get(VillageA.Job.STONEMASON,0)==0 and professions.get(VillageA.Job.STABLEHAND)==2 and professions.get(VillageA.Job.SHEPHERD)==1 and soldiers==2,"new profession counts and only two soldiers")
	for unit in entrance.archers:
		spawn_clear = spawn_clear and arena.battle.cover.outside_ruins(unit.position,unit.position,unit.movement_clearance).is_equal_approx(unit.position)
	check(spawn_clear,"all new spawns outside terrain")
	check(entrance.archers[0].position.distance_to(entrance.archers[1].position)>=55.0 and entrance.archers[0].position.distance_to(entrance.archers[1].position)<=65.0,"conversation spacing")
	check(entrance.conversation.active,"conversation starts on entry")
	var appearance_rows: Array[int] = []
	for person in entrance.civilians:
		if person.job in [VillageA.Job.STONEMASON, VillageA.Job.STABLEHAND]:
			var style := int(person.job)-int(VillageA.Job.GATEKEEPER)
			appearance_rows.append(CivilianPose.entrance_profession_row(style,person.appearance_variant))
			check(CivilianPose.entrance_texture(style)==CivilianPose.ENTRANCE_PROFESSIONS,"new profession uses dedicated art")
	appearance_rows.sort()
	check(appearance_rows == [2,3],"two independently assigned stablehand appearances")
	for person in entrance.civilians:
		if person.job == VillageA.Job.STABLEHAND:
			check_worker(entrance,person,CivilianPose.STRAW_CONTACT)
			check(person.melee.power == 1.0 and not person.melee.attack_enabled,"stablehand retains noncombatant behavior")
	var work_image := CivilianPose.PROFESSION_WORK.get_image()
	check(work_image.get_size()==Vector2i(1024,768),"dedicated workstation atlas has sixteen 256 by 192 cells")
	for y in 4:
		var valid := true
		var previous := PackedByteArray()
		for x in 4:
			var tile := work_image.get_region(Rect2i(x*256,y*192,256,192))
			var bounds := tile.get_used_rect()
			valid = valid and bounds.size.y>80 and bounds.position.x>0 and bounds.position.y>0 and bounds.end.x<256 and bounds.end.y<192 and tile.get_data()!=previous
			previous = tile.get_data()
		check(valid,"four distinct complete work frames for row "+str(y))
	check(CivilianPose.STABLEHAND_B_TRAVEL.get_size()==Vector2(1152,192) and VillageEntrance.STRAW_GROUND.get_size()==Vector2(192,80),"consistent pitchfork walk frames and persistent straw art")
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
	var start := entrance.conversation.positions.duplicate()
	for i in 180:
		arena._physics_process(1.0/60.0)
	check(arena._entry_preparing() and arena.battle.counts==Vector2i(5,8) and arena.player_hp==hp and arena.bullets.count==0,"preparation prevents all enemy attacks")
	var stationary := true
	for i in 2:
		var unit := entrance.archers[i]
		stationary = stationary and unit.position==start[i] and unit.previous==start[i] and unit.velocity==Vector2.ZERO
		check(unit.ranged_facing.dot(unit.position.direction_to(entrance.archers[1-i].position))>0.99,"archer faces partner")
	check(stationary and entrance.conversation.active,"conversation holds both positions indefinitely")
	arena.bodies[0] += Vector2(20,0)
	for i in 60:
		arena._physics_process(1.0/60.0)
	check(entrance.conversation.active and entrance.archers[0].position==start[0] and entrance.archers[1].position==start[1],"player movement inside preparation does not interrupt conversation")
	arena.bodies[0]=entrance.exit_point
	arena._advance_stage_exit(0.26)
	check(arena.village==entrance,"entrance exit locked while enemies remain")
	arena.bodies[0]=Vector2(405,378)
	arena.player_hp=1000.0
	arena.player_target.max_hp=1000.0
	var fired := [false,false]
	for i in 480:
		arena._physics_process(1.0/60.0)
		for j in 2:
			fired[j] = fired[j] or entrance.archers[j].shot_flash_until>arena.battle.clock
		if fired[0] and fired[1]:
			break
	check(not arena._entry_preparing() and entrance.alerted and not entrance.conversation.active and not arena.battle._prologue,"leaving preparation releases both archers to combat")
	check(fired[0] and fired[1],"both royal archers fire through existing ranged AI")
	eliminate()
	arena.bodies[0]=entrance.exit_point
	arena._advance_stage_exit(0.26)
	check(arena.village==entrance and entrance.can_raise(),"exit remains closed before victory settlement")
	raise_all()
	check(roster()==Vector2i(11,2),"entrance recruits every defeated enemy")
	raise_all()
	check(roster()==Vector2i(11,2),"repeated resurrection cannot duplicate recruits")
	arena.bodies[0]=entrance.entry_point
	arena._advance_stage_exit(0.26)
	check(arena.village==entrance,"entry cannot return to forest")
	arena.bodies[0]=entrance.exit_point
	arena._advance_stage_exit(0.26)
	check(arena.village is VillageA and not arena.village is VillageEntrance and arena.battle.counts==Vector2i(13,28) and roster()==Vector2i(11,2),"entrance to Village A preserves both unit roles")
	check(arena._entry_preparing() and arena.bullets.count==0,"Village A has fresh preparation and no old projectiles")
	var smiths := 0
	var custom_rows: Array[int] = []
	var anvil_count := 0
	for item in arena.village.scenery:
		if not item[3] and item[1]==2:
			anvil_count += 1
	for person in arena.village.civilians:
		if person.job != VillageA.Job.SMITH:
			continue
		smiths += 1
		if person.appearance_variant <= 0:
			continue
		custom_rows.append(CivilianPose.entrance_profession_row(1,person.appearance_variant-1))
		check_worker(arena.village,person,CivilianPose.SMITH_CONTACTS[person.appearance_variant-1])
		var meets_anvil := false
		for item in arena.village.scenery:
			if item[3] or item[1]!=2:
				continue
			var rect := VillageA.prop_rect(item)
			if not rect.has_point(person.work_target):
				continue
			var uv: Vector2 = (person.work_target-rect.position)/rect.size
			meets_anvil = meets_anvil or (uv.x>0.12 and uv.x<0.25 and uv.y>0.32 and uv.y<0.48
				and arena.village.prop_pixels.get_pixelv(Vector2i(512,0)+Vector2i(uv*256.0)).a>0.5)
		check(meets_anvil,"hammer impact is on visible anvil top")
	custom_rows.sort()
	check(smiths==2 and custom_rows==[0,1] and anvil_count==2,"both former masons are distinct smiths at separate anvils")
	# Real deployment must complete before victory/recruitment is legal.
	arena._begin_entry_combat()
	for i in 720:
		if arena.village.area.deployment.pending()==0:
			break
		arena._physics_process(1.0/60.0)
	check(arena.village.area.deployment.pending()==0,"Village A carried roster deploys before recruitment")
	eliminate()
	raise_all()
	check(roster()==Vector2i(39,2),"Village A recruits all 28 civilians")
	arena.bodies[0]=VillageA.EXIT_GATE
	arena._advance_stage_exit(0.26)
	check(arena.village is LordGate and arena.battle.counts == Vector2i(41, 9) and roster() == Vector2i(39, 2),
		"Village A sends the whole legion to the lord's gate")
	var gate := arena.village as LordGate
	if gate != null:
		_test_lord_gate(gate)
	arena._reset_forest()
	check(arena.village==null and arena.battle.counts==Vector2i(0,5),"new run resets entrance progression")
	# Exercise the same conversation on a fresh entrance, with an actual attack
	# instead of crossing the safe-zone boundary.
	eliminate()
	raise_all()
	arena.bodies[0]=VillageA.FOREST_GATE
	arena._advance_stage_exit(0.26)
	var second: VillageEntrance = arena.village
	check(second.conversation.active and second.conversation != entrance.conversation,"new entrance has a fresh conversation")
	var sample := PreparationConversation.new()
	sample.begin(second.archers,arena.battle.clock)
	var unit := second.archers[0]
	var old_stun := unit.stun_until
	unit.stun_until = arena.battle.clock+1.0
	sample.advance(arena.battle.clock,true)
	check(not sample.active and is_finite(sample.ended_at),"stunned participant ends conversation")
	unit.stun_until=old_stun
	sample.advance(arena.battle.clock+2.0,true)
	check(not sample.active,"conversation never resumes implicitly")
	sample.begin(second.archers,arena.battle.clock)
	var old_hp := unit.hp
	unit.hp=0.0
	sample.advance(arena.battle.clock,true)
	check(not sample.active,"dead participant ends conversation")
	unit.hp=old_hp
	arena.weapons.selected=BattleWeapons.Weapon.LASER
	arena.barriers.mana[0]=0.0
	arena.fire_at=arena.barriers.clock-0.1
	arena._advance_battle_weapons(1.0/60.0,true,unit.position,null,0.0,true)
	check(second.conversation.active and arena._entry_preparing(),"failed attack leaves conversation intact")
	arena.barriers.mana[0]=30.0
	arena.fire_at=arena.barriers.clock-0.1
	arena._advance_battle_weapons(1.0/60.0,true,unit.position,null,0.0,true)
	check(not second.conversation.active and arena._combat_active() and not arena.battle._prologue,"successful attack immediately ends conversation inside safe zone")
	arena._physics_process(1.0/60.0)
	check(not second.conversation.active,"combat never restarts conversation")
	print("VILLAGE ENTRANCE FAILURES: ",failures)
	quit(1 if failures else 0)

func _test_lord_gate(gate: LordGate) -> void:
	var role_counts := {}
	var archer_rows: Array[int] = []
	var role := BattalionBattle.Role
	for squad in gate.area.battle.squads:
		if squad.team == 1:
			role_counts[squad.role] = int(role_counts.get(squad.role, 0)) + squad.count
			if squad.role == role.RANGED:
				archer_rows.append(squad.count)
	check(role_counts == {role.SHIELD: 8, role.RANGED: 6},
		"gate has eight shields and six archers")
	check(archer_rows == [3, 3], "gate archers deploy in two rows of three")
	check(arena._entry_preparing() and arena.bodies[0] == LordGate.APPROACH_START, "gate starts in preparation on the west side")
	var battle := gate.area.battle
	battle.collect_bodies(arena.bodies[0])
	var is_soldier := func(target: CombatTarget) -> bool: return target is BattalionBattle.Soldier
	check(gate.pending_deployment() == 41 and not battle.living_targets(0).any(is_soldier) and battle.collision_positions.size() == 15,
		"waiting allies have no live targets or collision bodies during preparation")
	var far := LordGate.GATE_EXIT
	var near := far - Vector2(180, 0)
	var cover := gate.area.battle.cover
	var guard_post: Array = gate.scenery.filter(func(item): return item[1] == LordGate.Prop.GUARD_POST)[0]
	var supplies: Array = gate.scenery.filter(func(item): return item[1] == LordGate.Prop.SUPPLIES)[0]
	check(guard_post[1] == LordGate.Prop.GUARD_POST and gate.scenery_footprint(guard_post).size() >= 3
		and not cover.clear_travel(Vector2(1030, 286), Vector2(1190, 286), 18.0),
		"guard post blocks travel at its foundation")
	check(supplies[1] == LordGate.Prop.SUPPLIES and gate.scenery_footprint(supplies).is_empty()
		and cover.clear_travel(Vector2(1170, 322), Vector2(1230, 322), 18.0)
		and cover.firing_obstacle(Vector2(1170, 322), Vector2(1230, 322)) < 0,
		"decorative supplies do not block bodies or projectiles")
	var top: Array = gate.scenery.filter(func(item): return item[1] == LordGate.Prop.UPPER_WALL)[0]
	var bottom: Array = gate.scenery.filter(func(item): return item[1] == LordGate.Prop.LOWER_WALL)[0]
	var behind_upper := LordGate.GATEHOUSE_ORIGIN + Vector2(231, 563)
	var behind_lower := LordGate.GATEHOUSE_ORIGIN + Vector2(291, 883)
	check(gate.prop_occludes(top, behind_upper) and not gate.prop_occludes(bottom, behind_upper)
		and gate.prop_occludes(bottom, behind_lower) and not gate.prop_occludes(top, behind_lower),
		"actor overlap identifies the upper and lower tower independently")
	check(gate.scenery_footprint(top) in cover.solid_footprints and gate.scenery_footprint(bottom) in cover.solid_footprints,
		"tower outlines reuse the registered collision polygons")
	var low_wall: Array = gate.scenery.filter(func(item): return item[1] == LordGate.Prop.LOW_WALL)[0]
	var legs_behind_wall := Vector2(724, 294)
	var wall_pixels: Image = gate.scenery_pixels[LordGate.Prop.LOW_WALL]
	check(gate.prop_occludes(low_wall, legs_behind_wall)
		and is_equal_approx(gate.desired_prop_alpha(low_wall, PackedVector2Array([legs_behind_wall])),
			VillageA.OCCLUSION.OCCLUDED_ALPHA)
		and not VillageA.OCCLUSION.occludes(legs_behind_wall, low_wall[0].y, VillageA.prop_rect(low_wall),
			wall_pixels, Rect2i(Vector2i.ZERO, wall_pixels.get_size()))
		and not gate.prop_occludes(low_wall, Vector2(724, 344)),
		"low wall reacts to obscured legs behind it without fading for a unit in front")
	check(cover.clear_travel(Vector2(610, 480), near, 18.0)
		and cover.clear_travel(Vector2(610, 367), Vector2(1250, 367), 18.0)
		and cover.clear_travel(Vector2(610, 610), Vector2(1250, 610), 18.0)
		and cover.firing_obstacle(Vector2(610, 480), near) < 0,
		"new scenery leaves the center and both side routes open")
	check(not cover.clear_travel(near, far, 18.0) and cover.firing_obstacle(near, far) >= 0,
		"the closed gate blocks bodies and projectiles")
	check(gate.closed_gate.points == gate.door_hinges and gate.door_leaves.all(func(leaf): return not leaf.profiles.is_empty()),
		"both visible leaf hinges share the actual shut gate segment")
	check(not arena._try_blink(far), "blink cannot skip the closed gate")
	arena.bodies[0] = near
	arena.player_velocity = Vector2.ZERO
	for i in 160:
		arena._move_player(Vector2.RIGHT, 1.0 / 120.0, gate.map_field)
	check(arena.bodies[0].x < gate.door_hinges[1].x, "walking east cannot cross the closed gate")
	arena.bodies[0] = far
	arena._advance_stage_exit(0.26)
	check(arena.village == gate, "interior stays locked while guards are alive")
	# Leave the exit zone before the combat fixture. Standing inside it
	# during the opening correctly auto-transitions once victory is ready.
	arena.bodies[0] = near
	arena.old_player = near
	arena._check_entry_boundary()
	check(arena._combat_active() and arena._resurrection_available(), "gate combat uses normal legion resurrection")
	for i in 18:
		arena._physics_process(1.0 / 120.0)
	check(gate.pending_deployment() == 41, "the rifts open before the first troops arrive")
	for i in 240:
		if gate.pending_deployment() == 0:
			break
		arena._physics_process(1.0 / 120.0)
	check(gate.pending_deployment() == 0 and battle.living_targets(0).filter(is_soldier).size() == 41,
		"all 41 troops become active and targetable through both rifts")
	var existing_ally := gate.area.battle.squads.filter(func(squad): return squad.team == 0)[0] as BattalionBattle.Squad
	var casualty := existing_ally.soldiers[0]
	casualty.take_damage(casualty.hp, gate.area.battle.clock)
	existing_ally.count -= 1
	gate.area.battle.counts.x -= 1
	eliminate()
	arena.bullets.clear()
	arena._physics_process(1.0 / 120.0)
	check(gate.pending_deployment() == 0, "all troops arrived before victory")
	for i in 120:
		if gate.area.cleared:
			break
		arena._physics_process(1.0 / 120.0)
	check(gate.area.cleared and not gate.ready_to_leave(), "victory starts opening the physical gate")
	check(gate.pending_deployment() == 0, "the full deployment completes before victory gathering")
	var expected := {role.SKELETON: 39,role.RANGED: 8,role.SHIELD: 8}
	check(gate.area.victory_recruits == 14 and arena.battle.counts == Vector2i(55, 0)
		and _undead_roster(gate.area.battle) == expected and is_equal_approx(casualty.hp, casualty.max_hp),
		"victory restores fallen allies and recruits fourteen defenders")
	gate.area.recruit_fallen_enemies(arena.bodies[0])
	check(arena.battle.counts == Vector2i(55, 0), "defenders can only be recruited once")
	for i in 140:
		arena._physics_process(1.0 / 120.0)
	check(gate.ready_to_leave() and cover.clear_travel(near, far, GiantSkeleton.MOVEMENT_CLEARANCE)
		and cover.firing_obstacle(near, far) < 0, "opened gateway clears both movement and projectile blockers")
	check(not cover.clear_travel(Vector2(1334, 302), Vector2(1474, 302), 18.0)
		and not cover.clear_travel(Vector2(1334, 901), Vector2(1474, 901), 18.0),
		"stone wings still block movement when the gate opens")
	check(not gate.area.battle._victory_routes.is_empty(), "the gate opens while the legion is still gathering")
	check(_undead_roster(gate.area.battle).get(role.MAGE,0) == 0, "gate provides no captured mage")
	arena.bodies[0] = near
	arena._advance_stage_exit(0.26)
	check(arena.village == gate and not gate.can_enter_interior(near),
		"after opening the gate, the player must cross the arch before entering")
	arena.player_velocity = Vector2.ZERO
	for i in 65:
		arena._move_player(Vector2.RIGHT, 1.0 / 120.0, gate.map_field)
	check(gate.can_enter_interior(arena.bodies[0]), "walking east across the visible arch reaches the courtyard interaction")
	arena._advance_stage_exit(0.26)
	var inner := arena.village as LordGate
	check(inner != null and inner.inside and arena.bodies[0] == LordGate.INTERIOR_START
		and arena.battle.counts == Vector2i(55, 12) and _undead_roster(arena.battle) == expected,
		"interior landing receives every surviving unit with the same roles")
	if inner == null or not inner.inside:
		return
	var courtyard_cover := inner.area.battle.cover
	check(arena._entry_preparing() and not inner.area.cleared and inner.pending_deployment() == 55,
		"courtyard starts with its own guards and the carried legion ready to deploy")
	check(courtyard_cover.clear_travel(LordGate.INTERIOR_START, Vector2(1050, 360), GiantSkeleton.MOVEMENT_CLEARANCE)
		and courtyard_cover.firing_obstacle(LordGate.INTERIOR_START, Vector2(1050, 360)) < 0,
		"the courtyard center stays wide open")
	check(not courtyard_cover.clear_travel(Vector2(600, 210), Vector2(600, 60), 18.0)
		and courtyard_cover.firing_obstacle(Vector2(1050, 360), Vector2(1260, 360)) >= 0,
		"the training yard wall and the keep block passage or fire at the painted foundations")
	check(inner.scenery.size() == 2 and inner.scenery.all(func(item: Array) -> bool:
		return inner.scenery_footprint(item) in courtyard_cover.solid_footprints),
		"the two low walls use the shared collision and cover masks")
	arena._begin_entry_combat()
	check(arena._combat_active(), "courtyard defenders engage through the normal combat flow")
	for i in 360:
		if inner.pending_deployment() == 0:
			break
		arena._physics_process(1.0 / 120.0)
	check(inner.pending_deployment() == 0, "courtyard rifts deploy the whole legion clear of the west wall")
	eliminate()
	arena._physics_process(1.0 / 120.0)
	check(inner.area.cleared and inner.closed_gate == null and not inner.ready_to_leave(),
		"winning the courtyard ends combat without running the exterior gate opening")
	var courtyard_battle := inner.area.battle
	check(inner.area.victory_recruits == 12 and courtyard_battle.counts == Vector2i(67, 0)
		and _undead_roster(courtyard_battle) == {role.SKELETON:39,role.RANGED:14,role.SHIELD:11,role.MAGE:2,role.CLERIC:1},
		"courtyard victory recruits all 12 guards with original roles")
	inner.area.recruit_fallen_enemies(arena.bodies[0])
	check(courtyard_battle.counts == Vector2i(67, 0), "courtyard guards can only be recruited once")
	courtyard_battle.advance_victory(SkeletonInfantry.RISE_TIME + 0.1)
	var test_squad_start := courtyard_battle.squads.size()
	courtyard_battle._add_squad(0, role.CLERIC, Vector2(660,360), Vector2.ZERO, 1, true)
	courtyard_battle._add_squad(0, role.SHIELD, Vector2(760,360), Vector2.ZERO, 2, true)
	var healers := courtyard_battle.squads.slice(test_squad_start).filter(func(squad): return squad.team == 0 and squad.role == role.CLERIC)
	if healers.size() != 1:
		return
	var healer_squad := healers[0] as BattalionBattle.Squad
	var healer := healer_squad.soldiers[0]
	var guards := courtyard_battle.squads.slice(test_squad_start).filter(func(squad): return squad.team == 0 and squad.role == role.SHIELD)[0] as BattalionBattle.Squad
	var nearby := guards.soldiers[0]
	var farther := guards.soldiers[1]
	nearby.position = Vector2(760, 360)
	farther.position = Vector2(810, 360)
	healer.position = Vector2(660, 360)
	nearby.hp *= 0.5
	var wounded_hp := nearby.hp
	courtyard_battle.clerics.advance_member(courtyard_battle, healer_squad, healer)
	check(healer.active and healer.undead and healer.max_hp == BattalionBattle.unit_max_health(role.CLERIC,0,true)
		and healer.heal_patient == null and nearby.hp == wounded_hp,
		"the raised cleric is undead and never starts a healing beam")
	for guard in [nearby, farther]:
		guard.take_damage(guard.hp, courtyard_battle.clock)
		guards.count -= 1
		courtyard_battle.counts.x -= 1
	courtyard_battle.clock += SkeletonInfantry.FALL_TIME + 0.05
	courtyard_battle.individual.advance(courtyard_battle, healer_squad, healer, 1.0 / 120.0, inner.area.bullets)
	check(healer.grave_target == nearby and healer.grave_cast_at < INF,
		"the recruited grave priest locks onto the closest mature grave")
	var retreat := healer.position + Vector2.LEFT * 60.0
	check(courtyard_battle.grave_priests.advance_member(courtyard_battle, healer, retreat, true) == retreat
		and healer.grave_target == null and healer.grave_ready == 0.0, "a threat interrupts resurrection and releases the grave without a cooldown")
	courtyard_battle.clock += GravePriest.PLAN_INTERVAL
	courtyard_battle.individual.advance(courtyard_battle, healer_squad, healer, 1.0 / 120.0, inner.area.bullets)
	courtyard_battle._add_squad(0, role.CLERIC, Vector2(682, 405), Vector2.ZERO, 1, true)
	var other := courtyard_battle.squads[-1].soldiers[0]
	courtyard_battle.grave_priests.advance_member(courtyard_battle, other, other.position, false)
	check(other.grave_target == farther, "two priests reserve different graves")
	courtyard_battle.clock += GravePriest.WINDUP + 0.01
	courtyard_battle.individual.advance(courtyard_battle, healer_squad, healer, 1.0 / 120.0, inner.area.bullets)
	check(nearby.hp == nearby.max_hp and not nearby.active and farther.hp == 0.0
		and is_equal_approx(healer.grave_ready, courtyard_battle.clock + GravePriest.COOLDOWN),
		"one cast revives one original unit at full health and starts the personal cooldown")
	check(courtyard_battle.resurrect(farther, farther.position) and other.grave_target == null
		and other.grave_cast_at == INF and other.grave_ready == 0.0,
		"another resurrection releases the reservation without charging the second priest")
	courtyard_battle.advance_victory(SkeletonInfantry.RISE_TIME + 0.01)
	check(nearby.active and nearby.field_role == role.SHIELD, "the revived guard re-enters as the same class")
	# A separate empty room tests full-field search and the actual individual AI movement.
	var revive_test := BattalionBattle.new()
	revive_test.setup_gate_room(Rect2(0, 0, 1600, 960), BarrierSystem.new(), null)
	revive_test._add_squad(0, role.CLERIC, Vector2(180, 480), Vector2.ZERO, 1, true)
	revive_test._add_squad(0, role.SHIELD, Vector2(1100, 480), Vector2.ZERO, 1, true)
	var distant_priest := revive_test.squads[0].soldiers[0]
	var distant_grave := revive_test.squads[1].soldiers[0]
	distant_grave.take_damage(distant_grave.hp, revive_test.clock)
	revive_test.squads[1].count = 0
	revive_test.counts.x -= 1
	revive_test.clock += SkeletonInfantry.FALL_TIME + 0.05
	var initial_gap := distant_priest.position.distance_to(distant_grave.position)
	var approach := revive_test.grave_priests.advance_member(revive_test, distant_priest, distant_priest.position, false)
	check(GravePriest.CAST_RANGE == ClericAi.HEAL_RANGE and initial_gap > 440.0
		and distant_priest.grave_target == distant_grave and approach.distance_to(distant_grave.position) < initial_gap,
		"grave priests search the entire field and approach beyond the old 440 range")
	check(distant_priest.grave_approach_until >= revive_test.clock + 5.0,
		"long approaches have a distance-scaled timeout")
	# The existing steering system follows the selected post; test the range boundary
	# independently of collision/physics timing.
	distant_priest.position = distant_grave.position + Vector2.LEFT * 390.0
	revive_test.grave_priests.advance_member(revive_test, distant_priest, distant_priest.position, false)
	check(distant_priest.grave_cast_at < INF, "resurrection starts at the normal cleric heal range")
	revive_test.clock += GravePriest.WINDUP + 0.01
	revive_test.grave_priests.advance_member(revive_test, distant_priest, distant_priest.position, false)
	check(distant_grave.hp == distant_grave.max_hp and distant_priest.grave_ready > revive_test.clock,
		"long-range resurrection restores the original unit")
	check(inner.ready_to_leave(), "cleared courtyard unlocks the hall after resurrection")
	# Remove only the artificial test squads; keep actual recruited clerics.
	for squad in courtyard_battle.squads.slice(test_squad_start):
		courtyard_battle.counts.x -= squad.count
		squad.count = 0
		for unit in squad.soldiers:
			unit.hp = 0.0
			unit.active = false
	var carried: int = courtyard_battle.counts.x
	arena.bodies[0] = inner.exit_point
	arena._leave_village()
	var hall := arena.village as LordGate
	check(hall != null and hall.hall and hall.map_field == LordGate.HALL_FIELD and arena.battle.counts == Vector2i(carried, 15),
		"courtyard transitions into the hall with its carried army and fifteen defenders")
	if hall == null or not hall.hall:
		return
	check(not hall.ready_to_leave() and hall.pending_deployment() == carried, "hall uses its own preparation and cannot backtrack")
	var defenders := {}
	for squad in hall.area.battle.squads:
		if squad.team == 1:
			defenders[squad.role] = int(defenders.get(squad.role, 0)) + squad.count
	check(defenders == {role.KNIGHT: 1, role.SHIELD: 4, role.RANGED: 6, role.MAGE: 2, role.CLERIC: 2},
		"hall preserves all fifteen defenders and their five classes")
	check(hall.scenery.is_empty() and hall.contact_shadows.is_empty() and hall.scenery_pixels.is_empty(),
		"hall has no independent obstacle props or contact shadows")
	check(hall.area.battle.cover.solid_footprints.size() == LordGate.HALL_FOUNDATIONS.size(),
		"hall retains only perimeter collision footprints")
	for squad in hall.area.battle.squads:
		if squad.team != 1:
			continue
		check(squad.home.x >= 1200.0 and squad.home.x <= 1470.0,
			"hall defenders start at the right end")
		for unit in squad.soldiers:
			check(LordGate.HALL_FIELD.grow(-unit.movement_clearance).has_point(unit.position),
				"hall defender formation remains within map bounds")

func _undead_roster(battle: BattalionBattle) -> Dictionary:
	var roles := {}
	for squad in battle.squads:
		if squad.team != 0:
			continue
		for unit in squad.soldiers:
			if unit.undead and unit.hp > 0.0:
				roles[unit.field_role] = int(roles.get(unit.field_role, 0)) + 1
	return roles

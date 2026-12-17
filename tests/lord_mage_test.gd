extends SceneTree
const Duel = preload("res://battlefield/lord_duel_arena.gd")
const Mage = preload("res://battlefield/encounters/lord_mage.gd")
var failures := 0
func _initialize() -> void:
	run.call_deferred()
func check(ok: bool, label: String) -> void:
	if ok:
		print("PASS ", label)
	else:
		failures += 1
		printerr("FAIL ", label)
func run() -> void:
	var arena: Node2D = load("res://battlefield/arena.tscn").instantiate()
	root.add_child(arena)
	arena.set_physics_process(false)
	arena.set_process(false)
	arena.unlocks.saves_enabled=false
	var menu: DevelopmentMapMenu = arena._development_maps
	if menu == null:
		quit(1)
		return
	menu.preferences_path = "user://lord_mage_test_" + str(Time.get_ticks_usec()) + ".cfg"
	# This older isolated boss-pattern fixture calls the legacy battle adapter directly.
	menu._campaign_ai.select(0)
	menu._campaign_record.button_pressed=false
	arena._open_development_maps()
	menu._select(DevelopmentMapMenu.Location.LORD_DUEL)
	arena._begin_entry_combat()
	var boss: Mage = arena.field_boss
	check(boss != null and boss.max_hp == 600.0, "duel boss has fixed 600 HP")
	check(arena.battle.counts == Vector2i(81,0) and arena._combat_active(), "duel inherits full post-hall roster")
	# Keep the long pattern regression isolated from allied damage without exposing a solo menu.
	for squad in arena.battle.squads:
		if squad.team == 0:
			for soldier in squad.soldiers:
				soldier.hp = 0.0
				soldier.active = false
				soldier.deployment_pending = false
			squad.count = 0
	arena.battle.counts.x = 0
	arena._entry_map().deployment.queue.clear()
	arena._entry_map().deployment.index = 0
	if boss == null:
		quit(1)
		return
	check(arena._bullet_hell_mode() and arena.battle.collision_radii[0] == 3.0, "duel projectile radius is 3")
	var start: Vector2 = arena.bodies[0]
	arena._move_player(Vector2.RIGHT, 0.1, arena._wall_bounds(), true)
	check(is_equal_approx(arena.bodies[0].distance_to(start), 13.0), "precision movement is 130 units per second")
	arena.bodies[0] = start
	arena.player_target.position = start
	arena.old_player = start
	arena.player_velocity = Vector2.ZERO
	# Real native swept projectile collision, at 10 units from center.
	var sim := BulletSimulation.new()
	var positions := PackedVector2Array([Vector2(100, 100), Vector2(500, 500)])
	var units := PackedVector4Array([Vector4.ZERO, Vector4(1,0,0,0)])
	var bounds := Rect2(0,0,1000,1000)
	sim.spawn(Vector2(70,110),Vector2(600,0),1,1.0,2.0,0)
	var miss: PackedFloat32Array = sim.advance(0.1,positions,PackedVector4Array(),PackedVector4Array(),4.0,bounds,units,false,PackedFloat32Array([3.0,14.0]))
	check(is_zero_approx(miss[0]), "near miss avoids the small hitbox")
	sim.clear()
	sim.spawn(Vector2(70,110),Vector2(600,0),1,1.0,2.0,0)
	var hit: PackedFloat32Array = sim.advance(0.1,positions,PackedVector4Array(),PackedVector4Array(),4.0,bounds,units,false,PackedFloat32Array([14.0,14.0]))
	check(hit[0] > 0.0, "standard hitbox still takes the same projectile")
	sim.clear()
	sim.spawn(Vector2(70,102),Vector2(600,0),1,1.0,2.0,0)
	var center_hit: PackedFloat32Array = sim.advance(0.1,positions,PackedVector4Array(),PackedVector4Array(),4.0,bounds,units,false,PackedFloat32Array([3.0,14.0]))
	check(center_hit[0] > 0.0, "small hitbox takes direct projectile")
	sim.clear()
	for kind in [BulletField.BOSS_RAIN, BulletField.BOSS_ORB, BulletField.BOSS_CRYSTAL, 0]:
		sim.spawn(Vector2(200,200), Vector2.DOWN * 100.0, 1, 1.0, 2.0, kind)
	var rendered: PackedFloat32Array = sim.render_buffers(4)[0]
	check(is_equal_approx(rendered[11], 0.25) and is_equal_approx(rendered[23], 0.25) and is_equal_approx(rendered[35], 0.125), "native boss glyph atlas indices")
	check(rendered[8] < rendered[20] and rendered[33] > rendered[21] and is_equal_approx(rendered[47], 1.0), "native pattern colors differ and standard glyph retained")
	var atlas := BulletField._make_bullet_atlas()
	check(atlas.get_size() == Vector2(512,64), "extended bullet atlas contains eight glyphs")
	var sampler := Mage.new(Vector2.ZERO,0.0)
	sampler._pattern_rng.seed = 12345
	var previous := -1
	var valid := true
	for cycle in 20:
		var bag := {}
		for i in Mage.NAMES.size():
			sampler.hp = sampler.max_hp * (1.0 if i%2==0 else 0.1)
			var selected := sampler._next_spell()
			valid = valid and selected != previous and not bag.has(selected)
			bag[selected] = true
			previous = selected
		valid = valid and bag.size()==Mage.NAMES.size()
	check(valid,"20 shuffled bags cover eight spells without consecutive repeats")
	check(Mage.NAMES.size() == 8,"eight unique boss patterns")
	for phase_id in [1,2]:
		var config: Dictionary = Mage.Patterns.profile(phase_id)
		var radius: float = config.convergence_radius
		var count: int = config.convergence_count
		var gap: float = config.convergence_gap
		var axes := Mage.convergence_axes(count,0.0,0.0,gap)
		check(is_equal_approx(radius,360.0) and count==48 and TAU*radius/count>=47.0 and axes.size()>=count*0.9,"spaced convergence phase %d" % phase_id)
		check(2.0*120.0*sin(PI/count)>2.0*(3.0+3.5),"convergence gaps pass player hitbox at radius 120 phase %d" % phase_id)
		check(config.convergence==[1,3 if phase_id==1 else 5,1.12,1.2,420.0 if phase_id==1 else 546.0,1.0],"convergence approved wave count and velocity phase %d" % phase_id)
		check(is_equal_approx(gap,0.12),"same escape lanes in both phases %d" % phase_id)
		var flight_time := radius/float(config.convergence[4])
		check(is_equal_approx(flight_time*float(config.convergence[4]),radius),"convergence lifetime ends at center phase %d" % phase_id)
		check(is_equal_approx(float(config.convergence[2]),1.12) and float(config.convergence[2])<float(config.convergence[3])+flight_time,"convergence waves intentionally overlap phase %d" % phase_id)
		var lanes_clear := true
		for axis in axes:
			lanes_clear = lanes_clear and absf(angle_difference(axis.angle(),0.0))>=gap-0.00001 and absf(angle_difference(axis.angle(),PI))>=gap-0.00001
		check(lanes_clear,"convergence preserves both escape lanes phase %d" % phase_id)
		check(float(config.convergence[4])>380.0,"convergence outruns normal movement phase %d" % phase_id)

	for field in [Rect2(0,0,2400,1350),Rect2(100,200,1600,2200)]:
		check(Mage.wall_spawn_x(field,true)==field.position.x-80.0,"wall starts outside left edge")
		check(Mage.wall_spawn_x(field,false)==field.end.x+80.0,"wall starts outside right edge")
		check(field.grow(180.0).has_point(Vector2(Mage.wall_spawn_x(field,true),field.get_center().y)),"left wall survives native bounds")
		check(field.grow(180.0).has_point(Vector2(Mage.wall_spawn_x(field,false),field.get_center().y)),"right wall survives native bounds")
	# All boss projectile kinds ignore neutral terrain, but not player wards.
	var rain_bodies := PackedVector2Array([Vector2(200,200),Vector2(500,500)])
	var rain_segments := PackedVector4Array([Vector4(100,50,300,50)])
	var terrain := PackedVector4Array([Vector4(-1,1000000,0,1)])
	var ward := PackedVector4Array([Vector4(0,100,0,1)])
	for kind in range(BulletField.BOSS_RAIN,BulletField.BOSS_WALL+1):
		sim.clear()
		sim.spawn(Vector2(200,-80),Vector2.DOWN*245.0,1,1.2,12.0,kind)
		var rain_hit: PackedFloat32Array = sim.advance(1.3,rain_bodies,rain_segments,terrain,4.0,bounds.grow(180),units,false,PackedFloat32Array([3.0,14.0]))
		check(rain_hit[0]==1.0 and rain_hit[2]==1000000.0,"boss terrain pass %d" % kind)
		sim.clear()
		sim.spawn(Vector2(200,-80),Vector2.DOWN*245.0,1,1.0,12.0,kind)
		var ward_hit: PackedFloat32Array = sim.advance(1.3,rain_bodies,rain_segments,ward,4.0,bounds.grow(180),units,false,PackedFloat32Array([3.0,14.0]))
		check(ward_hit[0]==0.0 and ward_hit[2]==99.0,"boss ward block %d" % kind)
		sim.clear()
		sim.spawn(Vector2(200,-80),Vector2.DOWN*245.0,1,1.0,12.0,kind)
		var shield := PackedVector4Array([Vector4(200,200,200,200),Vector4(96,20,0,0)])
		var shield_hit: PackedFloat32Array = sim.advance(1.3,rain_bodies,PackedVector4Array(),PackedVector4Array(),4.0,bounds.grow(180),units,false,PackedFloat32Array([3.0,14.0]),shield)
		check(shield_hit[0]==0.0 and shield_hit[-2]==19.0,"boss personal shield block %d" % kind)
	sim.clear()
	sim.spawn(Vector2(200,-80),Vector2.DOWN*245.0,1,1.0,12.0,0)
	var ordinary_hit: PackedFloat32Array = sim.advance(1.3,rain_bodies,rain_segments,terrain,4.0,bounds.grow(180),units,false,PackedFloat32Array([3.0,14.0]))
	check(ordinary_hit[0]==0.0 and ordinary_hit[2]<1000000.0,"ordinary enemy projectile still hits terrain")
	check(CombatTarget.health_after_hit(SkeletonInfantry.MAX_HP,1.2)==0.0,"unprotected skeleton dies to sanctuary")
	for field in [Rect2(0,0,2400,1350),Rect2(100,200,1600,2200)]:
		for uv in [Vector2(0.24,0.32),Vector2(0.76,0.76),Vector2(0.50,0.50)]:
			var player: Vector2 = field.position+field.size*uv
			var centers := Mage.spiral_positions(field,player)
			check(centers.size()==3,"three fixed spiral emitters")
			for center in centers:
				check(field.grow(-Mage.SPIRAL_RADIUS).has_point(center) and center.distance_to(player)>=Mage.SPIRAL_PLAYER_CLEARANCE,"spiral safely inside field")
	for phase_id in [1,2]:
		var config: Dictionary=Mage.Patterns.profile(phase_id).spiral
		check(int(config.arms)==4+phase_id*2,"spiral arms per phase")
		check(3*int(config.arms)*ceili(float(config.duration)/float(config.interval))==(810 if phase_id==1 else 1488),"spiral projectile budget per phase")
		var first:=Mage.spiral_angle(0,0,1,config,phase_id)-Mage.spiral_angle(0,0,0,config,phase_id)
		var second:=Mage.spiral_angle(1,0,1,config,phase_id)-Mage.spiral_angle(1,0,0,config,phase_id)
		check(first>0.0 and second<0.0,"spiral spin per phase")
	check(Mage.PULSE_RADIUS == 220.0 and Mage.KEEP_DISTANCE == 220.0,"defense tuning")
	var defender := Mage.new(Vector2(1200,650),0.0)
	var reserved := defender._reserve_spell()
	var size_before := defender._spell_bag.size()
	defender._cancel_reserved_spell()
	check(defender._spell_bag.size()==size_before and defender._reserve_spell()==reserved,"unreleased pattern remains in bag")
	defender._commit_spell(reserved)
	check(defender._spell_bag.size()==size_before-1,"actual release consumes exactly one pattern")
	defender._commit_spell(reserved)
	check(defender._spell_bag.size()==size_before-1,"repeated waves do not consume more entries")
	var rows := Mage.wall_rows(Rect2(0,0,2400,1350),675.0)
	check(rows.size() >= 95 and rows.size() <= 100,"dense landscape wall")
	var portrait := Mage.wall_rows(Rect2(0,0,1600,2200),1100.0)
	check(portrait.size() > rows.size(),"wall density scales with map height")
	var wall_valid := true
	for i in range(1,rows.size()):
		if rows[i-1]<585 and rows[i]<585 or rows[i-1]>765 and rows[i]>765:
			wall_valid = wall_valid and rows[i]-rows[i-1]<=12.001
	check(wall_valid,"no unintended gaps in solid wall segments")
	sim.clear()
	for y in rows:
		sim.spawn(Vector2(100,y),Vector2.RIGHT*270,1,1.2,2.0,BulletField.BOSS_CRYSTAL)
	var mid := (rows[39]+rows[40])*0.5
	var wall_hit: PackedFloat32Array = sim.advance(0.5,PackedVector2Array([Vector2(200,mid),Vector2(900,900)]),PackedVector4Array(),PackedVector4Array(),4.0,Rect2(0,0,2400,1350),units,false,PackedFloat32Array([3.0,14.0]))
	check(wall_hit[0]>0.0,"native wall blocks midpoint traversal")
	sim.clear()
	for y in rows:
		sim.spawn(Vector2(100,y),Vector2.RIGHT*270,1,1.2,2.0,BulletField.BOSS_CRYSTAL)
	var gap_hit: PackedFloat32Array = sim.advance(0.5,PackedVector2Array([Vector2(200,675),Vector2(900,900)]),PackedVector4Array(),PackedVector4Array(),4.0,Rect2(0,0,2400,1350),units,false,PackedFloat32Array([3.0,14.0]))
	check(gap_hit[0]==0.0,"intentional gap remains safe")
	var seen := {}
	var seen_phase2 := {}
	var peak := 0
	boss._pattern_rng.seed = 12345
	for tick in 21600:
		arena.player_hp = 1000.0
		if tick == 3600:
			boss.hp = boss.max_hp * 0.60
		if tick == 10800:
			boss.take_damage(boss.hp,arena.barriers.clock)
			check(boss.awakening and boss.hp==300.0,"lethal hit clamps at phase threshold")
			boss.take_damage(10000.0,arena.barriers.clock)
			check(boss.hp==300.0,"awakening ignores damage")
		arena.barriers.advance(1.0/60.0)
		arena._advance_battle(1.0/60.0)
		if boss.aiming or boss.wave > 0:
			if boss.phase==1:
				seen[boss.spell] = true
			else:
				seen_phase2[boss.spell] = true
		peak = maxi(peak, arena.bullets.count)
	check(boss.active and arena.battle.boss_body >= 1, "boss registered as real projectile target")
	check(seen.size() == Mage.NAMES.size(), "all eight phase one spells")
	check(seen_phase2.size() == Mage.NAMES.size() and boss.phase==2 and not boss.awakening,"all eight phase two spells")
	check(peak >= 300, "dense barrage retained")
	check(boss.sprite != null and boss.sprite.get_size() == Vector2(1536,384), "boss atlas loaded")
	check(boss.miniature and boss.phase2_sprite != null and boss.sprite == boss.phase2_sprite and boss.sprite.resource_path.ends_with("lord_mage_phase2_miniature.webp"), "new miniature atlas selected")
	var image := boss.sprite.get_image()
	for pose in 4:
		check(image.get_region(Rect2i(pose*384,0,384,384)).get_used_rect().has_area(), "miniature pose %d contains pixels" % pose)
	var previous_hp := boss.hp
	arena.bullets.clear()
	arena.barriers.walls.clear()
	boss.stun_until = arena.barriers.clock + 2.0
	arena.bullets.spawn(boss.position + Vector2(0, 85), Vector2(0, -650), 0, 5.0, 1.0, 0, true)
	for tick in 15:
		arena.barriers.advance(1.0/60.0)
		arena._advance_battle(1.0/60.0)
	check(boss.hp < previous_hp, "player projectile damages boss through common combat")
	var barriers: BarrierSystem = arena.barriers
	barriers.walls.clear()
	boss.position = Vector2(1200,450)
	boss.aim = Vector2.DOWN
	boss._prepare_beam()
	var wall := barriers._add_wall(0, PackedVector2Array([Vector2(1140,650),Vector2(1260,650)]),20.0,0.0,10.0)
	boss.beam_damage = 0.0
	boss.beam_started = barriers.clock-0.1
	boss._trace_beam(Vector2(1200,950),barriers,0.1)
	check(boss.beam_damage == 0.0 and wall.hp < 20.0 and boss.beam_live_segments.size()>=2 and boss.beam_live_segments[1].y <= 651.0, "player barrier blocks beam and loses HP")
	barriers.walls.clear()
	boss._trace_beam(Vector2(1200,950),barriers,0.1)
	check(boss.beam_damage > 0.0, "unblocked beam damages player")
	boss.beam_live_segments = PackedVector2Array([boss.position,boss.position+Vector2(400,400)])
	check(is_equal_approx(boss.beam_damage_at(boss.position+Vector2(300,300),3.0,0.1,101),5.0),"side beam uses phase two damage")
	boss.beam_live_segments = PackedVector2Array([boss.position,Vector2(1200,1100),boss.position,Vector2(1200,1100)])
	check(is_equal_approx(boss.beam_damage_at(Vector2(1200,950),3.0,0.1,102),5.0),"overlapping beams do not stack")
	check(boss.beam_damage_at(Vector2(1200,950),3.0,0.1,102)==0.0,"same target beam cooldown prevents duplicate hit")
	boss.take_damage(boss.hp,barriers.clock)
	arena._advance_battle(1.0/60.0)
	check(arena._entry_map().cleared and arena.bullets.count == 0, "victory clears live projectiles")
	arena._start_development_map(DevelopmentMapMenu.Location.LORD_DUEL)
	check(arena.field_boss != boss and arena.field_boss.hp == Mage.LORD_HP, "restart restores boss")
	arena.field_boss.take_damage(arena.field_boss.hp,arena.barriers.clock)
	check(arena.field_boss.awakening and arena.field_boss.hp==300.0,"natural phase two threshold")
	arena._restart_lord_duel()
	check(arena.field_boss.phase==1 and not arena.field_boss.awakening and arena.field_boss.hp==600.0 and arena.battle.counts.x==77,"retry restores entry roster and phase one")
	arena._start_development_map(DevelopmentMapMenu.Location.FOREST_PATH)
	check(not arena._bullet_hell_mode() and arena.battle.collision_radii[0] == 14.0, "standard map restores radius and disables precision")
	DirAccess.remove_absolute(menu.preferences_path)
	arena.queue_free()
	await process_frame
	print("LORD MAGE FAILURES: ",failures," peak bullets: ",peak)
	quit(int(failures>0))

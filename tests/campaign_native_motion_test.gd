extends SceneTree
const Fixture = preload("res://tests/crowd_spacing_test.gd")
const Movement = preload("res://tests/group_movement_test.gd")
const ROLE := BattalionBattle.Role
const DT := 1.0/60.0
var test := Movement.new()
var checks := 0
var failures := 0
func _initialize() -> void:
	run.call_deferred()

func check(ok: bool,label: String) -> void:
	checks+=1
	if not ok:
		failures+=1
		if failures<20:
			printerr("FAIL ",label)

func run() -> void:
	var b: BattalionBattle = test.fixture.make_battle(false)
	var solver := ArmyQueries.new()
	check(solver.has_method("campaign_steer_step"),"new DLL method available")
	var rng := RandomNumberGenerator.new()
	rng.seed=20261209
	for i in 2000:
		var origin := Vector2(rng.randf_range(-1000,3000),rng.randf_range(-1000,2000))
		var target := origin+Vector2(rng.randf_range(-200,200),rng.randf_range(-200,200))
		var velocity := Vector2(rng.randf_range(-200,200),rng.randf_range(-200,200))
		var speed := rng.randf_range(0,250)
		var push := Vector2(rng.randf_range(-100,100),rng.randf_range(-100,100))
		var compression := i%2==0
		var desired := BattleSteering.seek(origin,target,speed,21.0)
		if compression and push.length_squared()>1600.0:
			var inward := desired.dot(push)
			if inward<0:
				desired-=push*(inward/push.length_squared())
		var v := BattleSteering.accelerate(velocity,(desired+push).limit_length(speed+25.0),1150.0,DT)
		var expected := origin+v*DT
		var actual: Vector4=solver.campaign_steer_step(origin,velocity,target,speed,DT,push,compression)
		check(Vector2(actual.x,actual.y).distance_to(v)<0.001 and Vector2(actual.z,actual.w).distance_to(expected)<0.001,"native seek integration parity")
	var u: BattalionBattle.Soldier=test.fixture.add(b,ROLE.RANGED,0,Vector2(650,600))
	b._motion_queries=solver
	b._campaign_motion_available=true
	for terrain in [false,true]:
		if terrain:
			b.cover.add_footprint(PackedVector2Array([Vector2(700,500),Vector2(740,500),Vector2(740,700),Vector2(700,700)]))
		for i in 80:
			var origin := Vector2(650+i%5*9,520+i%9*15)
			var target := Vector2(900,600)
			if i%10==0:
				origin=b.field.end-Vector2(25,25)
				target=b.field.end+Vector2(100,100)
			u.position=origin
			u.velocity=Vector2(130,10)
			b.crowd_spacing=i%2==0
			b.use_campaign_native_motion=false
			b._steer_toward(u,target,150.0,0.15,Vector2(-65,10))
			var expected:=u.position
			var velocity:=u.velocity
			u.position=origin
			u.velocity=Vector2(130,10)
			b.use_campaign_native_motion=true
			b._campaign_native_open=not terrain
			b._steer_toward(u,target,150.0,0.15,Vector2(-65,10))
			check(u.position.distance_to(expected)<0.002 and u.velocity.distance_to(velocity)<0.002,"terrain / bounds / compression parity")
	# Native snapshot is reused across an actual large squad, with sequential
	# position updates after each move, including a boss target.
	var large: BattalionBattle=test.fixture.make_battle(false)
	large.use_campaign_native_motion=true
	large.boss_target=FieldBoss.new(Vector2(1100,600),0.0)
	large._add_squad(0,ROLE.SKELETON,Vector2(400,600),Vector2.ZERO,16,true)
	var order:=large.squads[-1]
	large.individual.prepare_squad_motion(large,order)
	check(large.individual.squad_motion_batches==1,"large squad snapshot prepared in boss fight")
	for member in order.soldiers:
		var old_pos:=member.position
		var v:=large.individual.squad_motion_velocity(member,Vector2(900,600),130.0,DT,member.skeleton.spacing)
		check(v.is_finite(),"native sequential member")
		member.velocity=v
		large.move_unit_step(member,DT)
		large.individual.sync_squad_motion(member)
		check(member.position.is_finite() and member.position.distance_to(old_pos)<=5.0,"member integration")
	large.individual.finish_squad_motion()
	var bullets := BulletField.new()
	root.add_child(bullets)
	for terrain in [false,true]:
		var a: Dictionary=test.group.trial(200,true,false,180,bullets,terrain,true,false)
		var c: Dictionary=test.group.trial(200,true,false,180,bullets,terrain,true,true)
		print("NATIVE_WAR_AB "+JSON.stringify({"base":a,"candidate":c}))
		for key in ["alive","shots","melee_hits","ally_damage_taken","enemy_damage_taken"]:
			check(a[key]==c[key],"war output "+key)
		check(c.native_steps>0 if not terrain else c.native_steps==0,"native open path / terrain fallback")
	for n in [100,200]:
		var a: Dictionary=test.boss_trial(n,true,360,bullets,false,false)
		var c: Dictionary=test.boss_trial(n,true,360,bullets,false,true)
		print("NATIVE_BOSS_AB "+JSON.stringify({"base":a,"candidate":c}))
		for key in ["alive","shots","swings","participants","damage","idle_far"]:
			check(a[key]==c[key],"boss output "+key)
		check(c.native_steps>0 and c.native_stationary_skips>0,"native boss paths exercised")
	# The crowd feature retains its own compression and spacing rules.
	for crowd in [false,true]:
		var a: Dictionary=test.boss_trial(160,true,360,bullets,false,false,crowd,16)
		var c: Dictionary=test.boss_trial(160,true,360,bullets,false,true,crowd,16)
		print("NATIVE_LARGE_AB "+JSON.stringify({"base":a,"candidate":c,"crowd":crowd}))
		for key in ["alive","shots","swings","participants","damage","idle_far"]:
			check(a[key]==c[key],"large squad output "+key)
		check(c.native_squad_queries>0 if not crowd else c.native_squad_queries==0,"crowd-compatible dispatch")
	if "--dev-maps" in OS.get_cmdline_user_args():
		var arena=load("res://battlefield/arena.tscn").instantiate()
		root.add_child(arena)
		arena.set_process(false)
		arena.set_physics_process(false)
		var menu=arena._development_maps
		check(menu._buttons.size()==8 and DevelopmentMapMenu.CHOICES.size()==8,"eight map choices")
		check(not menu._optimization_panel.visible and not menu._native_motion.button_pressed,"collapsed default")
		menu._optimization_toggle.button_pressed=true
		check(menu._optimization_panel.visible,"expand comparisons")
		menu._native_motion.button_pressed=true
		check(arena.battle.use_campaign_native_motion,"native flag")
		arena._start_development_map(DevelopmentMapMenu.Location.LORD_DUEL)
		check(arena.battle.use_campaign_native_motion,"stage transfer")
		menu._group_ai.button_pressed=true
		menu._group_movement.button_pressed=true
		menu._war_replenish.button_pressed=false
		arena._start_war_options(200, "campaign_current", true, false)
		check(arena._war_mode=="campaign_current" and arena._war_total==200 and arena.battle.use_campaign_native_motion and arena.battle.individual.use_group_ai and arena.battle.individual.use_group_movement,"war uses current campaign flags")
		arena.free()
	bullets.free()
	test.group.fixture.free()
	test.group.free()
	test.fixture.free()
	test.free()
	print("CAMPAIGN_NATIVE_MOTION checks=",checks," failures=",failures)
	quit(int(failures>0))

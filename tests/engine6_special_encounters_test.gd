extends SceneTree
const DT:=1.0/60.0
var checks:=0
var failures:=0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool,label: String) -> void:
	checks+=1
	if not ok:
		failures+=1
		printerr("FAIL ",label)

func ticks(a,n: int) -> void:
	for i in n:
		a._physics_process(DT)

func wait_native(a) -> bool:
	for i in 720:
		if is_instance_valid(a._engine6) or a._engine6_failed:
			break
		ticks(a,1)
	return is_instance_valid(a._engine6)

func run() -> void:
	var a=load("res://battlefield/arena.tscn").instantiate()
	root.add_child(a)
	a.set_process(false)
	a.set_physics_process(false)
	a.unlocks.saves_enabled=false
	var loc:=DevelopmentMapMenu.Location
	a._development_maps._campaign_ai.select(5)
	a._start_development_map(loc.FOREST_PATH)
	var guide: ForestPath.Traveler=a.forest.travelers[3]
	a.bodies[0]=guide.body.position+Vector2(30,0)
	a.old_player=a.bodies[0]
	a._begin_entry_combat()
	check(wait_native(a),"forest native")
	if not is_instance_valid(a._engine6):
		a.free()
		quit(1)
		return
	var before: float=a.player_hp
	ticks(a,150)
	check(a.forest.alerted and is_finite(guide.notice_at),"civilian notices player")
	check(a._engine6.specialist_intent_count>0 and a.player_hp<before,"civilian melee damages native player")
	check(a._engine6.statistics().legacy_ai_ticks==0,"forest no duplicate combat AI")
	var hp_before: float=guide.body.hp
	var point: Vector2=guide.body.position
	a._engine6.weapon(0,a.bodies[0],a.bodies[0].direction_to(point),1.0,100.0,4.0,6.0)
	ticks(a,1)
	print("FOREST_LASER hp=",hp_before," -> ",guide.body.hp," guide=",point," player=",a.bodies[0])
	check(guide.body.hp<hp_before,"native laser hits civilian and mirrors HP")
	var guide_id: int=a._engine6.ids_by_unit[guide.body]
	check(is_equal_approx(a._engine6.host.campaign_unit(guide_id)[4],guide.body.hp),"civilian mirror matches native")
	a._engine6.host.campaign_lightning_field(guide.body.position)
	ticks(a,1)
	var stunned_at: Vector2=guide.body.position
	check(guide.body.stun_until>a.battle.clock,"civilian inherits native lightning stun")
	ticks(a,15)
	check(guide.body.position.distance_to(stunned_at)<0.01,"stunned civilian cannot move")
	print("SPECIAL_FOREST intents=",a._engine6.specialist_intent_count," player_hp=",a.player_hp)
	a._development_maps._campaign_ai.select(5)
	a._start_development_map(loc.LORD_DUEL)
	a.player_target.max_hp=10000.0
	a.player_hp=10000.0
	check(wait_native(a),"duel native")
	if not is_instance_valid(a._engine6):
		a.free()
		quit(1)
		return
	var boss=a.field_boss
	ticks(a,120)
	check(a._engine6.duel_shots>0 and boss.hp<boss.max_hp,"native army shots reach boss through shared solver")
	check(a._engine6.bullet_count==0 and a._engine6.statistics().legacy_ai_ticks==0,"duel single projectile owner")
	# Force one allied loss through the same externally resolved HP channel
	# used by boss bullets and pulse; E must be accepted by native owner.
	var grave: BattalionBattle.Soldier
	for u in a._engine6.records:
		if u.team==0 and u.undead and u.active and u.hp>0.0:
			grave=u
			break
	check(grave!=null,"duel allied grave fixture")
	if grave!=null:
		# Isolate the grave from the live boss pattern to test the E bridge.
		boss.hit_lightning(a.barriers.clock,4.0)
		a.bullets.clear()
		grave.position=a.bodies[0]+Vector2(120,0)
		grave.take_damage(grave.hp,a.battle.clock)
		ticks(a,32)
		check(grave.hp==0.0 and a._engine6.host.campaign_unit(a._engine6.ids_by_unit[grave])[4]==0.0,"duel loss synchronized")
		a.spells.ready[2]=a.barriers.clock
		a._handle_resurrection_input(true,a.bodies[0])
		ticks(a,35)
		print("DUEL_RAISE hp=",grave.hp," active=",grave.active," pos=",grave.position," ready=",a.spells.ready[2])
		check(grave.hp>0.0 and grave.active,"duel E native resurrection")
	# Actual boss-aware projectile contact (large test damage to advance phases).
	boss.personal_shield.interrupt(a.barriers.clock,boss.attack_center())
	a.bullets.spawn(boss.attack_center()+Vector2(0,8),Vector2.UP*500,0,1000,1.0,0,true)
	ticks(a,3)
	check(boss.awakening and is_equal_approx(boss.hp,boss.max_hp*.5),"boss projectile starts original awakening")
	ticks(a,160)
	check(boss.phase==2 and not boss.awakening and boss.hp>0.0,"original awakening reaches phase two")
	check(is_instance_valid(a._engine6) and a._engine6.statistics().legacy_ai_ticks==0,"native army stays live through awakening")
	var balance: int=a._souls.balance
	boss.personal_shield.interrupt(a.barriers.clock,boss.attack_center())
	a.bullets.spawn(boss.attack_center()+Vector2(0,8),Vector2.UP*500,0,1000,1.0,0,true)
	ticks(a,3)
	check(boss.hp<=0.0 and a._active_map().cleared,"boss projectile defeat clears stage")
	check(not is_instance_valid(a._engine6) and a._engine6_last_stats.get("duel_finalized",false),"duel adapter releases final records")
	check(a._souls.balance>balance,"boss soul award")
	var awarded: int=a._souls.balance
	ticks(a,15)
	check(a._souls.balance==awarded,"boss award not repeated")
	print("SPECIAL_DUEL phase=",boss.phase," hp=",boss.hp," stats=",a._engine6_last_stats)
	a.free()
	print("ENGINE6_SPECIAL_ENCOUNTERS checks=",checks," failures=",failures)
	quit(int(failures>0))

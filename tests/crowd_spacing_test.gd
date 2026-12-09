extends SceneTree
var checks := 0
var failures := 0
const ROLE := BattalionBattle.Role
const DT := 1.0/60.0
const BOUNDS := Rect2(-1200,-1200,5000,4000)

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, name: String) -> void:
	checks+=1
	if not ok:
		failures+=1
		printerr("FAIL ",name)

func make_battle(enabled: bool) -> BattalionBattle:
	var b := BattalionBattle.new()
	b.setup_gate_room(BOUNDS,BarrierSystem.new(),BattleSpells.new())
	b.crowd_spacing = enabled
	b.wards.enabled = false
	b.campaign_fast_paths = true
	b.distribute_plans = true
	b.cover.use_shared_navigation = true
	b.cover.campaign_fast_geometry = true
	return b

func add(b: BattalionBattle, role: int, team: int, point: Vector2) -> BattalionBattle.Soldier:
	b._add_squad(team,role,point,Vector2.ZERO,1,team==0)
	var unit := b.squads[-1].soldiers[0]
	unit.position = point
	unit.previous = point
	return unit

func metric(b: BattalionBattle) -> Dictionary:
	var units: Array[BattalionBattle.Soldier] = []
	for squad in b.squads:
		for u in squad.soldiers:
			if u.active and u.hp>0.0 and not u.deployment_pending:
				units.append(u)
	var affected := {}
	var pairs := 0
	var close_pairs := 0
	for i in units.size():
		var a := units[i]
		for j in range(i+1,units.size()):
			var c := units[j]
			if a.team!=c.team:
				continue
			var d2 := a.position.distance_squared_to(c.position)
			var spacing := a.personal_space+c.personal_space
			if d2<(spacing*0.5)**2:
				pairs+=1
				affected[i]=true
				affected[j]=true
			if d2<(spacing*0.8)**2:
				close_pairs+=1
	return {"units":units.size(),"severe_pairs":pairs,"affected":affected.size(),"close_pairs":close_pairs}

func run() -> void:
	var b := make_battle(true)
	var a := add(b,ROLE.MAGE,0,Vector2(300,300))
	var c := add(b,ROLE.RANGED,0,a.position)
	b._rebuild_grid()
	b._update_steering(a)
	b._update_steering(c)
	check(a.push.length_squared()>0 and a.push.is_equal_approx(-c.push),"exact overlap resolves in opposite directions across squads")
	check(a.personal_space==20.0 and c.personal_space==19.0,"role-specific spaces")
	check(a.hit_radius==16.0 and a.movement_clearance==18.0,"combat radius and terrain clearance unchanged")
	c.hp=0.0
	b._update_steering(a)
	check(a.push==Vector2.ZERO,"dead unit ignored")
	c.hp=c.max_hp
	c.deployment_pending=true
	b._update_steering(a)
	check(a.push==Vector2.ZERO,"pending unit ignored")
	c.deployment_pending=false
	c.team=1
	b._update_steering(a)
	check(a.push==Vector2.ZERO,"opposing melee targets not repelled")
	c.team=0
	var giant := add(b,ROLE.GIANT_SKELETON,0,Vector2(345,300))
	c.position=Vector2(700,700)
	b._rebuild_grid()
	b._update_steering(a)
	check(a.push.x<0.0 and giant.personal_space==30.0,"giant has larger spacing")
	giant.position=Vector2(1000,1000)
	c.position=a.position
	b._rebuild_grid()
	var target := FieldBoss.new(Vector2(850,300),0.0)
	target.active=true
	var post_a := b.reserve_ranged_post(a,a.position,target,Vector2.RIGHT,690.0)
	var post_c := b.reserve_ranged_post(c,c.position,target,Vector2.RIGHT,690.0)
	check(post_a!=post_c and a.crowd_post_key!=c.crowd_post_key,"distinct ranged post reservations")
	check(b.reserve_ranged_post(a,a.position,target,Vector2.RIGHT,690.0)==post_a,"valid claim reused")
	a.hp=0.0
	check(b.reserve_ranged_post(c,a.position,target,Vector2.RIGHT,690.0)==post_a,"dead claim can be reclaimed")
	b._release_crowd_post(c)
	check(c.crowd_post==Vector2.INF,"claim release")
	var crowded := make_battle(true)
	for i in 60:
		add(crowded,ROLE.MAGE,0,Vector2(300,300))
	crowded._rebuild_grid()
	var nonzero := 0
	for order in crowded.squads:
		var u := order.soldiers[0]
		crowded._update_steering(u)
		if u.push.length_squared()>0.0:
			nonzero+=1
		check(u.push.is_finite() and u.push.length()<=BattalionBattle.CROWD_PUSH_LIMIT+0.01,"finite bounded force")
	check(nonzero==60,"dense equal-center sampling")
	# Actual ranged and melee AI, with fixed living population. All test HP
	# is raised before the run; no dying/replenishing or frozen simulation.
	var bullets := BulletField.new()
	root.add_child(bullets)
	for enabled in [false,true]:
		var scenario := make_battle(enabled)
		for i in 30:
			var role: int = ROLE.MAGE if i%2==0 else ROLE.RANGED
			add(scenario,role,0,Vector2(300,300)+Vector2(i%3,i%5)*2.0)
		var boss := FieldBoss.new(Vector2(750,300),0.0)
		boss.active=true
		boss.hp=1000000
		boss.max_hp=boss.hp
		var before := metric(scenario)
		for tick in 300:
			scenario.advance(DT,bullets,Vector2(100,500),boss,1000000.0)
			bullets.clear()
		var after := metric(scenario)
		print("DENSE_RANGED ",enabled," before=",before," after=",after)
		check(after.units==30,"fixed roster")
		if enabled:
			check(after.severe_pairs<=before.severe_pairs*0.1,"severe overlaps reduced by 90 percent")
			check(after.affected<10,"most bodies no severe overlap")
	# Cross-squad melee goal reservations and toggle lifecycle.
	var melee_battle := make_battle(true)
	var foe := FieldBoss.new(Vector2(800,800),0.0)
	foe.active = true
	var melee_a := add(melee_battle,ROLE.SKELETON,0,Vector2(650,800))
	var melee_b := add(melee_battle,ROLE.SKELETON,0,Vector2(650,800))
	var slot_a := melee_battle.reserve_melee_post(melee_a,foe,Vector2.LEFT,45.0)
	var slot_b := melee_battle.reserve_melee_post(melee_b,foe,Vector2.LEFT,45.0)
	check(slot_a.is_finite() and slot_b.is_finite() and slot_a!=slot_b,"cross-squad melee slots")
	melee_battle.set_crowd_spacing(false)
	check(melee_battle._crowd_posts.is_empty() and not melee_a.crowd_post.is_finite(),"disable resets reserved slots")
	# Actual F10 selector via arena, not just data flags.
	if "--dev-maps" in OS.get_cmdline_user_args():
		var arena = load("res://battlefield/arena.tscn").instantiate()
		root.add_child(arena)
		arena.set_process(false)
		arena.set_physics_process(false)
		var menu = arena._development_maps
		check(menu!=null,"development menu available")
		if menu!=null:
			check(not menu._crowd_spacing.button_pressed,"preview off by default")
			menu._crowd_spacing.button_pressed = true
			check(arena._crowd_spacing_preview and arena.battle.crowd_spacing,"F10 preview enables current battle")
			arena._start_development_map(DevelopmentMapMenu.Location.LORD_DUEL)
			check(arena.battle.crowd_spacing,"preview follows real map switch")
			menu._crowd_spacing.button_pressed = false
			check(not arena.battle.crowd_spacing and not arena._crowd_spacing_preview,"F10 disables preview")
		arena.free()
	bullets.free()
	print("CROWD_SPACING checks=",checks," failures=",failures)
	quit(int(failures>0))

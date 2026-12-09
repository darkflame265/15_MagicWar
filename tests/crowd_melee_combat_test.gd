extends SceneTree
const Fixture = preload("res://tests/crowd_spacing_test.gd")
const ROLE := BattalionBattle.Role
const DT := 1.0/60.0
var fixture := Fixture.new()
var failures := 0
var checks := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL ",label)

func trial(bullets: BulletField, enabled: bool, count: int, radius: float, kind: int, ticks: int) -> Dictionary:
	var b: BattalionBattle = fixture.make_battle(enabled)
	var units: Array[BattalionBattle.Soldier] = []
	for i in count:
		var u: BattalionBattle.Soldier = fixture.add(b,kind,0,Vector2(500+(i%4)*17,600+(floori(i/4.0)-float(count)/8.0)*19))
		u.hp = 1000000.0
		u.max_hp = u.hp
		units.append(u)
	var boss: FieldBoss
	var target: CombatTarget
	if radius < 0.0:
		target = fixture.add(b,ROLE.SHIELD,1,Vector2(800,600))
	else:
		boss = FieldBoss.new(Vector2(800,600),0.0)
		boss.active = true
		boss.hit_radius = radius
		target = boss
	target.hp = 1000000.0
	target.max_hp = target.hp
	var swings := 0
	var participants := {}
	var hits := 0
	var first_hit := -1
	var samples := PackedFloat64Array()
	var idle := 0
	for tick in ticks:
		var before := target.hp
		var start := Time.get_ticks_usec()
		b.advance(DT,bullets,Vector2(450,700),boss,1000000.0)
		var elapsed := Time.get_ticks_usec()-start
		if tick>=60:
			samples.append(elapsed/1000.0)
		bullets.clear()
		if target.hp < before:
			hits += roundi(before-target.hp)
			if first_hit<0:
				first_hit=tick
		idle = 0
		for i in units.size():
			var u := units[i]
			if is_equal_approx(u.skeleton.swing_at,b.clock+u.skeleton.windup_time):
				swings+=1
				participants[i]=true
			if u.position.distance_to(target.position)>u.hit_radius+target.hit_radius+u.skeleton.hand_reach+15.0 and u.velocity.length_squared()<1.0:
				idle+=1
	var sum := 0.0
	for value in samples:
		sum+=value
	samples.sort()
	return {"enabled":enabled,"n":count,"role":kind,"radius":radius,"damage":hits,"swings":swings,"participants":participants.size(),"first_hit_tick":first_hit,"idle_far":idle,"mean_ms":sum/samples.size(),"p95_ms":samples[floori((samples.size()-1)*0.95)],"p99_ms":samples[floori((samples.size()-1)*0.99)],"overlap":fixture.metric(b)}

func run() -> void:
	var bullets := BulletField.new()
	root.add_child(bullets)
	var fixed := not "--observe" in OS.get_cmdline_user_args()
	for scenario in [[12,16.0,ROLE.SKELETON],[30,29.0,ROLE.SKELETON],[12,25.0,ROLE.GIANT_SKELETON],[12,-1.0,ROLE.SKELETON]]:
		var base := trial(bullets,false,scenario[0],scenario[1],scenario[2],600)
		var candidate := trial(bullets,true,scenario[0],scenario[1],scenario[2],600)
		print("MELEE_AB "+JSON.stringify({"baseline":base,"candidate":candidate}))
		if fixed:
			check(candidate.damage>0,"candidate lands hits")
			check(candidate.damage>=base.damage*0.95,"damage near original")
			check(candidate.swings>=base.swings*0.95,"attack starts near original")
			check(candidate.participants==base.participants,"participation near original")
			check(candidate.idle_far==0,"no remote stationary units")
			check(candidate.overlap.units==scenario[0]+(1 if scenario[1]<0.0 else 0),"fixed roster")
			check(candidate.first_hit_tick<=base.first_hit_tick+60,"first hit within one second of original")
	# All melee cells occupied: reservations must never return a self goal.
	var b: BattalionBattle = fixture.make_battle(true)
	var enemy := FieldBoss.new(Vector2(800,800),0.0)
	enemy.active = true
	var seeker: BattalionBattle.Soldier = fixture.add(b,ROLE.SKELETON,0,Vector2(600,800))
	var reach := seeker.hit_radius+enemy.hit_radius+seeker.skeleton.hand_reach*0.5
	for i in 8:
		var post := enemy.position+Vector2.LEFT.rotated(float(i)*TAU/8.0)*reach
		var owner: BattalionBattle.Soldier = fixture.add(b,ROLE.SKELETON,0,post)
		b._claim_crowd_post(owner,b._crowd_post_key(owner.team,post),post)
	if fixed:
		check(not b.reserve_melee_post(seeker,enemy,Vector2.LEFT,reach).is_finite(),"full ring falls back instead of waiting")
		var enemies: Array[CombatTarget] = [enemy]
		var goal := seeker.skeleton._approach(b,seeker,enemy,enemies)
		check(goal.is_finite() and goal!=seeker.position and goal.distance_to(enemy.position)<=seeker.skeleton._contact_reach(seeker,enemy),"fallback uses actual attack position")
		seeker.position = enemy.position+Vector2.LEFT*seeker.skeleton._contact_reach(seeker,enemy)
		seeker.previous = seeker.position
		seeker.push = Vector2(-36,30)
		seeker.skeleton.ready_at = b.clock+1.0
		seeker.steering_group = (b._tick+1)%BattalionBattle.STEERING_GROUPS
		seeker.skeleton.advance_planned(b,seeker,enemy,DT)
		check(seeker.skeleton._can_touch(b,seeker,enemy),"cooldown slide preserves attack contact")
	bullets.free()
	fixture.free()
	print("CROWD_MELEE_COMBAT checks=",checks," failures=",failures)
	quit(int(failures>0))

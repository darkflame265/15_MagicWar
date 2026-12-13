extends SceneTree

var failures := 0
var battle: BattalionBattle
var attacker: BattalionBattle.Soldier
var target: BattalionBattle.Soldier
var melee: CivilianMelee

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, label: String) -> void:
	if ok:
		print("PASS ",label)
	else:
		failures += 1
		printerr("FAIL ",label)

func fixture() -> void:
	battle = BattalionBattle.new()
	battle.setup_gate_room(Rect2(0,0,800,600),BarrierSystem.new(),BattleSpells.new())
	attacker = battle.spawn_traveler(Vector2(200,300))
	battle._add_squad(0,BattalionBattle.Role.SKELETON,Vector2(240,300),Vector2.ZERO,1,true)
	target = battle.squads[-1].soldiers[0]
	target.position = Vector2(240,300)
	target.previous = target.position
	# Keep the target alive for the recovery/cooldown assertions; real basic skeleton HP is 1.
	target.max_hp = 10.0
	target.hp = 10.0
	melee = CivilianMelee.new()
	battle.clock = 1.0
	battle.player_target = null

func begin_target() -> bool:
	return melee.begin(battle,attacker,target.position,target,false)

func strike() -> float:
	battle.clock = melee.strike_at + 0.001
	return melee.advance(battle,attacker,Vector2(600,400))

func _run() -> void:
	fixture()
	var hp := target.hp
	check(begin_target() and melee.pose(battle.clock) == 0 and attacker.velocity == Vector2.ZERO,"windup begins with attack pose and movement lock")
	check(is_equal_approx(attacker.shot_ready_at,3.08),"legacy start-to-start interval retained")
	battle.clock += 0.15
	melee.advance(battle,attacker,Vector2.ZERO)
	check(target.hp == hp and battle.melee_impacts.is_empty(),"windup has no damage or hit effects")
	strike()
	check(is_equal_approx(target.hp,hp-2.0) and battle.melee_impacts.size()==1,"damage and shared impact occur once on strike")
	check(melee.pose(battle.clock)==1 and melee.busy(battle.clock),"strike frame and recovery lock")
	melee.advance(battle,attacker,Vector2.ZERO)
	check(is_equal_approx(target.hp,hp-2.0) and battle.melee_impacts.size()==1,"recovery never repeats damage")
	battle.clock += melee.recovery*0.60
	check(melee.pose(battle.clock)==2,"follow-through recovery frame")
	battle.clock = melee.recover_until + 0.001
	check(melee.pose(battle.clock)==-1 and not melee.busy(battle.clock) and not begin_target(),"idle restored but cooldown remains")
	battle.clock = attacker.shot_ready_at
	check(begin_target(),"next attack can start after original cooldown")

	fixture()
	hp = target.hp
	check(begin_target(),"dodge setup")
	target.position += Vector2(180,0)
	strike()
	check(target.hp==hp and battle.melee_impacts.is_empty() and melee.pose(battle.clock)==1,"out of reach produces visible miss without impact")
	fixture()
	hp = target.hp
	check(begin_target(),"direction lock setup")
	target.position = attacker.position - Vector2(40,0)
	strike()
	check(target.hp==hp and battle.melee_impacts.is_empty() and melee.facing==Vector2.RIGHT,"moving behind attacker misses locked direction")
	fixture()
	hp=target.hp
	check(begin_target(),"terrain block setup")
	battle.cover.add_footprint(PackedVector2Array([Vector2(217,270),Vector2(223,270),Vector2(223,330),Vector2(217,330)]))
	strike()
	check(target.hp==hp and battle.melee_impacts.is_empty(),"new terrain obstruction blocks contact")
	fixture()
	hp=target.hp
	check(begin_target(),"stun setup")
	attacker.stun_until = battle.clock+2.0
	strike()
	check(target.hp==hp and not melee.busy(battle.clock) and melee.pose(battle.clock)==-1,"stun cancels pending attack")
	fixture()
	hp=target.hp
	check(begin_target(),"dead attacker setup")
	attacker.hp=0.0
	strike()
	check(target.hp==hp and not melee.busy(battle.clock),"death cancels pending attack")
	fixture()
	check(begin_target(),"dead target setup")
	target.hp=0.0
	strike()
	check(battle.melee_impacts.is_empty() and melee.pose(battle.clock)==1,"dead target causes miss without retargeting")
	fixture()
	var player := CombatTarget.new()
	player.position = Vector2(240,300)
	player.hp = 20.0
	player.max_hp = 20.0
	battle.player_target = player
	check(melee.begin(battle,attacker,player.position,player,true),"live player attack starts")
	battle.clock = melee.strike_at + 0.001
	var returned := melee.advance(battle,attacker,player.position)
	check(returned==0.0 and is_equal_approx(battle.charge_damage,1.5) and player.hp==20.0,"player uses only shared damage accumulator")
	melee.advance(battle,attacker,player.position)
	check(is_equal_approx(battle.charge_damage,1.5),"player damage not double counted")
	fixture()
	check(melee.begin(battle,attacker,Vector2(240,300),null,true),"stand-alone simulation player attack")
	battle.clock = melee.strike_at + 0.001
	check(is_equal_approx(melee.advance(battle,attacker,Vector2(240,300)),1.5) and battle.charge_damage==0.0,"stand-alone fallback damage remains compatible")

	var village := VillageA.new()
	var map := BattleStage.new()
	map.battle = BattalionBattle.new()
	map.barriers = BarrierSystem.new()
	map.spells = BattleSpells.new()
	village.setup(map)
	var resist := 0
	var correct := true
	for person in village.civilians:
		var job := person.job
		resist += int(person.melee.attack_enabled)
		correct = correct and person.melee.power==1.0 and person.melee.interval==VillageA.INTERVAL[job] and person.body.hp==1.0 and person.body.max_hp==1.0
	check(resist==17 and correct,"village professions have fixed HP and damage; retain cooldowns and resistance roles")
	var forest := ForestPath.new()
	var field := BattalionBattle.new()
	field.setup_gate_room(ForestPath.FIELD,BarrierSystem.new(),BattleSpells.new())
	forest.deploy_travelers(field)
	var attackers := 0
	for traveler in forest.travelers:
		attackers += int(traveler.melee.attack_enabled)
		check(traveler.body.hp==1.0 and traveler.body.max_hp==1.0 and traveler.melee.power==1.0,"forest civilian fixed stats")
	check(attackers==4 and not forest.travelers[0].melee.attack_enabled,"forest merchant remains noncombatant")
	var image := CivilianPose.ATLAS.get_image()
	check(image.get_size()==Vector2i(1152,1152),"36 frame atlas dimensions")
	var all_frames := true
	for y in 6:
		for x in 6:
			var frame := image.get_region(Rect2i(x*192,y*192,192,192))
			var bounds := frame.get_used_rect()
			all_frames = all_frames and bounds.size.x>20 and bounds.size.y>80 and bounds.end.x<192 and bounds.end.y<192
	check(all_frames,"all attack cells populated and within sprite boundaries")
	print("CIVILIAN MELEE FAILURES: ",failures)
	quit(1 if failures else 0)

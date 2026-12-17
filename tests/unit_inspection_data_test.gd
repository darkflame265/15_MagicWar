extends SceneTree
const Data = preload("res://ui/combat/unit_inspection_data.gd")
const View = preload("res://ui/combat/unit_inspection_view.gd")
const Mage = preload("res://battlefield/encounters/lord_mage.gd")
const MagePatterns = preload("res://battlefield/encounters/lord_mage_patterns.gd")
var checks := 0
var failures := 0
func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL ",label)

func has_skill(info: Dictionary, name: String, timing: String) -> bool:
	for entry in info.skills:
		if entry.name == name and entry.cooldown == timing:
			return true
	return false

func run() -> void:
	var battle := BattalionBattle.new()
	battle.setup_gate_room(Rect2(0,0,4000,3000),BarrierSystem.new(),BattleSpells.new())
	battle.wards.enabled = true
	var role := BattalionBattle.Role
	var enemy_expected := [Vector2.ZERO,Vector2.ONE,Vector2(2,2),Vector2.ZERO,Vector2(7,10),Vector2(4,4),Vector2(3,3),Vector2(4,4),Vector2.ZERO,Vector2.ZERO,Vector2(3,3)]
	var ally_expected := [Vector2.ZERO,Vector2.ONE,Vector2.ONE,Vector2.ZERO,Vector2(3,5),Vector2(4,4),Vector2.ONE,Vector2(2,2),Vector2.ZERO,Vector2.ZERO,Vector2(2,2)]
	for team in [0,1]:
		for kind in [0,1,2,3,4,6,7,8,10]:
			battle._add_squad(team,kind,Vector2(300,300),Vector2.ZERO,1,team==0 and kind!=role.TRAVELER)
			var soldier := battle.squads[-1].soldiers[0]
			var info := Data.describe(soldier,battle)
			check(not str(info.name).is_empty() and info.hp==soldier.hp and info.max_hp==soldier.max_hp,"name/live health "+str(team)+"/"+str(kind))
			check(info.attack==(ally_expected if team==0 else enemy_expected)[kind],"actual damage "+str(team)+"/"+str(kind))
			var modern:=Data.describe(soldier,battle,null,null,[],true)
			if kind!=role.TRAVELER:
				check(modern.icon!= "book","functional class icon")
				check(not modern.actions.is_empty(),"categorized actions "+str(team)+"/"+str(kind))
			if kind==role.WARRIOR:
				check(modern.actions[0].metric==Data.damage(2.0 if team==0 else 3.0) and modern.actions.size()==2 and modern.actions[1].metric==modern.actions[0].metric,"warrior separate basic and charge")
			elif kind==role.MAGE:
				check(modern.actions[0].metric==Data.damage(1.0 if team==0 else 2.0) and modern.actions[1].metric==Data.damage(1.0)+" / "+String.chr(48156),"mage basic and barrage distinct damage")
			elif kind==role.CLERIC:
				check(modern.actions[0].group==Data.SUPPORT and modern.actions[1].group==(Data.PASSIVE if team==0 else Data.SPECIAL) and modern.actions[1].timing==Data.cooldown(3.0 if team==0 else 10.0),"priest support and distinct survival")
			elif kind==role.KNIGHT:
				check(modern.actions[0].metric==Data.damage(3.0 if team==0 else 7.0) and modern.actions[1].metric==Data.damage(5.0 if team==0 else 10.0),"knight individual damage")
			elif kind==role.SHIELD:
				check(modern.actions[1].group==Data.PASSIVE,"shield passive separate")
			if kind==role.WARRIOR:
				var snapshot := [0,0,soldier.hp,soldier.max_hp,0,2.0]
				check(Data.describe(soldier,battle,null,null,snapshot).attack==info.attack+Vector2.ONE*2,"native warrior support once")
			if kind==role.MAGE:
				check(has_skill(info,"마법 방벽","4초"),"enabled ward")
				battle.wards.enabled = false
				check(Data.describe(soldier,battle).skills.is_empty(),"disabled ward hidden")
				battle.wards.enabled = true
			elif kind==role.CLERIC:
				var native_info := Data.describe(soldier,battle,null,null,[],true)
				check(has_skill(native_info,"불멸" if team==0 else "긴급 탈출",Data.cooldown(3.0 if team==0 else 10.0)),"native priest survival skill")
				if team==1:
					check(has_skill(native_info,"치료","기본 행동"),"native healing is basic action")
				check(has_skill(info,"소생","1초") if team==0 else has_skill(info,"치료","3초"),"cleric skill by allegiance")
			elif kind==role.KNIGHT:
				check(has_skill(info,"찌르기","4초") and has_skill(info,"추격 대시","0.8초"),"active knight skills")
				check(info.skills.size()==2,"unused dodge excluded")
				check(has_skill(modern,"삼연 돌격",Data.cooldown(10.0)) and modern.actions[1].timing==Data.cooldown(10.0),"native knight combo cooldown")
			elif kind==role.GIANT_SKELETON:
				check(has_skill(info,"휩쓸기","1.85초"),"giant actual cadence")
			elif kind==role.SHIELD:
				check(has_skill(info,"정면 방어","상시"),"passive shield")
			elif kind==role.SKELETON or kind==role.RANGED:
				check(info.skills.is_empty(),"basic attack is not a special skill")
			# Buffs/items/rank reflect the real outgoing damage path.
			soldier.hp = soldier.max_hp*0.25
			check(Data.describe(soldier,battle).hp==soldier.hp,"wounded health updates")
	battle._add_squad(0,role.SKELETON,Vector2(300,300),Vector2.ZERO,1,true)
	var weak := battle.squads[-1].soldiers[0]
	weak.army_rank = 2
	weak.support.power_until = battle.clock+2.0
	var power := SkeletonInfantry.POWER+weak.army_rank*float(ArmyFormation.UPGRADE_STEP[ArmyFormation.WEAK])
	var outgoing := roundf(BattleMelee.attack_power(battle,weak,power))
	check(Data.describe(weak,battle).attack==Vector2(outgoing,outgoing),"rank support actual power")
	var victim := CombatTarget.new()
	victim.team = 1
	victim.hp = 100.0
	victim.max_hp = 100.0
	BattleMelee.apply_contact(battle,weak,victim,power,Vector2.ZERO,Vector2.RIGHT,false)
	check(100.0-victim.hp==outgoing,"display matches actual hit")
	battle._add_squad(0,role.MAGE,Vector2.ZERO,Vector2.ZERO,1,true)
	var mage_unit := battle.squads[-1].soldiers[0]
	mage_unit.army_rank = 2
	mage_unit.support.power_until = battle.clock+2.0
	var fire_power := roundf(SoldierFire.power(mage_unit,true,battle.clock))
	check(Data.describe(mage_unit,battle).attack==Vector2(fire_power,fire_power),"projectile buff/rank parity")
	battle._add_squad(0,role.GIANT_SKELETON,Vector2.ZERO,Vector2.ZERO,1,true)
	var giant := battle.squads[-1].soldiers[0]
	check(has_skill(Data.describe(giant,battle),"휩쓸기",Data.cooldown(giant.skeleton.attack_interval)),"base sweep cadence")
	for phase in [1,2]:
		var boss := Mage.new(Vector2.ZERO,0.0)
		boss.phase = phase
		boss.tuning = MagePatterns.profile(phase)
		var info := Data.describe(boss,battle)
		check(info.attack==Vector2(1,2) and info.projectile,"projectile range excludes beam and cross phase "+str(phase))
		check(info.hp==600 and info.max_hp==600 and info.skills.size()==10,"boss health and skills phase "+str(phase))
		check(info.actions.size()==10 and Data.action_groups(info).size()==3 and info.actions[3].metric==Data.damage(boss.tuning.beam[4]),"boss complete pattern and beam data")
		var desired:=View.desired_size(info)
		check(desired.x>View.WIDTH and desired.y>View.HEADER,"boss layout uses wider two-column pattern area")
		check(has_skill(info,"마법 보호막","1초" if phase==2 else "2초"),"phase shield cooldown")
		for name in Data.LORD_SKILLS:
			check(has_skill(info,name,"공용"),"no fictional per-pattern cooldown")
		boss.tuning = boss.tuning.duplicate(true)
		boss.tuning.blade.damage = 9.0
		check(Data.describe(boss,battle).attack==Vector2(1,9),"changed tuning reflected automatically")
	var vanguard := FieldBoss.new(Vector2.ZERO,0.0)
	check(Data.describe(vanguard,battle).attack==Vector2(2,3),"vanguard projectile range not charge")
	check(Data.attack_label(Vector2(1,1))=="1" and Data.attack_label(Vector2(1,2))=="1 ~ 2","range formatting")
	check(Data.cooldown(4.0)=="4초" and Data.cooldown(0.8)=="0.8초" and Data.cooldown(1.25)=="1.25초","cooldown formatting")
	# Real campaign civilian wrappers carry different occupations and attack powers.
	var arena = load("res://battlefield/arena.tscn").instantiate()
	root.add_child(arena)
	arena.set_process(false)
	arena.set_physics_process(false)
	arena._reset_forest()
	for traveler in arena.forest.travelers:
		var info := Data.describe(traveler.body,arena.battle,arena.forest)
		check(info.name==Data.TRADE_NAMES[traveler.trade],"forest occupation")
		check(info.attack==Vector2.ONE*roundf(traveler.melee.power),"forest actual melee")
	arena.forest.recruited = true
	arena._enter_village_entrance()
	for person in arena.village.civilians:
		var info := Data.describe(person.body,arena.battle,null,arena.village)
		check(info.name==Data.JOB_NAMES[person.job],"village occupation")
		check(info.attack==Vector2.ONE*roundf(person.melee.power),"village actual melee")
	for size in [Vector2(800,480),Vector2(1280,720),Vector2(1920,1080),Vector2(2560,1440),Vector2(3840,2160)]:
		for top in [206.0,303.0]:
			var safe := Rect2(Vector2(6,top),Vector2(size.x-12,maxf(1.0,BattleSkillBar.screen_rect(size).position.y-top-8)))
			for cursor in [Vector2.ZERO,Vector2(size.x,0),size,Vector2(0,size.y),size/2]:
				for count in [0,1,3,10]:
					var panel := View.layout(cursor,safe,count)
					check(panel.position.x>=safe.position.x-0.01 and panel.position.y>=safe.position.y-0.01 and panel.end.x<=safe.end.x+0.01 and panel.end.y<=safe.end.y+0.01,"safe layout")
	arena.free()
	print("UNIT_INSPECTION_DATA checks=",checks," failures=",failures)
	quit(int(failures>0))

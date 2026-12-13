extends RefCounted
## One inspected target only. No gameplay state is mutated by this adapter.
const Mage = preload("res://battlefield/encounters/lord_mage.gd")
const MageShield = preload("res://battlefield/encounters/lord_mage_shield.gd")
const Thrust = preload("res://battlefield/army/roles/knight_thrust.gd")
const PursuitDash = preload("res://battlefield/army/roles/knight_dash.gd")
const LORD_SKILLS := ["조준 사격","진홍의 수렴탄","원형 탄막","심판의 빔","진홍의 성역","마법 검","십자 심판","교차 탄막"]
const HUMAN_NAMES := ["왕국 방패병","왕국 궁수","왕국 마법사","왕국 사제","왕국 기사","","왕국 검병","자이언트 스켈레톤","민간인","","왕국 검병"]
const UNDEAD_NAMES := ["스켈레톤 방패병","스켈레톤 궁수","스켈레톤 마법사","묘지기 사제","스켈레톤 기사","","약골 스켈레톤","자이언트 스켈레톤","민간인","","스켈레톤 전사"]
const TRADE_NAMES := ["상인","짐꾼","길잡이","나무꾼"]
const JOB_NAMES := ["농부","주민","대장장이","목수","상인","짐꾼","문지기","석공","마구간지기","목동","노인","노파","장보는 주민","물지게꾼","밭일꾼","요리사"]

static func cooldown(seconds: float) -> String:
	return ("%0.2f" % seconds).trim_suffix("0").trim_suffix("0").trim_suffix(".")+"초" if not is_equal_approx(seconds,roundf(seconds)) else "%d초" % roundi(seconds)

static func skill(name: String, timing: String) -> Dictionary:
	return {"name":name,"cooldown":timing}

static func _range(values: Array[float]) -> Vector2:
	if values.is_empty():
		return Vector2.ZERO
	var low := INF
	var high := -INF
	for value in values:
		var hit := maxf(0.0,roundf(value))
		low = minf(low,hit)
		high = maxf(high,hit)
	return Vector2(low,high)

static func attack_label(value: Vector2) -> String:
	return str(roundi(value.x)) if value.x == value.y else "%d ~ %d" % [roundi(value.x),roundi(value.y)]

static func describe(target: CombatTarget, battle: BattalionBattle, forest: ForestPath = null, village: VillageA = null, native_row: Array = [], native_mode := false) -> Dictionary:
	var info := {"name":"유닛","hp":target.hp,"max_hp":target.max_hp,"attack":Vector2.ZERO,"projectile":false,"skills":[]}
	var attacks: Array[float] = []
	var skills: Array = info.skills
	if target is Mage:
		var lord := target as Mage
		var tuning: Dictionary = lord.tuning
		info.name = "영주 마법사 · 2페이즈" if lord.phase==2 else "영주 마법사"
		info.projectile = true
		# Only projectile damage: beam, cross judgment and awakening pulse are separate.
		attacks.assign([tuning.aimed[4],tuning.convergence[5],tuning.ring[4],tuning.spiral.damage,tuning.blade.damage,tuning.wall[5]])
		for name in LORD_SKILLS:
			skills.append(skill(name,"공용"))
		skills.append(skill("마법 보호막",cooldown(MageShield.cooldown_for(lord.phase))))
		skills.append(skill("각성","1회 발동"))
	elif target is FieldBoss:
		info.name = "왕국 선봉장"
		info.projectile = true
		attacks.assign([FieldBoss.PROJECTILE_DAMAGE,FieldBoss.FLANK_PROJECTILE_DAMAGE])
		for name in ["창 투사체","돌진","측면 사격"]:
			skills.append(skill(name,"공용"))
	elif target is BattalionBattle.Soldier:
		var unit := target as BattalionBattle.Soldier
		var role := unit.field_role
		info.name = (UNDEAD_NAMES if unit.undead else HUMAN_NAMES)[role]
		match role:
			BattalionBattle.Role.SKELETON, BattalionBattle.Role.WARRIOR:
				attacks.append(BattleMelee.attack_power(battle,unit,(3.0 if role==BattalionBattle.Role.WARRIOR or not unit.undead else SkeletonInfantry.POWER)+unit.army_rank*float(ArmyFormation.UPGRADE_STEP[ArmyFormation.WEAK])))
			BattalionBattle.Role.GIANT_SKELETON:
				attacks.append(BattleMelee.attack_power(battle,unit,GiantSkeleton.SWEEP_DAMAGE))
				if unit.skeleton != null:
					skills.append(skill("휩쓸기",cooldown(unit.skeleton.attack_interval)))
			BattalionBattle.Role.SHIELD:
				skills.append(skill("정면 방어","상시"))
			BattalionBattle.Role.RANGED, BattalionBattle.Role.MAGE:
				attacks.append(SoldierFire.power(unit,role==BattalionBattle.Role.MAGE,battle.clock))
				if role==BattalionBattle.Role.MAGE:
					if ((native_mode or not native_row.is_empty()) and "--legacy-mage-projectiles" not in OS.get_cmdline_user_args() and "--historical-director-fixture" not in OS.get_cmdline_user_args()) or "--mage-barrage-preview" in OS.get_cmdline_user_args():
						skills.append(skill("마력탄 · 최대 3기 관통","기본 공격"))
						skills.append(skill("조준 탄막 · 5발 × 3회",cooldown(10.0)))
					elif battle.wards.enabled:
						skills.append(skill("마법 방벽",cooldown(WardPlanner.COOLDOWN)))
			BattalionBattle.Role.CLERIC:
				if unit.undead:
					skills.append(skill("소생",cooldown(GravePriest.COOLDOWN)))
				else:
					skills.append(skill("치료",cooldown(ClericAi.HEAL_COOLDOWN)))
			BattalionBattle.Role.KNIGHT:
				attacks.assign([BattleMelee.attack_power(battle,unit,BattleKnight.WHIRL_POWER),BattleMelee.attack_power(battle,unit,Thrust.POWER)])
				skills.append(skill("찌르기",cooldown(Thrust.COOLDOWN)))
				skills.append(skill("추격 대시",cooldown(PursuitDash.COOLDOWN)))
			BattalionBattle.Role.TRAVELER:
				# Only inspect the civilian roster for a civilian hover, not for soldiers.
				if forest != null and forest.area != null and forest.area.battle == battle:
					for traveler in forest.travelers:
						if traveler.body == unit:
							info.name = TRADE_NAMES[traveler.trade]
							if traveler.melee.power > 0.0:
								attacks.append(BattleMelee.attack_power(battle,unit,traveler.melee.power))
							break
				if village != null and village.area != null and village.area.battle == battle:
					for person in village.civilians:
						if person.body == unit:
							info.name = JOB_NAMES[person.job]
							if person.melee.power > 0.0:
								attacks.append(BattleMelee.attack_power(battle,unit,person.melee.power))
							break
	if not native_row.is_empty() and target is BattalionBattle.Soldier:
		info.hp = native_row[2]
		info.max_hp = native_row[3]
		var unit := target as BattalionBattle.Soldier
		var base: Array[float]=[]
		match unit.field_role:
			BattalionBattle.Role.SKELETON:base.assign([(2.0 if unit.undead else 3.0)+unit.army_rank])
			BattalionBattle.Role.WARRIOR:base.assign([3.0+unit.army_rank])
			BattalionBattle.Role.GIANT_SKELETON:base.assign([4.0])
			BattalionBattle.Role.RANGED:base.assign([1.0+unit.army_rank])
			BattalionBattle.Role.MAGE:base.assign([2.0+unit.army_rank])
			BattalionBattle.Role.KNIGHT:base.assign([7.0,10.0])
		if not base.is_empty():
			attacks.clear()
			for value in base:
				attacks.append(BattalionBattle.unit_base_power(value,unit.team,unit.undead)+float(native_row[5]))
	info.attack = _range(attacks)
	return info

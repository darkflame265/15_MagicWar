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
const JOB_NAMES := ["농부","주민","대장장이","목수","상인","짐꾼","촌장","석공","마구간지기","목동","노인","노파","장보는 주민","물지게꾼","밭일꾼","요리사"]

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
		if not unit.undead and unit.team==1 and not unit.company_name.is_empty():
			info.name=unit.company_name
			info.specialty=unit.specialty
		match role:
			BattalionBattle.Role.SKELETON, BattalionBattle.Role.WARRIOR:
				attacks.append(BattleMelee.attack_power(battle,unit,SkeletonInfantry.strike_power(unit)))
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
						skills.append(skill("교차 탄막 · 5발 × 2회",cooldown(6.0)) if unit.specialty==S.WEAVER else skill("조준 탄막 · 5발 × 3회",cooldown(10.0)))
					elif battle.wards.enabled:
						skills.append(skill("마법 방벽",cooldown(WardPlanner.COOLDOWN)))
			BattalionBattle.Role.CLERIC:
				if unit.undead:
					skills.append(skill("소생",cooldown(GravePriest.COOLDOWN)))
				else:
					skills.append(skill("치료","기본 행동" if native_mode or not native_row.is_empty() else cooldown(ClericAi.HEAL_COOLDOWN)))
				if native_mode or not native_row.is_empty() or battle.priest_escape_duel:
					if unit.team==0 and unit.undead:
						skills.append(skill("불멸",cooldown(BattalionBattle.PRIEST_SELF_REVIVE_DELAY)))
					else:
						skills.append(skill("긴급 탈출",cooldown(BattalionBattle.PRIEST_ESCAPE_COOLDOWN)))
			BattalionBattle.Role.KNIGHT:
				attacks.assign([BattleMelee.attack_power(battle,unit,BattleKnight.WHIRL_POWER),BattleMelee.attack_power(battle,unit,Thrust.POWER)])
				skills.append(skill("쌍격 돌파",cooldown(7.0)) if unit.specialty==S.LANCER else skill("삼연 돌격" if native_mode or not native_row.is_empty() else "찌르기",cooldown(10.0 if native_mode or not native_row.is_empty() else Thrust.COOLDOWN)))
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
		# Use the same class values as the script path, replacing only the
		# mirrored support bonus with the current native snapshot.
		if unit.field_role != BattalionBattle.Role.TRAVELER:
			var adjustment := float(native_row[5]) - unit.support.attack_bonus(battle.clock)
			for i in attacks.size():
				attacks[i] += adjustment
	info.attack = _range(attacks)
	_add_combat_details(info,target,battle,native_row,native_mode or not native_row.is_empty())
	return info

# Shared presentation model for preparation hover and the army codex.
# Keep the legacy inspection fields for diagnostic callers; both production
# views use these categorized actions, never the aggregate damage range.
const R=BattalionBattle.Role
const S=BattalionBattle.Specialty
const BASIC="일반 공격"
const SUPPORT="기본 행동"
const SPECIAL="특수 스킬"
const PASSIVE="패시브"
const PATTERN="공격 패턴"

static func action(group:String,name:String,description:String,metric:="",timing:="",icon:="")->Dictionary:
	return {"group":group,"name":name,"description":description,"metric":metric,"timing":timing,"icon":icon}

static func damage(power:float)->String:
	return "피해 "+CombatHealthView.format_amount(power)

# Native campaign Core::attack_power: no target-dependent guard or absorption.
# Current production import uses attack_scale=1 and attack_rate=1.
static func _power(unit:BattalionBattle.Soldier,battle:BattalionBattle,row:Array,native:bool,kingdom:float,undead:float,offset:=0)->float:
	if not native:
		return BattleMelee.attack_power(battle,unit,kingdom)
	var rank:=unit.army_rank if unit.field_role in [R.SKELETON,R.WARRIOR,R.RANGED,R.MAGE] else 0
	var bonus:=float(row[5]) if row.size()>5 else unit.support.attack_bonus(battle.clock)
	return (undead+floorf(maxi(0,rank+offset)*0.5) if unit.team==0 and unit.undead else kingdom+rank)+bonus

static func action_groups(info:Dictionary)->Array:
	var groups:Array=[]
	for entry in info.get("actions",[]):
		if groups.is_empty() or groups[-1].name!=entry.group:
			groups.append({"name":entry.group,"entries":[]})
		groups[-1].entries.append(entry)
	return groups

static func _add_combat_details(info:Dictionary,target:CombatTarget,battle:BattalionBattle,row:Array,native:bool)->void:
	var actions:Array=[]
	info.actions=actions
	info.faction="아군" if target.team==0 else "적군"
	info.role="전투 유닛"
	info.boss=target is FieldBoss
	info.icon="bolt" if info.boss else "book"
	if target is Mage:
		var t:Dictionary=target.tuning
		info.role="보스 · 마법 공격형"
		var descriptions:=["목표를 조준해 연속 사격","여러 방향에서 중심으로 수렴","주변에 원형 탄막 전개","예고된 경로에 광선 공격","회전하며 지속적으로 탄막 생성","예고 후 마법 검을 발사","십자 범위에 지연 공격","교차하는 탄막을 연속 발사"]
		var powers:=[t.aimed[4],t.convergence[5],t.ring[4],t.beam[4],t.spiral.damage,t.blade.damage,t.cross[3],t.wall[5]]
		for i in LORD_SKILLS.size():
			actions.append(action(PATTERN,LORD_SKILLS[i],descriptions[i],damage(float(powers[i])),"패턴"))
		actions.append(action(SPECIAL,"개인 보호막","공격을 보호막으로 방어한다.","",cooldown(MageShield.cooldown_for(target.phase)),"shield"))
		actions.append(action(PASSIVE,"각성","체력 50%에서 2페이즈로 전환.","","1회"))
		return
	if target is FieldBoss:
		info.role="보스 · 돌격형"
		actions.append(action(PATTERN,"창 투사체","원거리에서 창을 발사한다.",damage(FieldBoss.PROJECTILE_DAMAGE),"패턴"))
		actions.append(action(PATTERN,"돌진","경로의 적에게 돌진한다.",damage(FieldBoss.CHARGE_DAMAGE),"패턴"))
		actions.append(action(PATTERN,"측면 사격","측면에서 투사체로 공격한다.",damage(FieldBoss.FLANK_PROJECTILE_DAMAGE),"패턴"))
		return
	if not target is BattalionBattle.Soldier:return
	var unit:=target as BattalionBattle.Soldier
	var role:=unit.field_role
	info.icon=preload("res://ui/upgrades/run_item_icons.gd").role_icon(role,unit.undead)
	match role:
		R.SKELETON,R.WARRIOR:
			var sword:=role==R.WARRIOR or not unit.undead
			info.role="근접 · 검술" if sword else "근접 · 기본 병력"
			var power:float=_power(unit,battle,row,true,3.0 if sword else 2.0,2.0 if sword else 1.0,1 if sword else 0) if native else info.attack.x
			actions.append(action(BASIC,"검 공격" if sword else "발톱 공격","가까운 적을 공격한다.",damage(power),"간격 "+cooldown(1.0 if sword else 1.25)))
			if native and role==R.WARRIOR and ((unit.team==1 and not unit.undead) or (unit.team==0 and unit.undead)):
				actions.append(action(SPECIAL,"돌진 베기","200px 이내에서 0.5초 준비 후 최대 280px 돌진하여 경로의 적을 벤다.",damage(power),"4초"))
		R.GIANT_SKELETON:
			info.role="근접 · 광역 공격"
			actions.append(action(BASIC,"휩쓸기","전방 범위의 적을 공격한다.",damage(_power(unit,battle,row,true,4.0,2.0) if native else info.attack.x),"간격 "+cooldown(1.85)))
		R.RANGED,R.MAGE:
			var mage:=role==R.MAGE
			info.role="원거리 · 마법 공격" if mage else "원거리 · 지속 공격"
			var modern:=native and "--legacy-mage-projectiles" not in OS.get_cmdline_user_args() and "--historical-director-fixture" not in OS.get_cmdline_user_args() or "--mage-barrage-preview" in OS.get_cmdline_user_args()
			var power:float=_power(unit,battle,row,true,2.0 if mage else 1.0,1.0,0 if mage else -1) if native else info.attack.x
			if unit.specialty==S.TRACKER:
				info.role="모험가 · 기동 사격"
				actions.append(action(BASIC,"그물 사격","0.5초 조준 후 세 방향으로 발사하고 재장전 중 옆으로 이동한다.",damage(power)+" / 발","공격 후 2초"))
			else:
				actions.append(action(BASIC,"마력탄" if mage else "화살 사격","최대 3명의 적을 관통한다." if mage and modern else "원거리에서 적을 공격한다.",damage(power),"공격 후 "+cooldown(SoldierFire.interval(mage))))
			if native and not mage:
				actions.append(action(SPECIAL,"긴급 후방 회피","근접 위협 110px 이내에서 안전한 후방으로 최대 160px 이동. 무적 없음.","",cooldown(7.0),"flight"))
			if mage and modern and unit.specialty==S.WEAVER:
				info.role="모험가 · 거리 유지"
				actions.append(action(SPECIAL,"교차 탄막","적과 거리를 벌리며 5방향으로 두 차례 마력탄을 발사한다.",damage(_power(unit,battle,row,true,1.0,1.0,-1))+" / 발","6초"))
			elif mage and modern:
				actions.append(action(SPECIAL,"조준 탄막","5방향으로 3회 발사한다.",damage(_power(unit,battle,row,true,1.0,1.0,-1))+" / 발","10초"))
			elif mage and battle.wards.enabled:
				actions.append(action(SPECIAL,"방어 장벽","아군을 보호하는 장벽을 설치한다.","",cooldown(WardPlanner.COOLDOWN),"shield"))
		R.CLERIC:
			info.role="지원 · 부활" if unit.undead else "지원 · 치료"
			if unit.undead:
				actions.append(action(SUPPORT,"소생","쓰러진 아군 언데드를 다시 일으킨다.","범위 %dpx"%GravePriest.CAST_RANGE,cooldown(GravePriest.COOLDOWN)))
			else:
				actions.append(action(SUPPORT,"치료","부상병을 지속 치료한다. 범위 %dpx."%ClericAi.HEAL_RANGE,"%s HP/초"%str(ClericAi.HEAL_PER_SECOND),"" if native else cooldown(ClericAi.HEAL_COOLDOWN)))
			if native or battle.priest_escape_duel:
				if unit.team==0 and unit.undead:
					actions.append(action(PASSIVE,"불멸","전사 3초 후 자신의 무덤에서 무제한 자기 부활. 무적 없음.","HP 100%",cooldown(BattalionBattle.PRIEST_SELF_REVIVE_DELAY)))
				else:
					actions.append(action(SPECIAL,"긴급 탈출","피해를 받으면 후방 이동. 기절·고립 시 발동 불가.","180~360px",cooldown(BattalionBattle.PRIEST_ESCAPE_COOLDOWN),"flight"))
		R.KNIGHT:
			info.role="근접 · 돌격"
			actions.append(action(BASIC,"회전 베기","주변 적을 회전하며 공격한다.",damage(_power(unit,battle,row,true,7.0,3.0) if native else info.attack.x),""))
			if native and unit.specialty==S.LANCER:
				info.role="기사단 · 돌파"
				actions.append(action(SPECIAL,"쌍격 돌파","근접 시 회전 베기. 사거리 밖 355px 이내의 적에게 최대 2회 돌격한다.",damage(_power(unit,battle,row,true,10.0,5.0)),"7초"))
			elif native:
				actions.append(action(SPECIAL,"삼연 돌격","300px 이내에서 발동. 멀리 있는 적도 추격해 최대 3회 돌진. 반복 피해 50%, 종료 후 2.5초 휴식.",damage(_power(unit,battle,row,true,10.0,5.0)),cooldown(10.0)))
			else:
				actions.append(action(SPECIAL,"찌르기","300px 이내의 적에게 돌진해 찌른다.",damage(info.attack.y),cooldown(Thrust.COOLDOWN)))
			actions.append(action(SPECIAL,"추격 돌진","멀어진 목표와의 거리를 좁힌다.","",cooldown(PursuitDash.COOLDOWN)))
		R.SHIELD:
			info.role="방어 · 전열 보호"
			actions.append(action(SUPPORT,"전열 보호","앞에서 아군을 보호하고 적의 접근을 막는다."))
			actions.append(action(PASSIVE,"정면 방어","정면 공격 피해 감소 (최소 피해 1).","%d%% 감소"%roundi(BattalionBattle.SHIELD_REDUCTION*100.0),"상시"))
		R.TRAVELER:
			info.role="민간인"
			var power:float=info.attack.x
			if power>0.0:
				actions.append(action(BASIC,"근접 공격","가까운 적에게 저항한다.",damage(power)))
			else:
				actions.append(action(SUPPORT,"민간인","전투원이 아닌 민간인이다."))

extends RefCounted
## Immutable class encyclopedia. No combat objects are inserted into the roster.
const Data=preload("res://ui/combat/unit_inspection_data.gd")
const R=BattalionBattle.Role
const ORDER=[R.SKELETON,R.RANGED,R.SHIELD,R.MAGE,R.CLERIC,R.KNIGHT,R.GIANT_SKELETON,R.WARRIOR]
const NAMES=["스켈레톤","궁수","방패병","마법병","사제","기사","거대 스켈레톤","스켈레톤 전사"]
const TYPES=["근접 · 기본 병력","원거리 · 지속 공격","방어 · 전열 보호","원거리 · 마법 포격","지원 · 부활 / 치료","근접 · 돌격","근접 · 광역 공격","근접 · 검술"]
const ALLY_ATLAS=[SkeletonPose.ATLAS,TroopPose.SKELETON_ARCHER_ATLAS,TroopPose.SKELETON_SHIELD_ATLAS,TroopPose.SKELETON_MAGE_ATLAS,TroopPose.SKELETON_CLERIC_ATLAS,KnightPose.ATLAS,GiantSkeletonPose.ATLAS,SkeletonPose.WARRIOR_ATLAS]
const ALLY_REGION=[Rect2(Vector2.ZERO,SkeletonPose.CELL),Rect2(Vector2(0,TroopPose.ARCHER_IDLE_ROW)*TroopPose.DIRECTIONAL_CELL,TroopPose.DIRECTIONAL_CELL),Rect2(Vector2.ZERO,TroopPose.DIRECTIONAL_CELL),Rect2(Vector2.ZERO,TroopPose.DIRECTIONAL_CELL),Rect2(Vector2.ZERO,TroopPose.DIRECTIONAL_CELL),Rect2(Vector2(0,4)*KnightPose.CELL,KnightPose.CELL),GiantSkeletonPose.PORTRAIT,Rect2(Vector2.ZERO,SkeletonPose.WARRIOR_CELL)]
# The current native renderer uses the royal knight atlas for human swordsmen.
# The giant has no distinct human precursor in the campaign recruitment table.
const HUMAN_ROLES=[R.TRAVELER,R.RANGED,R.SHIELD,R.MAGE,R.CLERIC,R.KNIGHT,-1,R.WARRIOR]
const HUMAN_ATLAS=[CivilianPose.ATLAS,TroopPose.ROYAL_ARCHER_ATLAS,TroopPose.SHIELD_ATLAS,TroopPose.ROYAL_MAGE_ATLAS,TroopPose.ROYAL_CLERIC_ATLAS,KnightPose.ATLAS,null,KnightPose.ATLAS]
const HUMAN_REGION=[Rect2(Vector2.ZERO,CivilianPose.CELL),Rect2(Vector2(0,TroopPose.ARCHER_IDLE_ROW)*TroopPose.DIRECTIONAL_CELL,TroopPose.DIRECTIONAL_CELL),Rect2(Vector2.ZERO,TroopPose.DIRECTIONAL_CELL),Rect2(Vector2.ZERO,TroopPose.DIRECTIONAL_CELL),Rect2(Vector2.ZERO,TroopPose.DIRECTIONAL_CELL),Rect2(Vector2.ZERO,KnightPose.CELL),Rect2(),Rect2(Vector2.ZERO,KnightPose.CELL)]

static func portrait(index:int,human:bool)->Array:
	return [HUMAN_ATLAS[index],HUMAN_REGION[index]] if human else [ALLY_ATLAS[index],ALLY_REGION[index]]

static func _skill_details(role:int,human:bool)->Array:
	match role:
		R.SKELETON:return [["발톱 공격","기본 공격","가까운 적을 연속으로 공격한다."]]
		R.TRAVELER:return [["근접 공격","기본 공격","생전 직업에 따른 근접 공격을 한다."]]
		R.RANGED:return [["화살 사격","기본 공격","원거리에서 적을 지속 공격한다."]]
		R.SHIELD:return [["정면 방어","상시","정면 공격의 피해를 감소시킨다."]]
		R.MAGE:return [["마력탄","기본 공격","최대 3명의 적을 관통한다."],["조준 탄막",Data.cooldown(10.0),"5방향으로 3회 마력탄을 발사한다."]]
		R.CLERIC:
			var first:=["치료","기본 행동","부상병을 초당 3.6 HP씩 치료한다."] if human else ["부활",Data.cooldown(GravePriest.COOLDOWN),"쓰러진 아군 언데드를 다시 일으킨다."]
			return [first,["긴급 탈출",Data.cooldown(BattalionBattle.PRIEST_ESCAPE_COOLDOWN),"피격 직전 안전한 아군 후방으로 순간이동한다."]]
		R.KNIGHT:return [["회전 베기","기본 공격","근접한 적을 베어낸다."],["찌르기",Data.cooldown(Data.Thrust.COOLDOWN),"빠르게 돌진해 적을 찌른다."],["추격 돌진",Data.cooldown(Data.PursuitDash.COOLDOWN),"멀어진 목표와의 거리를 좁힌다."]]
		R.WARRIOR:
			var skills: Array=[["검 공격","기본 공격","근접한 적을 검으로 공격한다."]]
			if human:skills.append(["돌진 베기",Data.cooldown(4.0),"전방으로 돌진하며 경로의 적을 베어낸다."])
			return skills
		R.GIANT_SKELETON:return [["휩쓸기","기본 공격","넓은 범위의 적을 공격한다."]]
	return []

static func profile(index:int,human:bool,battle:BattalionBattle,rank:=0)->Dictionary:
	var role:int=HUMAN_ROLES[index] if human else ORDER[index]
	if role<0:return {}
	# Use the real class calculation and inspection adapter, not cached live
	# HP, per-unit buffs or hand-entered base damage.
	var unit:=BattalionBattle.Soldier.new()
	unit.field_role=role
	unit.team=1 if human else 0
	unit.undead=not human
	unit.army_rank=rank if not human else 0
	unit.max_hp=BattalionBattle.unit_max_health(role,unit.team,unit.undead,unit.army_rank)
	unit.hp=unit.max_hp
	var info:=Data.describe(unit,battle,null,null,[],true)
	if role==R.TRAVELER:
		info.name="민간인"
		info.attack=Vector2.ONE*BattalionBattle.CIVILIAN_ATTACK
	info.skills=_skill_details(role,human)
	info.role="지원 · 치료" if human and role==R.CLERIC else "지원 · 부활" if role==R.CLERIC else "근접 · 민간인" if role==R.TRAVELER else TYPES[index]
	info.rank=unit.army_rank
	return info

static func capture(battle:BattalionBattle,rows:Array,history:Dictionary,ranks:Dictionary)->Array:
	var discovered:=history.duplicate()
	if battle==null:return rows.duplicate(true)
	for squad in battle.squads:
		for unit in squad.soldiers:
			if squad.team==0 and unit.undead:
				discovered[unit.field_role]=true
			elif squad.team==1 and BattalionBattle.RECRUITED_ROLES.has(unit.field_role):
				discovered[BattalionBattle.recruited_role(unit.field_role)]=true
	var result:Array=[]
	for i in ORDER.size():
		var row:Dictionary=rows[i].duplicate()
		row.owned=int(row.live)+int(row.reserve)
		row.discovered=bool(discovered.get(ORDER[i],false))
		row.ally=profile(i,false,battle,int(ranks.get(ORDER[i],0))) if row.discovered else {}
		row.human=profile(i,true,battle) if row.discovered else {}
		result.append(row)
	return result

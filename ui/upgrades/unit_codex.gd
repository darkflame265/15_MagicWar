extends RefCounted
## Immutable class encyclopedia. No combat objects are inserted into the roster.
const Data=preload("res://ui/combat/unit_inspection_data.gd")
const R=BattalionBattle.Role
const ORDER=[R.SKELETON,R.RANGED,R.SHIELD,R.MAGE,R.CLERIC,R.KNIGHT,R.GIANT_SKELETON,R.WARRIOR]
const NAMES=["스켈레톤","궁수","방패병","마법병","사제","기사","거대 스켈레톤","스켈레톤 전사"]
const ALLY_ATLAS=[SkeletonPose.ATLAS,TroopPose.SKELETON_ARCHER_ATLAS,TroopPose.SKELETON_SHIELD_ATLAS,TroopPose.SKELETON_MAGE_ATLAS,TroopPose.SKELETON_CLERIC_ATLAS,KnightPose.ATLAS,GiantSkeletonPose.ATLAS,SkeletonPose.WARRIOR_ATLAS]
const ALLY_REGION=[Rect2(Vector2.ZERO,SkeletonPose.CELL),Rect2(Vector2(0,TroopPose.ARCHER_IDLE_ROW)*TroopPose.DIRECTIONAL_CELL,TroopPose.DIRECTIONAL_CELL),Rect2(Vector2.ZERO,TroopPose.DIRECTIONAL_CELL),Rect2(Vector2.ZERO,TroopPose.DIRECTIONAL_CELL),Rect2(Vector2.ZERO,TroopPose.DIRECTIONAL_CELL),Rect2(Vector2(0,4)*KnightPose.CELL,KnightPose.CELL),GiantSkeletonPose.PORTRAIT,Rect2(Vector2.ZERO,SkeletonPose.WARRIOR_CELL)]
# The current native renderer uses the royal knight atlas for human swordsmen.
# The giant has no distinct human precursor in the campaign recruitment table.
const HUMAN_ROLES=[R.TRAVELER,R.RANGED,R.SHIELD,R.MAGE,R.CLERIC,R.KNIGHT,-1,R.WARRIOR]
const HUMAN_ATLAS=[CivilianPose.ATLAS,TroopPose.ROYAL_ARCHER_ATLAS,TroopPose.SHIELD_ATLAS,TroopPose.ROYAL_MAGE_ATLAS,TroopPose.ROYAL_CLERIC_ATLAS,KnightPose.ATLAS,null,KnightPose.ATLAS]
const HUMAN_REGION=[Rect2(Vector2.ZERO,CivilianPose.CELL),Rect2(Vector2(0,TroopPose.ARCHER_IDLE_ROW)*TroopPose.DIRECTIONAL_CELL,TroopPose.DIRECTIONAL_CELL),Rect2(Vector2.ZERO,TroopPose.DIRECTIONAL_CELL),Rect2(Vector2.ZERO,TroopPose.DIRECTIONAL_CELL),Rect2(Vector2.ZERO,TroopPose.DIRECTIONAL_CELL),Rect2(Vector2.ZERO,KnightPose.CELL),Rect2(),Rect2(Vector2.ZERO,KnightPose.CELL)]

static func portrait(index:int,human:bool)->Array:
	return [HUMAN_ATLAS[index],HUMAN_REGION[index]] if human else [ALLY_ATLAS[index],ALLY_REGION[index]]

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
		Data._add_combat_details(info,unit,battle,[],true)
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

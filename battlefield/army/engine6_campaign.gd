extends Node2D
## Real-map native ownership boundary. The old roster is a dormant stage
## transfer record, NOT a second combat simulation. Import once, export once.
## Unsupported skills/bosses use the explicitly labeled previous engine.
const ATLASES := [SkeletonPose.ATLAS,TroopPose.SHIELD_ATLAS,TroopPose.SKELETON_SHIELD_ATLAS,TroopPose.ROYAL_ARCHER_ATLAS,TroopPose.SKELETON_ARCHER_ATLAS,TroopPose.ROYAL_MAGE_ATLAS,TroopPose.SKELETON_MAGE_ATLAS,TroopPose.ROYAL_CLERIC_ATLAS,TroopPose.SKELETON_CLERIC_ATLAS,GiantSkeletonPose.ATLAS,KnightPose.ATLAS]
var host := IndependentBattleHost.new()
var records: Array[BattalionBattle.Soldier]=[]
var ids_by_unit: Dictionary={}
var valid:=false
var clock_offset:=0.0
var current_clock:=0.0
var counts:=Vector2i.ZERO
var bullet_count:=0
var raising:=false
var player_hp:=0.0
var shield_mana:=0.0
var import_count:=0
var terrain_segment_count:=0
var export_count:=0
var step_count:=0
var event_count:=0
var death_count:=0
var _last_events: Array=[]
var _battle_ref: WeakRef
var _legacy_tick_at_import:=0

func setup(battle: BattalionBattle,point: Vector2,hp: float,radius: float) -> bool:
	if not host.has_method("campaign_sync") or battle.cover==null or hp<=0.0:
		return false
	var ids:=PackedInt64Array()
	var points:=PackedVector2Array()
	var facings:=PackedVector2Array()
	var meta:=PackedFloat64Array()
	for squad in battle.squads:
		for unit in squad.soldiers:
			if unit.field_role==BattalionBattle.Role.TRAVELER or unit.deployment_pending or unit.resurrection_pending or unit.max_hp<=0.0:
				return false
			var id:=records.size()+1
			records.append(unit)
			ids_by_unit[unit]=id
			ids.append(id)
			points.append(unit.position)
			facings.append(unit.skeleton.facing if unit.skeleton!=null else squad.facing)
			var guard_squad: int = -1
			var guard_offset := Vector2.ZERO
			if squad.sentry != null and squad.sentry.protects != null:
				guard_squad = battle.squads.find(squad.sentry.protects)
				guard_offset = squad.sentry.offset
			meta.append_array(PackedFloat64Array([unit.team,unit.field_role,unit.squad_index,unit.formation_index,int(unit.undead),unit.max_hp,unit.hit_radius,unit.hp,int(unit.active),unit.item_attack_multiplier,guard_squad,guard_offset.x,guard_offset.y,unit.army_rank,(battle.item_global_speed if unit.team==0 and unit.undead else 1.0),squad.escort,squad.rear_depth]))
	if records.is_empty() or not host.setup(ids,points,facings,meta,battle.field,false,false,true,true):
		return false
	var edges:=PackedVector2Array()
	# FormationCover already registers footprint edges as ruins.
	for wall in battle.cover.ruins:
		edges.append_array(wall.points)
	if not host.configure_terrain(edges,true,true,true):
		return false
	terrain_segment_count=edges.size()/2
	if not host.campaign_landing_footprints(battle.cover.solid_footprints):
		return false
	if not host.campaign_resurrection_items(battle.item_resurrection_speed,battle.item_resurrection_haste):
		return false
	var textures: Array[RID]=[]
	for atlas: Texture2D in ATLASES:
		textures.append(atlas.get_rid())
	textures.append(BulletField.projectile_atlas().get_rid())
	if not host.configure_render(get_canvas_item(),textures):
		return false
	if not host.campaign_player_init(point,hp,radius):
		return false
	if not host.campaign_set_pursuit(battle.pursuit_enabled):
		return false
	clock_offset=battle.clock
	current_clock=battle.clock
	player_hp=hp
	host.campaign_sync()
	_sync_frame()
	import_count+=1
	_battle_ref=weakref(battle)
	_legacy_tick_at_import=battle._tick
	valid=true
	return true

func _sync_frame() -> void:
	var frame: Dictionary=host.frame_info()
	current_clock=clock_offset+float(frame.get("clock",0.0))
	counts=Vector2i(int(frame.get("allies",0)),int(frame.get("enemies",0)))
	bullet_count=int(frame.get("bullets",0))
	raising=bool(frame.get("raising",false))
	shield_mana=float(frame.get("shield_mana",0.0))
	var hp:=float(frame.get("player_hp",-1.0))
	if hp>=0.0:
		player_hp=hp

func update_item_stats(battle: BattalionBattle,point: Vector2,hp: float,radius: float) -> void:
	if not valid:
		return
	for unit in records:
		if unit.team==0 and unit.undead:
			host.campaign_unit_stats(ids_by_unit[unit],unit.max_hp,unit.item_attack_multiplier,battle.item_global_speed,unit.army_rank)
	host.campaign_resurrection_items(battle.item_resurrection_speed,battle.item_resurrection_haste)
	host.campaign_player_init(point,hp,radius)

func fire(point: Vector2,axis: Vector2,damage: float) -> bool:
	return valid and host.campaign_player_shot(point,axis,damage)

func weapon(type: int,point: Vector2,axis: Vector2,damage: float,speed: float,life: float,width: float=0.0) -> bool:
	return valid and host.campaign_player_weapon(type,point,axis,damage,speed,life,width)

func configure_shield(radius: float,mana: float) -> bool:
	return valid and host.campaign_player_shield(radius,mana)

func advance(point: Vector2,radius: float,protected: bool,dash_time: float=0.0) -> bool:
	if not valid or not host.campaign_player_body(point,radius,protected,dash_time) or not host.request_tick():
		return false
	step_count+=1
	host.campaign_sync()
	_sync_frame()
	_last_events=host.campaign_events()
	event_count+=_last_events.size()
	return true

func take_events() -> Array:
	var events:=_last_events
	_last_events=[]
	return events

func record_for(id: int) -> BattalionBattle.Soldier:
	return records[id-1] if id>0 and id<=records.size() else null

# Only the at-most-two marked rare loot carriers need a live render pose.
# No full roster projection is performed during combat.
func sync_loot(carriers: Array[BattalionBattle.Soldier]) -> void:
	for unit in carriers:
		var id: int=ids_by_unit.get(unit,0)
		if id<=0:
			continue
		var row: Array=host.campaign_unit(id)
		if row.size()!=6:
			continue
		unit.previous=unit.position
		unit.position=row[1]
		unit.hp=row[4]
		unit.active=row[5]

func present(fraction: float) -> void:
	if valid:
		host.present(fraction,true)

func handoff(battle: BattalionBattle) -> bool:
	if not valid:
		return false
	host.campaign_sync()
	var roster: Array=host.campaign_roster()
	if roster.size()!=records.size():
		return false
	# Export at the stage boundary ONLY. Native owns all HP/poses until here.
	for row: Array in roster:
		var unit:=record_for(row[0])
		if unit==null:
			return false
		unit.position=row[1]
		unit.previous=unit.position
		unit.velocity=row[2]
		unit.hp=row[4]
		# Fallen undead remain deployed graves. Living units still rising
		# must finish their original timer in the legacy victory phase.
		unit.active=bool(row[5]) or (unit.hp<=0.0 and unit.team==0 and unit.undead and is_finite(unit.last_damage_at))
		if unit.hp>0.0 and not unit.active and not battle._rising.has(unit):
			battle._rising.append(unit)
		if unit.skeleton!=null:
			unit.skeleton.facing=row[3]
			unit.skeleton.interrupt_attack()
		if unit.field_role==BattalionBattle.Role.SHIELD:
			unit.guard_facing=row[3]
	battle.clock=current_clock
	battle.counts=counts
	for squad in battle.squads:
		squad.count=0
		for unit in squad.soldiers:
			if unit.hp>0.0:
				squad.count+=1
		squad.center=battle._live_center(squad)
	export_count+=1
	return true

func statistics() -> Dictionary:
	var result: Dictionary=host.statistics()
	result["imports"]=import_count
	result["terrain_segments"]=terrain_segment_count
	result["exports"]=export_count
	result["script_steps"]=step_count
	result["script_events"]=event_count
	result["script_deaths"]=death_count
	result["roster_size"]=records.size()
	var battle: BattalionBattle=_battle_ref.get_ref() as BattalionBattle if _battle_ref!=null else null
	result["legacy_ai_ticks"]=battle._tick-_legacy_tick_at_import if battle!=null else -1
	return result

func shutdown() -> void:
	valid=false
	host.shutdown()
	records.clear()
	ids_by_unit.clear()
	_last_events.clear()
	hide()

func _exit_tree() -> void:
	host.shutdown()

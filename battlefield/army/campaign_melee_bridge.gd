extends RefCounted
# One battle-wide native melee phase, no per-squad native call and no
# parallel legacy AI execution for accepted bodies.
const STRIKE:=5
const APPROACH:=8
const LUNGE:=4
const CHASE:=7
const STOP:=10
const WINDUP_STOP:=3
const CONTACT:=6
var enabled:=false
var _world=null
var _slots: Dictionary[int,int]={}
var _revisions: Dictionary[int,int]={}
var _brain_ids: Dictionary[int,int]={}
var handled: Dictionary={}
var fallbacks:=0
var impacts:=0
var moved:=0
var _actors: Array[BattalionBattle.Soldier]=[]
var _targets: Array[CombatTarget]=[]
var _ids:=PackedInt32Array()
var _poses:=PackedVector4Array()
var _target_poses:=PackedVector4Array()
var _goals:=PackedVector2Array()
var _pushes:=PackedVector2Array()
var _parameters:=PackedVector4Array()
var _patch_config:=PackedFloat64Array()
var _flags:=PackedInt32Array()
var _patch_slots:=PackedInt32Array()
var _patch_facing:=PackedVector2Array()
var _patch_times:=PackedFloat64Array()
var _patch_lunge:=PackedInt32Array()
var _dirty_ids:=PackedInt64Array()
var _dirty_revisions:=PackedInt64Array()
var _dirty_brains:=PackedInt64Array()

func clear() -> void:
	handled.clear()
	_slots.clear()
	_revisions.clear()
	_brain_ids.clear()
	_reset_packet()
	if _world!=null:
		_world.clear()

func _reset_packet() -> void:
	_actors.clear()
	_targets.clear()
	_ids.clear()
	_poses.clear()
	_target_poses.clear()
	_goals.clear()
	_pushes.clear()
	_parameters.clear()
	_flags.clear()
	_patch_slots.clear()
	_patch_facing.clear()
	_patch_times.clear()
	_patch_lunge.clear()
	_patch_config.clear()
	_dirty_ids.clear()
	_dirty_revisions.clear()
	_dirty_brains.clear()

func statistics() -> Dictionary:
	var result: Dictionary=_world.statistics() if _world!=null else {}
	result["enabled"]=enabled
	result["fallbacks"]=fallbacks
	result["applied_strikes"]=impacts
	result["applied_moves"]=moved
	return result

func advance(battle: BattalionBattle,delta: float) -> void:
	handled.clear()
	_reset_packet()
	if not enabled or battle._prologue or battle.cover==null or battle.individual.use_native_army or battle.individual.use_target_grid:
		return
	if _world==null:
		_world=ClassDB.instantiate("CampaignMeleeWorld")
	if _world==null:
		return
	var terrain: bool=not battle.cover.ruins.is_empty() or not battle.cover.solid_footprints.is_empty()
	var screen: bool=not battle.cover.barriers.walls.is_empty()
	for squad in battle.squads:
		if squad.role!=BattalionBattle.Role.SKELETON or squad.count<=0:
			continue
		for unit in squad.soldiers:
			if not unit.active or unit.hp<=0.0 or unit.deployment_pending or unit.skeleton==null:
				continue
			# Urgent boss avoidance and explicit exceptional movement stay
			# synchronous. The fallback's revision patches the native brain.
			if battle.boss_army_combat and unit.team==0 and battle.boss_target!=null and battle.director.boss_escape(battle,unit).is_finite():
				fallbacks+=1
				continue
			if battle.field.size.x<=2.0*(maxf(24.0,unit.movement_clearance)+1.0) or battle.field.size.y<=2.0*(maxf(24.0,unit.movement_clearance)+1.0):
				fallbacks+=1
				continue
			var brain:=unit.skeleton
			var stunned:=battle.clock<maxf(unit.stun_until,unit.blink_until)
			var ordinary:=not stunned and brain.swing_at==-INF and battle.clock>=brain.strike_until
			var target: CombatTarget=battle.director.target_for(unit) if ordinary else (brain._target.get_ref() as CombatTarget if brain._target!=null else null)
			var valid: bool=target!=null and (ordinary or (target.can_be_targeted_by(unit.team) and (not target is BattalionBattle.Soldier or not target.deployment_pending)))
			var reach:=brain._contact_reach(unit,target) if valid else 0.0
			var near: bool=ordinary and valid and (terrain or screen) and unit.position.distance_squared_to(target.position)<=reach*reach
			var screened: bool=near and screen and battle.cover.screened(unit.position,target.position,target.team)
			var goal:=unit.position
			if ordinary and valid and (not near or screened):
				goal=battle.director.goal_for(battle,unit,target,reach)
				if terrain:
					goal=battle.director.waypoint_for(battle,unit,goal)
			var id:=unit.get_instance_id()
			var slot: int=_slots.get(id,-1)
			if slot<0:
				slot=_slots.size()
				_slots[id]=slot
			var rev:=brain.native_revision
			var brain_id:=brain.get_instance_id()
			if _revisions.get(id,-1)!=rev or _brain_ids.get(id,-1)!=brain_id:
				_patch_slots.append(slot)
				_patch_facing.append(brain.facing)
				_patch_times.append(brain.swing_at)
				_patch_times.append(brain.ready_at)
				_patch_times.append(brain.strike_until)
				_patch_lunge.append(int(brain._lunging))
				_patch_config.append(brain.hand_reach)
				_patch_config.append(brain.speed)
				_patch_config.append(brain.windup_time)
				_patch_config.append(brain.recovery_time)
				_patch_config.append(brain.attack_interval)
				_patch_config.append(brain.contact_dot)
				_patch_config.append(brain.lunge_time)
				_patch_config.append(unit.movement_clearance)
				_dirty_ids.append(id)
				_dirty_revisions.append(rev)
				_dirty_brains.append(brain_id)
			_actors.append(unit)
			_targets.append(target)
			_ids.append(slot)
			_poses.append(Vector4(unit.position.x,unit.position.y,unit.velocity.x,unit.velocity.y))
			var tp:=target.position if valid else Vector2.ZERO
			var tv: Vector2=target.velocity if valid and target is BattalionBattle.Soldier else Vector2.ZERO
			_target_poses.append(Vector4(tp.x,tp.y,tv.x,tv.y))
			_goals.append(goal)
			_pushes.append((unit.push*2.5).limit_length(62.0))
			_parameters.append(Vector4(unit.hit_radius,target.hit_radius if valid else 0.0,unit.movement_factor(battle.clock),battle.item_attack_speed(unit)))
			_flags.append(int(valid)|(2 if stunned else 0)|(4 if screened else 0)|(8 if terrain else 0))
	if _actors.is_empty():
		return
	var packet: Array=_world.step(_ids,_poses,_target_poses,_goals,_pushes,_parameters,_flags,_patch_slots,_patch_facing,_patch_times,_patch_lunge,_patch_config,battle.field,battle.clock,delta)
	if packet.size()!=4:
		fallbacks+=_actors.size()
		_revisions.clear()
		_brain_ids.clear()
		_world.clear()
		return
	for i in _dirty_ids.size():
		_revisions[_dirty_ids[i]]=_dirty_revisions[i]
		_brain_ids[_dirty_ids[i]]=_dirty_brains[i]
	var motion: PackedVector4Array=packet[0]
	var dirs: PackedVector2Array=packet[1]
	var times: PackedFloat64Array=packet[2]
	var actions: PackedInt32Array=packet[3]
	# First project simultaneous movement; then commit due strike events
	# against current HP and exact contact. The authoritative callbacks
	# handle guard, support absorption, player damage, death and reward.
	for i in _actors.size():
		var unit:=_actors[i]
		var brain:=unit.skeleton
		var target:=_targets[i]
		var action:=actions[i]&15
		handled[unit]=true
		unit.previous=unit.position
		var pose:=motion[i]
		unit.velocity=Vector2(pose.z,pose.w)
		if action==APPROACH or action==LUNGE or action==CHASE:
			if terrain:
				battle.move_unit_step(unit,delta)
			else:
				unit.position=Vector2(pose.x,pose.y)
				unit.travel.stationary_position=Vector2.INF
			moved+=1
		brain.facing=dirs[i]
		if action==APPROACH and unit.velocity.length_squared()>900.0:
			brain.facing=unit.velocity.normalized()
			if not brain.facing.is_equal_approx(dirs[i]):
				brain.mark_native_dirty()
		if action==APPROACH or action==CONTACT or action==CHASE or action==STOP:
			var old:=brain._target.get_ref() as CombatTarget if brain._target!=null else null
			if old!=target:
				brain._target=weakref(target) if target!=null else null
			brain._goal=_goals[i]
		if action==STOP or action==STRIKE or action==WINDUP_STOP or (action==CONTACT and unit.velocity==Vector2.ZERO):
			brain._goal=unit.position
			brain._planned_target_position=Vector2.INF
			battle.skeleton_approaches.reserve(battle.clock,unit,unit.position)
		brain.swing_at=times[i*3]
		brain.ready_at=times[i*3+1]
		brain.strike_until=times[i*3+2]
		brain._lunging=(actions[i]&16)!=0
	for i in _actors.size():
		if (actions[i]&15)!=STRIKE:
			continue
		var unit:=_actors[i]
		if unit.active and unit.hp>0.0:
			unit.skeleton._resolve_swing(battle,unit,_targets[i])
			impacts+=1
	_reset_packet()

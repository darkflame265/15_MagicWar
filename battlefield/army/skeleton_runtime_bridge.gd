extends RefCounted
## Native state transitions on open fields. Replanning, obstacle maps and
## irreversible gameplay effects use the exact old code in original order.
## A native run ends at the first strike, so later targets see live HP.
const STRIKE := 5
const APPROACH := 8
var enabled := false
var shadow := false
var threaded := false
var native_planned := false
var resident_brains := false
var _resident_revision: Dictionary[int,int] = {}
var _resident_brain_id: Dictionary[int,int] = {}
var _runtime_storage: SkeletonRuntime
var runtime: SkeletonRuntime:
	get:
		if _runtime_storage==null:
			_runtime_storage=SkeletonRuntime.new()
		return _runtime_storage
var comparisons := 0
var mismatches := 0
var replans := 0
var fallbacks := 0
var strike_events := 0
var measure_bridge := false
var pack_usec := 0
var call_usec := 0
var apply_usec := 0
var scan_usec := 0
var roster_usec := 0
var planning_usec := 0
var _positions := PackedVector2Array()
var _eligible := PackedInt32Array()
var _ids := PackedInt64Array()
var _slots := PackedInt32Array()
var _vectors := PackedVector2Array()
var _scalars := PackedFloat64Array()
var _brain_vectors := PackedVector2Array()
var _brain_scalars := PackedFloat64Array()
var _flags := PackedInt32Array()
var _members: Array[BattalionBattle.Soldier] = []
var _targets: Array[CombatTarget] = []

func begin_tick() -> void:
	if enabled:
		runtime.begin_tick()

func end_tick() -> void:
	if enabled:
		runtime.publish_tick()

func advance_squad(battle: BattalionBattle, order: BattalionBattle.Squad, delta: float) -> bool:
	if not enabled or order.role != BattalionBattle.Role.SKELETON or battle.boss_target != null or battle._collect_legion_motion or battle.individual.use_native_army or battle.individual.use_target_grid or battle.individual.use_squad_motion or battle.cover == null or not battle.cover.use_empty_navigation or not battle.cover.ruins.is_empty() or not battle.cover.solid_footprints.is_empty():
		return false
	var roster_started := Time.get_ticks_usec() if measure_bridge else 0
	var n := order.soldiers.size()
	_positions.resize(n)
	_eligible.resize(n)
	for i in n:
		var unit := order.soldiers[i]
		_positions[i] = unit.position
		_eligible[i] = int(unit.hp > 0.0 and not unit.deployment_pending)
	if not runtime.begin_squad(_positions,_eligible):
		return false
	if measure_bridge:
		roster_usec += Time.get_ticks_usec()-roster_started
	var first := 0
	while first < n:
		_ids.clear()
		_slots.clear()
		_vectors.clear()
		_scalars.clear()
		_brain_vectors.clear()
		_brain_scalars.clear()
		_flags.clear()
		_members.clear()
		_targets.clear()
		var end := first
		var scan_started := Time.get_ticks_usec() if measure_bridge else 0
		while end < n:
			var unit := order.soldiers[end]
			if unit.deployment_pending or unit.skeleton == null or unit.hp <= 0.0 or not unit.active:
				break
			var brain := unit.skeleton
			var target := brain._target.get_ref() as CombatTarget if brain._target != null else null
			var stunned := battle.clock < maxf(unit.stun_until,unit.blink_until)
			var target_valid := target != null and target.can_be_targeted_by(unit.team)
			var ordinary := not stunned and brain.swing_at == -INF and battle.clock >= brain.strike_until
			if ordinary and (battle.clock >= brain._next_plan or not target_valid):
				break
			if ordinary and not brain._goal.is_finite():
				break
			if battle.field.size.x <= 2.0*(maxf(24.0,unit.movement_clearance)+1.0) or battle.field.size.y <= 2.0*(maxf(24.0,unit.movement_clearance)+1.0):
				break
			var screened := false
			if ordinary and target != null:
				var reach := brain._contact_reach(unit,target)
				if unit.position.distance_squared_to(target.position) <= reach*reach:
					screened = battle.cover.screened(unit.position,target.position,target.team)
			_pack(battle,unit,target,target_valid,stunned,screened,end,false)
			end += 1
			if not stunned and brain.swing_at != -INF and battle.clock >= brain.swing_at:
				break
		if measure_bridge:
			scan_usec += Time.get_ticks_usec()-scan_started
		if end > first and _run(battle,delta):
			first = end
			continue
		if end == first and native_planned and _advance_replan(battle,order.soldiers[first],first,delta):
			first += 1
			continue
		# The old planner retains exact reservation, interception and cover
		# decisions. No native state is applied for an unsuccessful packet.
		var unit := order.soldiers[first]
		if not unit.deployment_pending and unit.skeleton != null:
			if unit.hp > 0.0 and unit.active:
				if unit.skeleton.needs_target_plan(battle.clock,unit):
					replans += 1
				else:
					fallbacks += 1
			unit.skeleton.advance(battle,unit,delta)
		runtime.patch(first,unit.position,unit.hp > 0.0 and not unit.deployment_pending)
		first += 1
	return true

func _advance_replan(battle: BattalionBattle, unit: BattalionBattle.Soldier, slot: int, delta: float) -> bool:
	if unit.deployment_pending or unit.skeleton == null or unit.hp <= 0.0 or not unit.active:
		return false
	var brain := unit.skeleton
	if not brain.needs_target_plan(battle.clock,unit) or battle.field.size.x <= 2.0*(maxf(24.0,unit.movement_clearance)+1.0) or battle.field.size.y <= 2.0*(maxf(24.0,unit.movement_clearance)+1.0):
		return false
	unit.previous = unit.position
	var target := brain._target.get_ref() as CombatTarget if brain._target != null else null
	var plan_started := Time.get_ticks_usec() if measure_bridge else 0
	target = brain.plan_target(battle,unit,target)
	if measure_bridge:
		planning_usec += Time.get_ticks_usec()-plan_started
	replans += 1
	var screened := false
	if target != null:
		var reach := brain._contact_reach(unit,target)
		if unit.position.distance_squared_to(target.position) <= reach*reach:
			screened = battle.cover.screened(unit.position,target.position,target.team)
	_pack(battle,unit,target,target != null and target.can_be_targeted_by(unit.team),false,screened,slot,true)
	if not _run(battle,delta):
		brain.advance_planned(battle,unit,target,delta)
		runtime.patch(slot,unit.position,unit.hp > 0.0 and not unit.deployment_pending)
		fallbacks += 1
	return true

func _pack(battle: BattalionBattle, unit: BattalionBattle.Soldier, target: CombatTarget, valid: bool, stunned: bool, screened: bool, slot: int, after_plan: bool) -> void:
	var pack_started := Time.get_ticks_usec() if measure_bridge else 0
	var brain := unit.skeleton
	var travel := brain._travel
	var soldier := target as BattalionBattle.Soldier
	var velocity := soldier.velocity if soldier != null else Vector2.ZERO
	var id := unit.get_instance_id()
	var reuse: bool = resident_brains and _resident_revision.get(id,-1) == brain.native_revision and _resident_brain_id.get(id,-1) == brain.get_instance_id()
	_ids.append(id)
	_slots.append(slot)
	_members.append(unit)
	_targets.append(target)
	_vectors.append(unit.previous)
	_vectors.append(unit.velocity)
	_vectors.append(target.position if target != null else Vector2.ZERO)
	if not reuse:
		_brain_vectors.append(brain.facing)
		_brain_vectors.append(brain._goal)
		_brain_vectors.append(brain._planned_target_position)
		_brain_vectors.append(travel.waypoint)
		_brain_vectors.append(travel.blocked)
		_brain_scalars.append(brain.swing_at)
		_brain_scalars.append(brain.ready_at)
		_brain_scalars.append(brain.strike_until)
		_brain_scalars.append(brain._next_plan)
		_brain_scalars.append(travel.best_gap)
		_brain_scalars.append(travel.progress_at)
		_brain_scalars.append(travel.retry_at)
	_scalars.append(velocity.x)
	_scalars.append(velocity.y)
	_scalars.append(unit.hit_radius)
	_scalars.append(target.hit_radius if target != null else 0.0)
	_scalars.append(brain.hand_reach)
	_scalars.append(brain.speed)
	_scalars.append(unit.movement_factor(battle.clock))
	_scalars.append(1.0)
	_scalars.append(brain.windup_time)
	_scalars.append(brain.recovery_time)
	_scalars.append(brain.attack_interval)
	_scalars.append(brain.contact_dot)
	_scalars.append(brain.lunge_time)
	_scalars.append(unit.movement_clearance)
	_scalars.append(brain.spacing)
	_flags.append(1 | (2 if stunned else 0) | (4 if target != null else 0) | (8 if valid else 0) | (16 if brain._lunging else 0) | (32 if screened else 0) | (64 if after_plan else 0) | (128 if reuse else 0))
	if measure_bridge:
		pack_usec += Time.get_ticks_usec()-pack_started

func _run(battle: BattalionBattle, delta: float) -> bool:
	var call_started := Time.get_ticks_usec() if measure_bridge else 0
	var packet: Array = runtime.step(_ids,_slots,_vectors,_scalars,_brain_vectors,_brain_scalars,_flags,battle.field,battle.clock,delta,threaded)
	if measure_bridge:
		call_usec += Time.get_ticks_usec()-call_started
	var apply_started := Time.get_ticks_usec() if measure_bridge else 0
	var n := _members.size()
	if packet.size() != 3 or packet[0].size() != n*8 or packet[1].size() != n*7 or packet[2].size() != n:
		for i in n:
			_resident_revision.erase(_ids[i])
			_resident_brain_id.erase(_ids[i])
			var member := _members[i]
			runtime.patch(_slots[i],member.position,member.hp > 0.0 and not member.deployment_pending)
		return false
	var vectors: PackedVector2Array = packet[0]
	var times: PackedFloat64Array = packet[1]
	var flags: PackedInt32Array = packet[2]
	for i in n:
		var unit := _members[i]
		var brain := unit.skeleton
		var k := i*8
		var j := i*7
		var action := flags[i] & 15
		if shadow:
			if (_flags[i] & 64) != 0:
				brain.advance_planned(battle,unit,_targets[i],delta)
			else:
				brain.advance(battle,unit,delta)
			comparisons += 1
			var same := _same_vector(unit.previous,vectors[k]) and _same_vector(unit.position,vectors[k+1]) and _same_vector(unit.velocity,vectors[k+2]) and _same_vector(brain.facing,vectors[k+3]) and _same_vector(brain._goal,vectors[k+4]) and _same_vector(brain._planned_target_position,vectors[k+5]) and _same_vector(brain._travel.waypoint,vectors[k+6]) and _same_vector(brain._travel.blocked,vectors[k+7])
			same = same and _same_number(brain.swing_at,times[j]) and _same_number(brain.ready_at,times[j+1]) and _same_number(brain.strike_until,times[j+2]) and _same_number(brain._next_plan,times[j+3]) and _same_number(brain._travel.best_gap,times[j+4]) and _same_number(brain._travel.progress_at,times[j+5]) and _same_number(brain._travel.retry_at,times[j+6]) and brain._lunging == ((flags[i] & 16) != 0)
			if (flags[i] & 64) != 0:
				var margin := Vector2.ONE*(maxf(24.0,unit.movement_clearance)+1.0)
				var expected_waypoint := vectors[k+4].clamp(battle.field.position+margin,battle.field.end-margin)
				same = same and unit.travel.next_step.is_equal_approx(expected_waypoint) and unit.travel.route_state == FormationCover.RouteState.DIRECT
			if (flags[i] & 128) != 0:
				same = same and unit.travel.contact.is_equal_approx(unit.position) and unit.travel.contact_at == battle.clock
			if not same:
				mismatches += 1
				_resident_revision.erase(_ids[i])
				_resident_brain_id.erase(_ids[i])
			else:
				_resident_revision[_ids[i]] = brain.native_revision
				_resident_brain_id[_ids[i]] = brain.get_instance_id()
			runtime.patch(_slots[i],unit.position,unit.hp > 0.0 and not unit.deployment_pending)
			continue
		unit.previous = vectors[k]
		unit.position = vectors[k+1]
		unit.velocity = vectors[k+2]
		brain.facing = vectors[k+3]
		brain._goal = vectors[k+4]
		brain._planned_target_position = vectors[k+5]
		if (flags[i] & 32) != 0:
			battle.skeleton_approaches.reserve(battle.clock,unit,brain._goal)
		if action == STRIKE:
			brain._resolve_swing(battle,unit,_targets[i])
			strike_events += 1
		brain.swing_at = times[j]
		brain.ready_at = times[j+1]
		brain.strike_until = times[j+2]
		brain._next_plan = times[j+3]
		brain._lunging = (flags[i] & 16) != 0
		brain._travel.waypoint = vectors[k+6]
		brain._travel.blocked = vectors[k+7]
		brain._travel.best_gap = times[j+4]
		brain._travel.progress_at = times[j+5]
		brain._travel.retry_at = times[j+6]
		if (flags[i] & 64) != 0:
			var margin := Vector2.ONE*(maxf(24.0,unit.movement_clearance)+1.0)
			var waypoint := brain._goal.clamp(battle.field.position+margin,battle.field.end-margin)
			unit.travel.destination = waypoint
			unit.travel.checked_at = battle.clock
			unit.travel.path.clear()
			unit.travel.search = null
			unit.travel.progress_at = -INF
			unit.travel.record_step(waypoint,FormationCover.RouteState.DIRECT)
		if (flags[i] & 128) != 0:
			unit.travel.contact = unit.position
			unit.travel.contact_at = battle.clock
		_resident_revision[_ids[i]] = brain.native_revision
		_resident_brain_id[_ids[i]] = brain.get_instance_id()
		brain.native_pose_clock = battle.clock
		brain.native_pose_revision = brain.native_revision
	if measure_bridge:
		apply_usec += Time.get_ticks_usec()-apply_started
	return true

static func _same_number(a: float,b: float) -> bool:
	return a == b or (is_finite(a) and is_finite(b) and is_equal_approx(a,b))

static func _same_vector(a: Vector2,b: Vector2) -> bool:
	return _same_number(a.x,b.x) and _same_number(a.y,b.y)

func statistics() -> Dictionary:
	var result := runtime.statistics()
	result["comparisons"] = comparisons
	result["mismatches"] = mismatches
	result["replans"] = replans
	result["fallbacks"] = fallbacks
	result["strike_events"] = strike_events
	result["bridge_pack_usec"] = pack_usec
	result["bridge_call_usec"] = call_usec
	result["bridge_apply_usec"] = apply_usec
	result["bridge_scan_including_pack_usec"] = scan_usec
	result["bridge_roster_usec"] = roster_usec
	result["bridge_planning_usec"] = planning_usec
	return result

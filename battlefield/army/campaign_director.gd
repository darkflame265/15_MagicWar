extends RefCounted
# The campaign owns all HP, bodies, projectiles and events. This is only
# an opt-in command producer; never runs an independent combat simulation.
var enabled := false
var execution_enabled := false
var resident_enabled := false
var _resident = null
var _resident_slots: Dictionary = {}
var _resident_pose := PackedVector4Array()
var _resident_deadline := PackedFloat64Array()
var _step_slots := PackedInt32Array()
var _patch_slots := PackedInt32Array()
var _patch_pose := PackedVector4Array()
var _timer_slots := PackedInt32Array()
var _timer_values := PackedFloat64Array()
var _timer_ready := PackedInt32Array()
var _fire_move_indices := PackedInt32Array()
var _resident_next_event := -INF
var idle_skips := 0
var resident_fallbacks := 0
var resident_cooldown_skips := 0
var _last_target_revision := -1

var flow_enabled := true
var spacing_enabled := true
var batch_enabled := true
var _flow_waypoints: Dictionary = {}
var _flow_revision := -1
var _flow_edges := PackedVector2Array()
var _spacing_next := -INF
var _spacing_units: Array[BattalionBattle.Soldier] = []
var _spacing_points := PackedVector2Array()
var _moving: Array[BattalionBattle.Soldier] = []
var _positions := PackedVector2Array()
var _velocities := PackedVector2Array()
var _requests := PackedVector4Array()
var _separation := PackedVector2Array()
var _fire_units: Array[BattalionBattle.Soldier] = []
var _fire_targets: Array[CombatTarget] = []
var _fire_reaches := PackedFloat64Array()
var flow_queries := 0
var flow_hits := 0
var flow_fallbacks := 0
var spacing_batches := 0
var movement_batches := 0
var moved_units := 0
var fire_skips := 0
var collecting := false
var _terrain_empty := false

var orders: Dictionary = {}
var updates := 0
var commands := 0
var _incoming: Dictionary = {}
var _hazard_cells: Dictionary = {}
var _hazard_tick := -1
var _next := -INF
var _native_ok := ClassDB.class_has_method("BulletSimulation","campaign_director_plan")

func clear() -> void:
	orders.clear()
	_incoming.clear()
	_hazard_cells.clear()
	_hazard_tick=-1
	_next=-INF
	_flow_waypoints.clear()
	_flow_revision=-1
	_flow_edges.clear()
	_spacing_next=-INF
	_spacing_units.clear()
	_spacing_points.clear()
	_reset_requests()
	collecting=false
	_resident_slots.clear()
	_resident_pose.clear()
	_resident_deadline.clear()
	_resident_next_event=-INF
	_last_target_revision=-1
	if _resident!=null:
		_resident.clear()

func prepare(battle: BattalionBattle, bullets: BulletField) -> void:
	if not enabled:
		return
	# Death/revival/team change invalidates a cached plan. Keep the regular
	# 10Hz schedule for other tactical changes (not HP changes alone).
	var revision:=CombatTarget.targetability_revision
	if battle.clock < _next and (not resident_enabled or revision==_last_target_revision or battle.clock<_resident_next_event):
		return
	_last_target_revision=revision
	_next = battle.clock+0.1
	_resident_next_event=battle.clock+0.05
	orders.clear()
	_incoming.clear()
	if not _native_ok:
		return
	var bodies: Array[CombatTarget] = []
	var positions := PackedVector2Array()
	var meta := PackedVector4Array()
	for squad in battle.squads:
		for unit in squad.soldiers:
			if unit.deployment_pending or unit.field_role==BattalionBattle.Role.TRAVELER:
				continue
			var flags := 0
			if unit.active and unit.hp>0.0:
				flags=1
				if unit.field_role!=BattalionBattle.Role.SENTRY:
					flags|=2
				if unit.hp<unit.max_hp and not battle.clerics.reservations.has(unit) and battle.clock>=unit.blink_until:
					flags|=4
				if unit.heal_patient!=null or unit.grave_target!=null:
					flags|=32
			elif battle.has_grave(unit) and not battle.grave_priests._reservations.has(unit):
				flags=8
			if flags==0:
				continue
			if unit.undead:
				flags|=16
			bodies.append(unit)
			positions.append(unit.position)
			meta.append(Vector4(unit.team,unit.field_role,flags,unit.hit_radius))
	for body: CombatTarget in [battle.player_target,battle.boss_target,battle.spells.golem_target if battle.spells!=null and battle.spells.hp>0.0 else null]:
		if body==null or not body.active or body.hp<=0.0:
			continue
		bodies.append(body)
		positions.append(body.position)
		var flags := 1
		if body.hp<body.max_hp and not battle.clerics.reservations.has(body):
			flags|=4
		meta.append(Vector4(body.team,-1,flags,body.hit_radius))
	if resident_enabled and _resident==null:
		_resident=ClassDB.instantiate("CampaignResidentWorld")
	var plan: PackedInt32Array = _resident.plan_snapshot(positions,meta,battle.field) if resident_enabled and _resident!=null else BulletSimulation.campaign_director_plan(positions,meta,battle.field)
	if plan.size()!=bodies.size()*4:
		return
	updates+=1
	for i in bodies.size():
		if int(meta[i].z)&2==0:
			continue
		var actor := bodies[i] as BattalionBattle.Soldier
		var target := bodies[plan[i*4]] if plan[i*4]>=0 else null
		var escort := bodies[plan[i*4+1]] if plan[i*4+1]>=0 else null
		var support := bodies[plan[i*4+2]] if plan[i*4+2]>=0 else null
		orders[actor]=[target,escort,support,plan[i*4+3],actor.position]
		var reach: float=battle.individual._reach(actor)
		if target!=null and actor.skeleton!=null:
			reach=actor.skeleton._contact_reach(actor,target)
		orders[actor][4]=_make_goal(battle,actor,target,reach)
		commands+=1
		if actor.field_role==BattalionBattle.Role.SHIELD:
			var key:=Vector3i(floori(actor.position.x/96.0),floori(actor.position.y/96.0),actor.team)
			if not _incoming.has(key):
				var incoming:=bullets.incoming_direction(actor.position,actor.team)
				_incoming[key]=incoming.normalized() if incoming.length_squared()>=1.5 else Vector2.ZERO
			actor.guard_threat_facing=_incoming[key]
	if execution_enabled and flow_enabled:
		_prepare_flow(battle)

func _prepare_flow(battle: BattalionBattle) -> void:
	_flow_waypoints.clear()
	_flow_revision=BarrierSystem.Wall.terrain_revision
	if battle.cover.ruins.is_empty() and battle.cover.solid_footprints.is_empty():
		return
	_flow_edges.clear()
	for wall in battle.cover.ruins:
		_flow_edges.append_array(wall.points)
	var units: Array[BattalionBattle.Soldier]=[]
	var origins:=PackedVector2Array()
	var goals:=PackedVector2Array()
	var radii:=PackedFloat64Array()
	for unit: BattalionBattle.Soldier in orders:
		var goal: Vector2=orders[unit][4]
		if goal==unit.position or unit.field_role==BattalionBattle.Role.KNIGHT:
			continue
		units.append(unit)
		origins.append(unit.position)
		goals.append(goal)
		radii.append(unit.movement_clearance)
	if units.is_empty():
		return
	var points: PackedVector2Array=BulletSimulation.campaign_director_flow(origins,goals,radii,battle.field,_flow_edges)
	flow_queries+=units.size()
	if points.size()!=units.size():
		return
	for i in units.size():
		var unit:=units[i]
		var point:=points[i]
		var area:=battle.field.grow(-maxf(24.0,unit.movement_clearance))
		# Candidate must be legal in the authoritative geometry (including
		# polygon interior). Failed candidates use the existing route solver.
		if point.is_finite() and area.has_point(point) and battle.cover.clear_travel(unit.position,point,unit.movement_clearance-0.2):
			_flow_waypoints[unit]=point
			flow_hits+=1

func waypoint_for(battle: BattalionBattle,unit: BattalionBattle.Soldier,goal: Vector2) -> Vector2:
	if not execution_enabled or not flow_enabled:
		return battle.navigation_target(unit,goal)
	if not goal.is_finite() or goal==unit.position:
		return unit.position
	if battle.cover.ruins.is_empty() and battle.cover.solid_footprints.is_empty():
		var area:=battle.field.grow(-maxf(24.0,unit.movement_clearance))
		return goal.clamp(area.position+Vector2.ONE,area.end-Vector2.ONE)
	var order: Array=orders.get(unit,[])
	if _flow_revision==BarrierSystem.Wall.terrain_revision and not order.is_empty() and goal==order[4] and _flow_waypoints.has(unit):
		var point: Vector2=_flow_waypoints[unit]
		if (point==goal or unit.position.distance_squared_to(point)>9.0**2) and not unit.travel.avoid_point(battle.clock).is_finite():
			if unit.travel.advance(unit.position,point,battle.clock,9.0):
				_flow_waypoints.erase(unit)
			else:
				return unit.travel.record_step(point,FormationCover.RouteState.DIRECT if point==goal else FormationCover.RouteState.DETOUR)
	flow_fallbacks+=1
	return battle.navigation_target(unit,goal)

func begin_execution(battle: BattalionBattle) -> void:
	collecting=execution_enabled and batch_enabled
	_reset_requests()
	_terrain_empty=battle.cover!=null and battle.cover.ruins.is_empty() and battle.cover.solid_footprints.is_empty()
	if not execution_enabled or not spacing_enabled or battle.clock<_spacing_next:
		return
	_spacing_next=battle.clock+0.05
	_spacing_units.clear()
	_spacing_points.clear()
	for squad in battle.squads:
		for unit in squad.soldiers:
			if unit.active and unit.hp>0.0 and not unit.deployment_pending:
				_spacing_units.append(unit)
				_spacing_points.append(unit.position)
	if _spacing_units.is_empty():
		return
	var pushes: PackedVector2Array=BulletSimulation.campaign_director_spacing(_spacing_points,battle._tick)
	if pushes.size()!=_spacing_units.size():
		return
	for i in _spacing_units.size():
		_spacing_units[i].push=pushes[i]
	spacing_batches+=1
	_spacing_units.clear()

func _reset_requests() -> void:
	_moving.clear()
	_positions.clear()
	_velocities.clear()
	_requests.clear()
	_separation.clear()
	_fire_units.clear()
	_fire_targets.clear()
	_fire_reaches.clear()
	_step_slots.clear()
	_patch_slots.clear()
	_patch_pose.clear()
	_timer_slots.clear()
	_timer_values.clear()
	_timer_ready.clear()
	_fire_move_indices.clear()

func resident_statistics() -> Dictionary:
	var stats: Dictionary=_resident.statistics() if _resident!=null else {}
	stats["enabled"]=resident_enabled
	stats["fallbacks"]=resident_fallbacks
	stats["cooldown_skips"]=resident_cooldown_skips
	stats["idle_skips"]=idle_skips
	return stats

func _slot_for(unit: BattalionBattle.Soldier) -> int:
	var slot: int=_resident_slots.get(unit,-1)
	if slot<0:
		slot=_resident_pose.size()
		_resident_slots[unit]=slot
		_resident_pose.append(Vector4(INF,INF,INF,INF))
		_resident_deadline.append(INF)
	return slot

func queue_move(battle: BattalionBattle,unit: BattalionBattle.Soldier,waypoint: Vector2,speed: float,sep: Vector2) -> bool:
	if not collecting:
		return false
	_moving.append(unit)
	_positions.append(unit.position)
	_velocities.append(unit.velocity)
	if resident_enabled and _resident!=null:
		var slot:=_slot_for(unit)
		_step_slots.append(slot)
		var pose:=Vector4(unit.position.x,unit.position.y,unit.velocity.x,unit.velocity.y)
		if _resident_pose[slot]!=pose:
			_patch_slots.append(slot)
			_patch_pose.append(pose)
		if _resident_deadline[slot]!=unit.shot_ready_at:
			_timer_slots.append(slot)
			_timer_values.append(unit.shot_ready_at)
			_resident_deadline[slot]=unit.shot_ready_at
	_requests.append(Vector4(waypoint.x,waypoint.y,speed*unit.movement_factor(battle.clock),0))
	_separation.append(sep)
	return true

func queue_fire(unit: BattalionBattle.Soldier,target: CombatTarget,reach: float) -> void:
	_fire_units.append(unit)
	_fire_targets.append(target)
	_fire_reaches.append(reach)
	if resident_enabled:
		_fire_move_indices.append(_moving.size()-1)

func fire(battle: BattalionBattle,unit: BattalionBattle.Soldier,target: CombatTarget,reach: float,bullets: BulletField) -> void:
	# Preserve cancellation semantics but never prepare an aim/LOS during
	# cooldown or when a live target is out of range.
	if not unit.active or unit.hp<=0.0 or target==null or not target.can_be_targeted_by(unit.team) or battle.clock<unit.shot_ready_at or unit.position.distance_squared_to(target.attack_center())>reach*reach:
		SoldierFire.cancel_mobile(unit)
		fire_skips+=1
	else:
		battle.advance_mobile_fire(battle.squads[unit.squad_index],unit,target.attack_center(),reach,bullets,target==battle.player_target)
	IndividualCombat.update_ranged_facing(unit,target,battle.clock)

func finish_execution(battle: BattalionBattle,delta: float,bullets: BulletField) -> void:
	var had_batch:=collecting
	collecting=false
	_terrain_empty=battle.cover!=null and battle.cover.ruins.is_empty() and battle.cover.solid_footprints.is_empty()
	if not _moving.is_empty():
		var values:=PackedVector4Array()
		var resident_step:=resident_enabled and _resident!=null and _step_slots.size()==_moving.size()
		if resident_step:
			var packet: Array=_resident.step(_step_slots,_patch_slots,_patch_pose,_requests,_separation,_timer_slots,_timer_values,delta,battle.clock)
			if packet.size()==2:
				values=packet[0]
				_timer_ready=packet[1]
				# Commit native predicted poses in the existing application loop.
			else:
				resident_fallbacks+=1
				# Keep the native state coherent on a rejected batch.
				_resident.clear()
				_resident_slots.clear()
				_resident_pose.clear()
				_resident_deadline.clear()
				resident_step=false
		if values.size()!=_moving.size():
			values=BulletSimulation.campaign_director_integrate(_positions,_velocities,_requests,_separation,delta)
		movement_batches+=1
		for i in _moving.size():
			var unit:=_moving[i]
			if resident_step:
				var predicted:=values[i]
				_resident_pose[_step_slots[i]]=Vector4(predicted.z,predicted.w,predicted.x,predicted.y)
			if not unit.active or unit.hp<=0.0 or unit.deployment_pending or battle.clock<maxf(unit.stun_until,unit.blink_until):
				continue
			if unit.position!=_positions[i] or unit.velocity!=_velocities[i]:
				# Immediate displacement/state changes win over stale orders.
				continue
			if values.size()!=_moving.size():
				var request:=_requests[i]
				battle._steer_toward(unit,Vector2(request.x,request.y),request.z/maxf(0.001,unit.movement_factor(battle.clock)),delta,_separation[i])
				continue
			var value:=values[i]
			unit.velocity=Vector2(value.x,value.y)
			var point:=Vector2(value.z,value.w)
			var inset:=maxf(24.0,unit.movement_clearance)
			if _terrain_empty and not battle.individual.use_target_grid and not battle.individual.use_native_army and (point!=unit.position or resident_enabled) and battle.field.grow(-inset).has_point(point):
				unit.position=point
				unit.travel.stationary_position=Vector2.INF
			else:
				battle.move_unit_step(unit,delta)
			if unit.skeleton!=null and unit.velocity.length_squared()>900.0:
				unit.skeleton.facing=unit.velocity.normalized()
				unit.skeleton.mark_native_dirty()
			moved_units+=1
	if had_batch:
		for squad in battle.squads:
			if squad.count>0:
				squad.center=battle._live_center(squad)
	for i in _fire_units.size():
		var unit:=_fire_units[i]
		var target:=_fire_targets[i]
		var index:=_fire_move_indices[i] if resident_enabled else -1
		if index>=0 and index<_timer_ready.size() and _timer_ready[index]==0 and unit.mobile_warning==null and battle.clock<unit.shot_ready_at:
			resident_cooldown_skips+=1
			IndividualCombat.update_ranged_facing(unit,target,battle.clock)
		else:
			fire(battle,unit,target,_fire_reaches[i],bullets)
	_reset_requests()

# Broadphase per occupied cell, refreshed every tick. Keep exact final escape
# calculation for nearby bodies; conservative margin covers giant hit radii.
func boss_escape(battle: BattalionBattle, unit: BattalionBattle.Soldier) -> Vector2:
	if not battle.boss_army_combat or unit.team!=0 or battle.boss_target==null:
		return Vector2.INF
	var field = battle.boss_target.pattern_field
	if field.hazards.is_empty():
		return Vector2.INF
	if _hazard_tick!=battle._tick:
		_hazard_tick=battle._tick
		_hazard_cells.clear()
	var cell:=Vector2i(floori(unit.position.x/96.0),floori(unit.position.y/96.0))
	if not _hazard_cells.has(cell):
		var center: Vector2=(Vector2(cell)+Vector2(0.5,0.5))*96.0
		_hazard_cells[cell]=field.escape_goal(center,140.0,battle.clock).is_finite()
	# Large units use exact checks (cell representative radius may be smaller).
	if unit.field_role==BattalionBattle.Role.GIANT_SKELETON or _hazard_cells[cell]:
		return field.escape_goal(unit.position,unit.hit_radius,battle.clock)
	return Vector2.INF

func target_for(unit: BattalionBattle.Soldier) -> CombatTarget:
	var order: Array = orders.get(unit,[])
	if order.is_empty():
		return null
	var target := order[0] as CombatTarget
	return target if target!=null and target.can_be_targeted_by(unit.team) and (not target is BattalionBattle.Soldier or not target.deployment_pending) else null

func support_for(unit: BattalionBattle.Soldier) -> CombatTarget:
	var order: Array = orders.get(unit,[])
	var support := order[2] as CombatTarget if not order.is_empty() else null
	return support if support!=null and support.team==unit.team else null

func goal_for(battle: BattalionBattle, unit: BattalionBattle.Soldier, target: CombatTarget, reach: float) -> Vector2:
	var order: Array=orders.get(unit,[])
	if target!=null and not order.is_empty() and order[0]==target:
		return order[4]
	return _make_goal(battle,unit,target,reach)

func _make_goal(battle: BattalionBattle, unit: BattalionBattle.Soldier, target: CombatTarget, reach: float) -> Vector2:
	if target==null:
		return unit.position
	var axis := unit.position.direction_to(target.position)
	if axis==Vector2.ZERO:
		axis=Vector2.RIGHT
	var gap := unit.position.distance_to(target.position)
	var role := unit.field_role
	var order: Array = orders.get(unit,[])
	if role==BattalionBattle.Role.SKELETON or role==BattalionBattle.Role.GIANT_SKELETON:
		var slot := int(order[3]) if not order.is_empty() else 0
		var turn := float((slot+1)/2 if slot%2==1 else -slot/2)*0.33
		return battle._within_field(target.position-axis.rotated(clampf(turn,-1.1,1.1))*maxf(12.0,reach-5.0))
	if role==BattalionBattle.Role.SHIELD:
		var escort := order[1] as CombatTarget if not order.is_empty() else null
		if escort!=null and escort.active and escort.hp>0.0 and escort.team==unit.team and gap<220.0:
			return battle._within_field(escort.position+axis*125.0)
		return battle._within_field(unit.position+axis*clampf(gap-155.0,-65.0,105.0))
	if role==BattalionBattle.Role.CLERIC:
		return battle._within_field(unit.position+axis*clampf(gap-580.0,-110.0,110.0))
	if gap<=reach and battle.cover.firing_obstacle(unit.position,target.position)<0:
		return unit.position
	# A blocked shooter tries a deterministic lateral side; the existing
	# terrain route solver remains responsible for legal movement.
	if gap<=reach:
		var side := 1.0 if (unit.formation_index+unit.squad_index)%2==0 else -1.0
		return battle._within_field(unit.position+axis.orthogonal()*side*100.0+axis*35.0)
	return battle._within_field(target.position-axis*(reach*0.83))

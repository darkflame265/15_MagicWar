extends RefCounted
# The campaign owns all HP, bodies, projectiles and events. This is only
# an opt-in command producer; never runs an independent combat simulation.
var enabled := false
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

func prepare(battle: BattalionBattle, bullets: BulletField) -> void:
	if not enabled or battle.clock < _next:
		return
	_next = battle.clock+0.1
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
	var plan: PackedInt32Array = BulletSimulation.campaign_director_plan(positions,meta,battle.field)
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

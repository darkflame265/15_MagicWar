class_name BattleWeapons
extends RefCounted

enum Weapon { LASER, VOLLEY, FLAME }

const INTERVALS := [0.60, ArcaneVolley.SURROUNDING_INTERVAL, 0.40]
const COSTS := [4.0, 0.0, 4.0]
const LASER_DAMAGE := [7, 7, 7, 7]
const DEEP_DAMAGE := [7, 7, 7, 7, 7, 7]
const TWIN_DAMAGE := [7, 7, 7]
const LASER_REACH := 850.0
const LASER_HALF_WIDTH := 6.0
const VOLLEY_REACH := 1000.0 # Automatic acquisition only; not projectile travel.
const ARCANE_CHAIN_REACH := 760.0
const VOLLEY_BOLT_DAMAGE := 2.0
const FLAME_DAMAGE := 4.0
const FLAME_REACH := 200.0
const FLAME_HALF_ANGLE := PI * 0.25
const FLAME_RAYS := 16
const LASER_COLOR := Color("#78e9ff")
const FLAME_COLOR := Color("#ff9e4f")
const PLAYER_BOLT := 5
const CHAIN_SOURCE_BOLT := 6
const CHAIN_FOLLOWUP_BOLT := 7
const CHAIN_DAMAGE := 2.0
const CHAIN_BOLT_WIDTH := 3.5
const PLAYER_BOLT_HIT := 8
const PLAYER_BOLT_GUARDED := 9

var selected := Weapon.VOLLEY
var volley := ArcaneVolley.new()
var beam := ArcaneBeamField.new()
# Set by the existing authored duel owner only; no second damage simulation.
var beam_boss_guard: RefCounted
var beam_boss_center := Vector2.ZERO
var _beam_guard_paid_at := -INF
var _beam_guard_paid: RefCounted
var shell := ArcaneShell.new()
var growth := BattleGrowth.new()
var _effect: Weapon
var _effect_points := PackedVector2Array()
var _effect_at := -1.0
var _beam_width := LASER_HALF_WIDTH
var _contacts := PackedVector4Array()
var _focus_target := 0
var _focus_streak := 0
var _focus_at := -1.0
var chain_fx := ArcaneVolleyFx.ChainFx.new()
var _chain_rng := RandomNumberGenerator.new()

func seed_chain(value: int) -> void:
	_chain_rng.seed = value

func clear_effect() -> void:
	beam_boss_guard=null
	_beam_guard_paid=null
	_beam_guard_paid_at=-INF
	beam.clear()
	shell.clear()
	chain_fx.clear()
	_effect_points.clear()
	_contacts.clear()
	_focus_target = 0
	_focus_streak = 0

func volley_radius() -> float:
	return 65.0 if growth.evolution == BattleGrowth.Card.PRECISION_CIRCLES else (115.0 if growth.owned[BattleGrowth.Card.TIGHT_CIRCLES] else BarrierSystem.REACH)

func attack_interval() -> float:
	return ArcaneVolley.regular_interval(volley.rank)/volley.cast_speed if selected == Weapon.VOLLEY else INTERVALS[selected]

func volley_speed() -> float:
	return 1650.0 if growth.evolution == BattleGrowth.Card.PRECISION_CIRCLES else (1450.0 if growth.owned[BattleGrowth.Card.SWIFT_BOLTS] else 1280.0)

# Finite map-sized safety budget, not a fixed weapon range. The native
# simulation still removes projectiles leaving the active map bounds.
static func volley_map_reach(bounds: Rect2) -> float:
	return bounds.grow(180.0).size.length() + 350.0

static func volley_lifetime(bounds: Rect2, speed: float, guided := false) -> float:
	return volley_map_reach(bounds) * (2.0 if guided else 1.0) / maxf(speed, 1.0) + ArcaneTargeting.FLIGHT_MARGIN

func apply_volley_focus(battle: BattalionBattle, boss: FieldBoss, bullets: BulletField, clock: float) -> void:
	for i in range(0, bullets.impacts.size(), 6):
		var kind := int(bullets.impacts[i + 4])
		if kind != PLAYER_BOLT_HIT and kind != PLAYER_BOLT_GUARDED:
			continue
		var body := int(bullets.impacts[i + 5])
		var target := battle.target_id_at(body, boss)
		if target == 0:
			continue
		_focus_streak = mini(3, _focus_streak + 1) if _focus_target == target and clock - _focus_at <= 0.45 else 0
		_focus_at = clock
		_focus_target = target
		var remaining := 1.0 - battle.collision_units[body].w if kind == PLAYER_BOLT_GUARDED else 1.0
		bullets.add_player_hit(body, _focus_streak * remaining)


func strike(origin: Vector2, axis: Vector2, battle: BattalionBattle, barriers: BarrierSystem, bullets: BulletField, multiplier: float) -> void:
	_effect_at = barriers.clock
	_effect = selected
	_effect_points.clear()
	_contacts.clear()
	if selected == Weapon.LASER:
		_beam_width = 8.0 if growth.owned[BattleGrowth.Card.BROAD_BEAM] else LASER_HALF_WIDTH
		var hit_bodies := {}
		if growth.evolution == BattleGrowth.Card.TWIN_BEAMS:
			var side := axis.orthogonal() * 18.0
			_laser(origin - side, axis, battle, barriers, bullets, multiplier, TWIN_DAMAGE, hit_bodies)
			_laser(origin + side, axis, battle, barriers, bullets, multiplier, TWIN_DAMAGE, hit_bodies)
		else:
			_laser(origin, axis, battle, barriers, bullets, multiplier, DEEP_DAMAGE if growth.evolution == BattleGrowth.Card.DEEP_PIERCE else LASER_DAMAGE, hit_bodies)
	else:
		_flame(origin, axis, battle, barriers, bullets, multiplier)

func _laser(origin: Vector2, axis: Vector2, battle: BattalionBattle, barriers: BarrierSystem, bullets: BulletField, multiplier: float, damage_steps: Array, hit_bodies: Dictionary) -> void:
	var reach := 1050.0 if growth.evolution == BattleGrowth.Card.DEEP_PIERCE else (950.0 if growth.owned[BattleGrowth.Card.LONG_BEAM] else LASER_REACH)
	var end := origin + axis * reach
	var screen := _first_wall(origin, end, _beam_width, barriers)
	var stop := screen.y if screen.x >= 0 else 1.0
	var contacts: Array[Vector3] = []
	for i in range(1, battle.collision_positions.size()):
		var unit := battle.collision_units[i]
		if unit.x != 1.0:
			continue
		var body_contacts := _beam_body_contacts(origin, end, i, _beam_width, battle)
		var body := body_contacts.x
		var shield := body_contacts.y
		var contact := minf(body, shield)
		if contact < INF and (contact < stop or (screen.x < 0 and contact <= stop)):
			contacts.append(Vector3(contact, i, 1.0 if shield < INF and shield < stop else 0.0))
	contacts.sort_custom(func(a: Vector3, b: Vector3) -> bool: return a.x < b.x if a.x != b.x else a.y < b.y)
	var tier := 0
	var stopped_by_unit := false
	for contact in contacts:
		var point := origin.lerp(end, contact.x)
		var index := int(contact.y)
		if not hit_bodies.has(index):
			_hit(index, point, axis, float(damage_steps[tier]) + multiplier, battle, bullets)
			hit_bodies[index] = true
			tier += 1
		if contact.z > 0.0 or tier == damage_steps.size():
			stop = contact.x
			stopped_by_unit = true
			break
	var tip := origin.lerp(end, stop)
	if not stopped_by_unit and screen.x >= 0:
		_hit_wall(barriers.walls[int(screen.x)], tip, axis, float(damage_steps[tier]) + multiplier, barriers, bullets)
	_effect_points.append(origin)
	_effect_points.append(tip)

func trace_arcane_beam(origin: Vector2, axis: Vector2, reach: float, half_width: float, damage: float,
		battle: BattalionBattle, barriers: BarrierSystem, bullets: BulletField, hit_bodies: Dictionary, hit_walls: Dictionary,
		next_damage: Dictionary[int, float] = {}, clock := -INF, excluded_body := -1, original := true) -> Vector4:
	var end := origin + axis * reach
	var screen := _first_wall(origin, end, half_width, barriers, hit_walls)
	var stop := screen.y if screen.x >= 0 else INF
	# A front that arrives later in the same pulse still meets the wall that pulse broke.
	for wall: BarrierSystem.Wall in hit_walls:
		if wall.hp <= 0.0:
			stop = minf(stop, _wall_contact(origin, end, half_width, wall))
	var body_contact := _first_arcane_body(origin, end, half_width, battle, excluded_body, stop)
	var first_body := int(body_contact.x)
	stop = body_contact.y
	if beam_boss_guard!=null and (beam_boss_guard.shield.is_protecting() or (_beam_guard_paid==beam_boss_guard and absf(clock-_beam_guard_paid_at)<=ArcaneBeam.EPSILON)):
		var t:=PlayerShield.beam_contact(origin,end,beam_boss_center,beam_boss_guard.shield.radius,half_width)
		if t<INF and t<=stop:
			var tip_guard:=origin.lerp(end,t)
			var paid: bool=_beam_guard_paid==beam_boss_guard and clock< _beam_guard_paid_at+ArcaneBeam.TICK_GAP-ArcaneBeam.EPSILON
			if not paid:
				paid=beam_boss_guard.absorb_beam(damage,beam_boss_center,tip_guard,axis,clock)
				if paid:
					_beam_guard_paid=beam_boss_guard
					_beam_guard_paid_at=clock
			if paid:
				return Vector4(reach*t,-2,0,0)
	var tip := origin.lerp(end, minf(1.0, stop))
	var tangent := Vector2.ZERO
	var contact_body := 0 if stop == INF else -1
	if first_body >= 0:
		var unit := battle.collision_units[first_body]
		var facing := Vector2(unit.y, unit.z)
		if unit.w > 0.0 and -axis.dot(facing) > BattalionBattle.SHIELD_FACING_DOT:
			tangent = facing.orthogonal()
		if tangent == Vector2.ZERO or unit.w < 1.0:
			contact_body = first_body
		var target_id := battle.target_id_at(first_body, null)
		var hit_key := 0 if first_body == battle.boss_body else (target_id if target_id != 0 else -first_body - 1)
		if not hit_bodies.has(hit_key):
			hit_bodies[hit_key] = true
			if clock + ArcaneBeam.EPSILON >= next_damage.get(hit_key, -INF):
				if clock > -INF:
					next_damage[hit_key] = clock + ArcaneBeam.TICK_GAP
				var before := bullets.damage_by_body[first_body]
				_hit(first_body, tip, axis, damage, battle, bullets, false)
				if original and volley.slow_sigil and first_body < bullets.arcane_direct_damage.size():
					bullets.arcane_direct_damage[first_body] += bullets.damage_by_body[first_body] - before
	elif screen.x >= 0 and stop == screen.y:
		var wall := barriers.walls[int(screen.x)]
		if not hit_walls.has(wall):
			hit_walls[wall] = true
			var impact := _closest_wall_segment(wall, tip)
			tangent = wall.points[impact - 1].direction_to(wall.points[impact]) if impact > 0 else axis.orthogonal()
			_hit_wall(wall, tip, axis, damage, barriers, bullets, false)
	return Vector4(reach * minf(1.0, stop), contact_body, tangent.x, tangent.y)

# Read-only nearest obstruction query for beam prediction and live tips.
func beam_guard_preview(origin: Vector2, axis: Vector2, reach: float, half_width: float, battle: BattalionBattle, barriers: BarrierSystem, excluded: int=-1) -> Vector4:
	var end:=origin+axis*reach
	var wall:=_first_wall(origin,end,half_width,barriers)
	var body:=_first_arcane_body(origin,end,half_width,battle,excluded,wall.y if wall.x>=0 else INF)
	var stop:=body.y
	if beam_boss_guard!=null and beam_boss_guard.shield.is_protecting():
		var t:=PlayerShield.beam_contact(origin,end,beam_boss_center,beam_boss_guard.shield.radius,half_width)
		if t<INF and t<=stop:return Vector4(reach*t,-2,0,0)
	return Vector4(reach*minf(1.0,stop),body.x if body.x>=0 else (-1 if wall.x>=0 else 0),0,0)

func beam_threat_to_boss(battle: BattalionBattle, barriers: BarrierSystem, center: Vector2, radius: float) -> bool:
	if not beam.may_draw():return false
	return beam.threat_to(center,radius,barriers.clock,battle,barriers,beam_guard_preview)

func follow_chain(hits: PackedVector4Array, as_beam: bool, battle: BattalionBattle, barriers: BarrierSystem, bullets: BulletField) -> void:
	if hits.is_empty():
		return
	var candidates := battle.living_targets(1)
	for index in hits.size():
		var hit := hits[index]
		var source := int(hit.z)
		var origin := Vector2(hit.x, hit.y)
		var rank := 0
		var velocity := Vector2.ZERO
		if as_beam:
			var profile := beam.chain_profiles[index]
			rank = int(profile.z)
			velocity = Vector2(profile.x, profile.y)
		else:
			velocity = bullets.chain_velocities[index]
		var width: float = ArcaneBeam.HALF_WIDTHS[rank] if as_beam else CHAIN_BOLT_WIDTH
		var target := _chain_target(source, origin, battle, barriers, candidates, width)
		if target == null:
			continue
		var axis := origin.direction_to(target.attack_center())
		if axis == Vector2.ZERO:
			continue
		var source_id := battle.collision_ids[source]
		var damage := CHAIN_DAMAGE
		var clock := barriers.clock
		if as_beam:
			beam.fire_relay(rank, origin, target.attack_center(), clock, damage, source_id)
			chain_fx.depart_beam(origin, velocity, axis, clock)
		else:
			var speed := velocity.length()
			var life := ArcaneTargeting.guided_lifetime(origin, target.attack_center(), speed, battle.field)
			bullets.spawn_guided(origin, axis * speed, 0, damage, life, CHAIN_FOLLOWUP_BOLT, target, clock, false, source_id, true,
				ArcaneVolley.range_circle(origin, ARCANE_CHAIN_REACH))
			battle.wards.track_projectile(0, origin, axis * speed, damage, life, clock)
			chain_fx.depart(origin, velocity.normalized(), axis, clock)

func advance_shells(battle: BattalionBattle, barriers: BarrierSystem, bullets: BulletField) -> void:
	var clock := barriers.clock
	for i in range(shell.echoes.size() - 1, -1, -1):
		var echo := shell.echoes[i]
		if clock >= echo.due:
			_shell_splash(echo, ArcaneShell.FINAL, ArcaneShell.ECHO_DAMAGE, ArcaneShell.ECHO_TARGETS, battle, barriers, bullets)
			shell.flash(echo.point, ArcaneShell.FINAL, clock, true)
			shell.echoes.remove_at(i)
	if bullets.shell_hits.is_empty():
		return
	var candidates: Array[CombatTarget] = []
	for i in bullets.shell_hits.size():
		var hit := bullets.shell_hits[i]
		var profile := bullets.shell_profiles[i]
		var kind := int(profile.z)
		var rank := ArcaneShell.rank_of(kind)
		var source := int(hit.z)
		var blast := ArcaneShell.Echo.new()
		blast.point = Vector2(hit.x, hit.y)
		blast.scale = 1.0
		blast.direct_id = battle.collision_ids[source] if source > 0 else 0
		_shell_splash(blast, rank, ArcaneShell.SPLASH[rank], ArcaneShell.EXTRA_TARGETS[rank], battle, barriers, bullets)
		shell.flash(blast.point, rank, clock)
		if rank == ArcaneShell.FINAL:
			blast.due = clock + ArcaneShell.ECHO_DELAY
			shell.echoes.append(blast)
		if source <= 0 or kind < ArcaneShell.CHAIN_KIND or kind >= ArcaneShell.RELAY_KIND:
			continue
		if candidates.is_empty():
			candidates = battle.living_targets(1)
		var target := _chain_target(source, blast.point, battle, barriers, candidates)
		if target != null:
			var axis := blast.point.direction_to(target.attack_center())
			var life := (blast.point.distance_to(target.attack_center()) + target.attack_radius()) / ArcaneShell.SPEED
			ArcaneShell.spawn(bullets, rank, blast.point, axis, CHAIN_DAMAGE, life,
				ArcaneShell.RELAY_KIND, clock, target, battle.collision_ids[source], ArcaneShell.SPEED,
				ArcaneVolley.range_circle(blast.point, ARCANE_CHAIN_REACH))
			battle.wards.track_projectile(0, blast.point, axis * ArcaneShell.SPEED, CHAIN_DAMAGE, life, clock)
			chain_fx.depart(blast.point, Vector2(profile.x, profile.y).normalized(), axis, clock)

func _shell_splash(blast: ArcaneShell.Echo, rank: int, damage: float, target_limit: int,
		battle: BattalionBattle, barriers: BarrierSystem, bullets: BulletField) -> void:
	var hit_bodies := PackedInt32Array()
	for _slot in target_limit:
		var nearest := -1
		var distance: float = ArcaneShell.RADII[rank] ** 2
		for i in range(1, battle.collision_positions.size()):
			if battle.collision_units[i].x != 1.0:
				continue
			var target := battle.collision_positions[i]
			var gap := blast.point.distance_squared_to(target)
			if gap <= distance and battle.collision_ids[i] != blast.direct_id and not hit_bodies.has(i) \
					and _first_wall(blast.point, target, 0.0, barriers).x < 0.0:
				nearest = i
				distance = gap
		if nearest < 0:
			return
		var point := battle.collision_positions[nearest]
		_hit(nearest, point, blast.point.direction_to(point), damage, battle, bullets)
		hit_bodies.append(nearest)

func _chain_target(source: int, origin: Vector2, battle: BattalionBattle, barriers: BarrierSystem,
		candidates: Array[CombatTarget], width := CHAIN_BOLT_WIDTH) -> CombatTarget:
	if source <= 0 or source >= battle.collision_ids.size() or battle.collision_units[source].x != 1.0:
		return null
	var source_id := battle.collision_ids[source]
	var pool: Array[CombatTarget] = []
	for candidate in candidates:
		if candidate.get_instance_id() == source_id or not candidate.can_be_targeted_by(0) or origin.is_equal_approx(candidate.position):
			continue
		if origin.distance_squared_to(candidate.position) <= ARCANE_CHAIN_REACH ** 2:
			pool.append(candidate)
	# Drawing without replacement is uniform over the candidates that pass the path check.
	while not pool.is_empty():
		var slot := _chain_rng.randi_range(0, pool.size() - 1)
		var candidate := pool[slot]
		pool[slot] = pool[-1]
		pool.pop_back()
		var body := battle.collision_ids.find(candidate.get_instance_id())
		if body < 0 or _first_wall(origin, candidate.position, width, barriers).x >= 0.0:
			continue
		if int(_first_arcane_body(origin, candidate.position, width, battle, source).x) == body:
			return candidate
	return null

func _first_arcane_body(origin: Vector2, end: Vector2, half_width: float, battle: BattalionBattle,
		excluded_body: int, stop := INF) -> Vector2:
	var first_body := -1
	var padding := Vector2.ONE * half_width
	var envelope := Rect2(origin.min(end) - padding, (end - origin).abs() + padding * 2.0)
	for i in range(1, battle.collision_positions.size()):
		if i == excluded_body or battle.collision_units[i].x != 1.0:
			continue
		# Allow for the soldier's shield surface ahead of its body.
		if not envelope.grow(maxf(32.0, battle.collision_radii[i])).has_point(battle.collision_positions[i]):
			continue
		var contacts := _beam_body_contacts(origin, end, i, half_width, battle)
		var contact := minf(contacts.x, contacts.y)
		if contact < stop and contact <= 1.0:
			stop = contact
			first_body = i
	return Vector2(first_body, stop)

func _beam_body_contacts(origin: Vector2, end: Vector2, index: int, half_width: float, battle: BattalionBattle) -> Vector2:
	var unit := battle.collision_units[index]
	var center := battle.collision_positions[index]
	# The native body query already includes the 3.5 px projectile radius.
	var body := BulletSimulation.body_contact(origin, end, center, battle.collision_radii[index] + half_width - 3.5)
	var shield := BulletSimulation.shield_contact(origin, end, center, Vector2(unit.y, unit.z)) if unit.w > 0.0 else INF
	return Vector2(body, shield)

func _flame(origin: Vector2, axis: Vector2, battle: BattalionBattle, barriers: BarrierSystem, bullets: BulletField, multiplier: float) -> void:
	var reach := 230.0 if growth.owned[BattleGrowth.Card.LONG_FLAME] else FLAME_REACH
	var angle_limit := deg_to_rad(52.5) if growth.owned[BattleGrowth.Card.WIDE_FLAME] else FLAME_HALF_ANGLE
	var damage := FLAME_DAMAGE
	match growth.evolution:
		BattleGrowth.Card.SPREADING_FLAME:
			reach = 180.0
			angle_limit = deg_to_rad(65.0)
		BattleGrowth.Card.FOCUSED_FLAME:
			reach = 285.0
			angle_limit = deg_to_rad(30.0)
			damage = 5.0
	var wall_hits := {}
	_effect_points = PackedVector2Array([origin])
	for ray in range(FLAME_RAYS + 1):
		var direction := axis.rotated(lerpf(-angle_limit, angle_limit, float(ray) / FLAME_RAYS))
		var end := origin + direction * reach
		var screen := _first_wall(origin, end, 0.0, barriers)
		var tip := origin.lerp(end, screen.y)
		_effect_points.append(tip)
		if screen.x >= 0.0:
			wall_hits[int(screen.x)] = tip
	for i in range(1, battle.collision_positions.size()):
		if battle.collision_units[i].x != 1.0:
			continue
		var center := battle.collision_positions[i]
		var offset := center - origin
		var radius := battle.collision_radii[i]
		if offset.length_squared() > (reach + radius) ** 2:
			continue
		var angle := clampf(axis.angle_to(offset), -angle_limit, angle_limit)
		var direction := axis.rotated(angle)
		var end := origin + direction * reach
		var contact := BulletSimulation.body_contact(origin, end, center, radius - 3.5)
		if contact > 1.0:
			continue
		var point := origin.lerp(end, contact)
		var screen := _first_wall(origin, end, 0.0, barriers)
		if screen.x >= 0.0 and screen.y <= contact:
			continue
		_hit(i, point, direction, damage + multiplier, battle, bullets)
	for index in wall_hits:
		var point: Vector2 = wall_hits[index]
		_hit_wall(barriers.walls[index], point, origin.direction_to(point), damage + multiplier, barriers, bullets)

func _first_wall(from: Vector2, to: Vector2, half_width: float, barriers: BarrierSystem, same_tick_walls: Dictionary = {}) -> Vector2:
	var first := INF
	var index := -1
	for i in barriers.walls.size():
		var wall := barriers.walls[i]
		if wall.team == 0 or wall.background_terrain or (wall.hp <= 0.0 and not same_tick_walls.has(wall)) or wall.deploy_at > barriers.clock or wall.expires_at <= barriers.clock:
			continue
		var contact := _wall_contact(from, to, half_width, wall)
		if contact < first:
			first = contact
			index = i
	return Vector2(index, minf(first, 1.0))

func _wall_contact(from: Vector2, to: Vector2, half_width: float, wall: BarrierSystem.Wall) -> float:
	var nearest := INF
	for j in range(1, wall.points.size()):
		nearest = minf(nearest, BulletSimulation.screen_contact(from, to,
			wall.points[j - 1], wall.points[j], BarrierSystem.HALF_WIDTH + half_width))
	return nearest


func _hit(index: int, point: Vector2, axis: Vector2, damage: float, battle: BattalionBattle, bullets: BulletField, draw_contact := true) -> void:
	var unit := battle.collision_units[index]
	var guarded := unit.w > 0.0 and -axis.dot(Vector2(unit.y, unit.z)) > BattalionBattle.SHIELD_FACING_DOT
	if draw_contact:
		_note_contact(point, axis, guarded)
	bullets.add_player_hit(index, maxf(1.0, roundf(damage * (1.0 - unit.w))) if guarded and damage > 0.0 else damage)
	bullets.impacts.append_array(PackedFloat32Array([point.x, point.y, axis.x, axis.y, CombatEffects.SHIELD if guarded else CombatEffects.BODY, index]))

func _hit_wall(wall: BarrierSystem.Wall, point: Vector2, axis: Vector2, damage: float, barriers: BarrierSystem, bullets: BulletField, draw_contact := true) -> void:
	if not wall.terrain:
		var segment := _closest_wall_segment(wall, point)
		point = Geometry2D.get_closest_point_to_segment(point, wall.points[segment - 1], wall.points[segment]) if segment > 0 else wall.points[0]
	if draw_contact:
		_note_contact(point, axis, true)
	bullets.impacts.append_array(PackedFloat32Array([point.x, point.y, axis.x, axis.y, CombatEffects.WALL, -1]))
	if not wall.terrain:
		wall.hp = CombatTarget.health_after_hit(wall.hp, damage)
		if wall.hp <= 0.0:
			barriers.record_break(wall, bullets.impacts)

func _closest_wall_segment(wall: BarrierSystem.Wall, point: Vector2) -> int:
	var segment := 0
	var closest_distance := INF
	for i in range(1, wall.points.size()):
		var candidate := Geometry2D.get_closest_point_to_segment(point, wall.points[i - 1], wall.points[i])
		var distance := candidate.distance_squared_to(point)
		if distance < closest_distance:
			closest_distance = distance
			segment = i
	return segment

func _note_contact(point: Vector2, axis: Vector2, blocked: bool) -> void:
	if _contacts.size() < 16 or (blocked and _contacts.size() < 20):
		_contacts.append(Vector4(point.x, point.y, axis.angle(), 1.0 if blocked else 0.0))

func may_draw(clock: float) -> bool:
	return _effect_points.size()>=2 and 1.0-(clock-_effect_at)/(.22 if _effect==Weapon.LASER else .26)>0.0

func draw(canvas: CanvasItem, clock: float) -> void:
	var age := clock - _effect_at
	var fade := 1.0 - age / (0.22 if _effect == Weapon.LASER else 0.26)
	if fade <= 0.0 or _effect_points.size() < 2:
		return
	var origin := _effect_points[0]
	if _effect == Weapon.LASER:
		var flash := maxf(0.0, 1.0 - age / 0.07)
		for i in range(0, _effect_points.size(), 2):
			var muzzle := _effect_points[i]
			var tip := _effect_points[i + 1]
			if muzzle.distance_squared_to(tip) > 0.01:
				canvas.draw_line(muzzle, tip, Color(LASER_COLOR, fade * 0.22), _beam_width * 2.0, true)
				canvas.draw_line(muzzle, tip, Color(LASER_COLOR, fade * 0.72), 3.5, true)
				if flash > 0.0:
					canvas.draw_line(muzzle, tip, Color("#edfbff", flash), 2.0, true)
			canvas.draw_arc(muzzle, 8.0 + age * 40.0, age * 10.0, TAU + age * 10.0, 24, Color(LASER_COLOR, fade), 1.5, true)
			canvas.draw_circle(muzzle, 5.0, Color.WHITE * Color(1, 1, 1, flash))
	else:
		# Draw wedges individually so clipped rays still render when several hit at the origin.
		for i in range(1, _effect_points.size() - 1):
			var a := _effect_points[i]
			var b := _effect_points[i + 1]
			if absf((a - origin).cross(b - origin)) < 0.01:
				continue
			canvas.draw_colored_polygon(PackedVector2Array([origin, a, b]), Color(FLAME_COLOR, fade * 0.19))
			var flicker := 0.73 + 0.20 * sin(float(i) * 4.0 + fade * 11.0)
			var tip := origin.lerp(a.lerp(b, 0.52), flicker)
			var tongue := PackedVector2Array([origin, origin.lerp(a, 0.46), tip, origin.lerp(b, 0.50)])
			canvas.draw_colored_polygon(tongue, Color("#ff803d", fade * 0.49))
			var core := PackedVector2Array([origin, origin.lerp(a, 0.21), origin.lerp(tip, 0.65), origin.lerp(b, 0.29)])
			canvas.draw_colored_polygon(core, Color("#ffe2a0", fade * 0.62))
			if i % 2 == 1:
				canvas.draw_circle(origin.lerp(a.lerp(b, 0.5), minf(1.0, flicker + age)), 2.2, Color("#ffc761", fade), true, -1.0, true)
	for contact in _contacts:
		var point := Vector2(contact.x, contact.y)
		var direction := Vector2.from_angle(contact.z)
		var blocked := contact.w > 0.0
		var ink := Color("#fff1aa") if blocked else (LASER_COLOR if _effect == Weapon.LASER else FLAME_COLOR)
		canvas.draw_circle(point, 2.0 + fade * 3.0, Color(ink, fade), true, -1.0, true)
		for spark in [-1.0, 1.0]:
			var trail: Vector2 = direction.orthogonal() * spark if blocked else direction.rotated(spark * 0.7)
			var start := point + trail * age * 75.0
			canvas.draw_line(start, start + trail * (3.0 + fade * 7.0), Color(ink, fade), 1.6, true)

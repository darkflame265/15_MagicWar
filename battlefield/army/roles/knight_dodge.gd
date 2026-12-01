class_name KnightDodge
extends RefCounted

const COOLDOWN := 2.0
const REACH := 150.0
const SPEED := 1500.0
const TRIGGER_TIME := 0.16
const LOOKAHEAD := 0.25
const STRIDE := 5
const BULLET_RADIUS := 3.5

class Track:
	var origin: Vector2
	var velocity: Vector2
	var duration: float

var ready_at := 0.0
var started_at := -INF
var origin := Vector2.ZERO
var goal := Vector2.ZERO
var remaining := 0.0
var axis := Vector2.ZERO

func try_start(battle: BattalionBattle, unit: BattalionBattle.Soldier, bullets: BulletField, boss: FieldBoss) -> bool:
	if bullets == null or battle.clock < ready_at:
		return false
	var packed: PackedFloat32Array = bullets.nearby_projectile_tracks(unit.position, REACH + unit.hit_radius, unit.team, LOOKAHEAD, unit.get_instance_id())
	if packed.is_empty():
		return false
	var tracks := _tracks(battle, unit, packed)
	var incoming: Track
	var first := INF
	for track in tracks:
		var time := minf(TRIGGER_TIME, track.duration)
		var hit := BulletSimulation.body_contact(track.origin, track.origin + (track.velocity - unit.velocity) * time, unit.position, unit.hit_radius)
		if hit * time < first:
			first = hit * time
			incoming = track
	if incoming == null:
		return false
	var perpendicular := incoming.velocity.normalized().orthogonal()
	if perpendicular == Vector2.ZERO:
		perpendicular = Vector2.UP
	var occupants := battle.living_targets(unit.team, false)
	occupants.append_array(battle.living_targets(1 - unit.team, false))
	if boss != null and boss.active and boss.hp > 0.0 and not occupants.has(boss):
		occupants.append(boss)
	for distance in [46.0, 78.0, 112.0, REACH]:
		for angle in [0.0, PI, -0.66, PI + 0.66, 0.66, PI - 0.66, PI * 0.5, -PI * 0.5]:
			var direction := perpendicular.rotated(angle)
			var landing := unit.position + direction * float(distance)
			if not _free(battle, unit, landing, occupants) or not _safe(unit, direction, float(distance), tracks):
				continue
			origin = unit.position
			goal = landing
			axis = direction
			started_at = battle.clock
			ready_at = battle.clock + COOLDOWN
			remaining = float(distance)
			return true
	return false

func move(battle: BattalionBattle, squad: BattalionBattle.Squad, unit: BattalionBattle.Soldier, delta: float) -> void:
	var distance := minf(remaining, SPEED * delta)
	if distance <= 0.0:
		return
	var next := unit.position.move_toward(goal, distance)
	if not battle.cover.clear_travel(unit.position, next, FormationCover.BODY_CLEARANCE - 0.05):
		remaining = 0.0
		unit.velocity = Vector2.ZERO
		return
	unit.position = next
	squad.center = next
	remaining = maxf(0.0, remaining - distance)
	unit.velocity = axis * SPEED if remaining > 0.0 else Vector2.ZERO

func _tracks(battle: BattalionBattle, unit: BattalionBattle.Soldier, packed: PackedFloat32Array) -> Array[Track]:
	var tracks: Array[Track] = []
	var blockers := battle.living_targets(unit.team)
	for i in range(0, packed.size(), STRIDE):
		var track := Track.new()
		track.origin = Vector2(packed[i], packed[i + 1])
		track.velocity = Vector2(packed[i + 2], packed[i + 3])
		var expected := packed[i + 4]
		var end := track.origin + track.velocity * expected
		var stop := expected
		for wall in battle.cover.barriers.walls:
			if wall.hp <= 0.0 or wall.team == 1 - unit.team or wall.deploy_at > battle.clock or wall.expires_at <= battle.clock:
				continue
			for j in range(1, wall.points.size()):
				var fraction := BulletSimulation.screen_contact(track.origin, end, wall.points[j - 1], wall.points[j],
					BarrierSystem.HALF_WIDTH + BULLET_RADIUS)
				var contact := fraction * expected
				if contact < stop and wall.expires_at > battle.clock + contact:
					stop = contact
		for ally in blockers:
			if ally == unit:
				continue
			var contact := BulletSimulation.body_contact(track.origin, end, ally.position, ally.hit_radius)
			var shield := ally as BattalionBattle.Soldier
			if shield != null and shield.field_role == BattalionBattle.Role.SHIELD and shield.guard_facing != Vector2.ZERO:
				contact = minf(contact, BulletSimulation.shield_contact(track.origin, end, ally.position, shield.guard_facing))
			stop = minf(stop, contact * expected)
		if stop > 0.0:
			track.duration = stop
			tracks.append(track)
	return tracks

func _free(battle: BattalionBattle, unit: BattalionBattle.Soldier, landing: Vector2, occupants: Array[CombatTarget]) -> bool:
	if not battle._within_field(landing).is_equal_approx(landing) or not battle.cover.clear_travel(unit.position, landing, FormationCover.BODY_CLEARANCE - 0.05):
		return false
	for other in occupants:
		if other != unit and landing.distance_squared_to(other.position) < (unit.hit_radius + other.hit_radius) ** 2:
			return false
	return true

func _safe(unit: BattalionBattle.Soldier, direction: Vector2, distance: float, tracks: Array[Track]) -> bool:
	var duration := distance / SPEED
	var landing := unit.position + direction * distance
	for track in tracks:
		var moving_time := minf(duration, track.duration)
		var relative_end := track.origin + (track.velocity - direction * SPEED) * moving_time
		if BulletSimulation.body_contact(track.origin, relative_end, unit.position, unit.hit_radius) < INF:
			return false
		if track.duration > duration:
			var at_landing := track.origin + track.velocity * duration
			var final := track.origin + track.velocity * track.duration
			if BulletSimulation.body_contact(at_landing, final, landing, unit.hit_radius) < INF:
				return false
	return true

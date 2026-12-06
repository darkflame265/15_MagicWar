class_name ArcaneVolley
extends RefCounted

enum Projectile { BOLT, BEAM, SHELL }

const FRONT_INTERVAL := 0.36
const SURROUNDING_INTERVAL := 0.075
const WINDUP := 0.08
const TIME_EPSILON := 0.00001
const SURROUNDING := 3
const CONSTELLATION := 4
const CONSTELLATION_MIN_GAP := 0.032
const CONSTELLATION_MAX_GAP := 0.072
const PENDING_LIMIT := 16
static var _front_positions := [
	PackedVector2Array([Vector2(64, 0)]),
	PackedVector2Array([Vector2(64, -25), Vector2(64, 25)]),
	PackedVector2Array([Vector2(60, -60), Vector2(74, -20), Vector2(74, 20), Vector2(60, 60)]),
]

class Portal:
	var offset: Vector2
	var fire_at: float

var rank := 0
var beam_rank := 0
var shell_rank := 0
var slow_sigil := false
var auto_tracking := false
var ricochet := false
var regular_at := INF
var regular_offsets := PackedVector2Array()
var pending: Array[Portal] = []
var next_fire_at := 0.0
var _portal_index := 0

func projectile_type() -> Projectile:
	if shell_rank > 0:
		return Projectile.SHELL
	return Projectile.BEAM if beam_rank > 0 else Projectile.BOLT

func front_offsets() -> PackedVector2Array:
	return _front_positions[rank]

static func front_bolt_count(front_rank: int) -> int:
	return _front_positions[front_rank].size()

static func axis(player: Vector2, target: Vector2) -> Vector2:
	var direction := player.direction_to(target)
	return direction if direction != Vector2.ZERO else Vector2.RIGHT

static func world_offset(direction: Vector2, local: Vector2) -> Vector2:
	return direction * local.x + direction.orthogonal() * local.y

func fill_constellation(clock: float, rng: RandomNumberGenerator, first_fire: float) -> void:
	var deadline := maxf(clock, maxf(next_fire_at, first_fire)) if pending.is_empty() else pending[-1].fire_at
	while pending.size() < PENDING_LIMIT:
		var portal := Portal.new()
		deadline += rng.randf_range(CONSTELLATION_MIN_GAP, CONSTELLATION_MAX_GAP)
		portal.fire_at = deadline
		portal.offset = _constellation_offset(rng, _portal_index)
		_portal_index += 1
		pending.append(portal)

static func regular_interval(formation: int) -> float:
	return FRONT_INTERVAL if formation < SURROUNDING else SURROUNDING_INTERVAL

func reserve_regular(clock: float, deadline: float, radius: float, rng: RandomNumberGenerator, initial_windup := 0.0) -> void:
	if regular_at != INF or deadline - clock > WINDUP + TIME_EPSILON:
		return
	regular_at = deadline if deadline > clock + TIME_EPSILON else clock + initial_windup
	var saved := rng.state
	regular_offsets = _regular_offsets(radius, rng)
	rng.state = saved

func cancel_regular() -> void:
	regular_at = INF
	regular_offsets = PackedVector2Array()

func cancel_pending() -> void:
	cancel_regular()
	cancel_constellation()

func regular_positions(caster: Vector2, target: Vector2) -> PackedVector2Array:
	return portal_positions(caster, target, regular_offsets, rank < SURROUNDING)

func take_regular(caster: Vector2, target: Vector2, radius: float, rng: RandomNumberGenerator) -> PackedVector2Array:
	var offsets := _regular_offsets(radius, rng)
	if regular_at != INF:
		offsets = regular_offsets
	var positions := portal_positions(caster, target, offsets, rank < SURROUNDING)
	cancel_regular()
	return positions

func _regular_offsets(radius: float, rng: RandomNumberGenerator) -> PackedVector2Array:
	return PackedVector2Array([random_offset(radius, rng)]) if rank == SURROUNDING else front_offsets()

static func portal_positions(caster: Vector2, target: Vector2, offsets: PackedVector2Array, follows_aim := true) -> PackedVector2Array:
	var positions := PackedVector2Array()
	var heading := axis(caster, target)
	for offset in offsets:
		positions.append(caster + (world_offset(heading, offset) if follows_aim else offset))
	return positions

# Deterministic inward fallback, shared by preview and actual launch.
static func safe_origin(desired: Vector2, caster: Vector2, field: Rect2, cover: FormationCover) -> Vector2:
	var safe := field.grow(-18.0)
	var candidate := desired.clamp(safe.position, safe.end)
	if cover == null:
		return candidate
	for i in range(9):
		var point := candidate.lerp(caster, float(i) / 8.0)
		if safe.has_point(point) and cover.outside_ruins(point, caster, 18.0).is_equal_approx(point):
			return point
	return caster

static func range_circle(center: Vector2, radius: float) -> Vector3:
	return Vector3(center.x, center.y, radius)

static func distance_to_range(caster: Vector2, muzzle: Vector2, direction: Vector2, reach: float) -> float:
	var offset := muzzle - caster
	var projection := offset.dot(direction)
	return maxf(0.0, -projection + sqrt(maxf(0.0, projection * projection + reach * reach - offset.length_squared())))

static func random_offset(radius: float, rng: RandomNumberGenerator) -> Vector2:
	return Vector2.from_angle(rng.randf_range(0.0, TAU)) * (sqrt(rng.randf()) * radius)

static func _constellation_offset(rng: RandomNumberGenerator, index: int) -> Vector2:
	var lane := float(index % 4) - 1.5
	return Vector2(-rng.randf_range(78.0, 255.0), lane * 112.0 + rng.randf_range(-55.0, 55.0))

func cancel_constellation() -> void:
	pending.clear()

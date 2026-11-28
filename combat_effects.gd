class_name CombatEffects
extends RefCounted

const BODY := 0
const WALL := 1
const COUNTER := 2
const GUARD := 3
const PLAYER := 4
const SHIELD := 5
const ALLY := 6
const POOL_SIZE := 160
const REGULAR_SLOTS := 112
const TRAIL_SIZE := 15

class Spark:
	var point := Vector2.ZERO
	var velocity := Vector2.ZERO
	var time := -10.0
	var life := 0.0
	var ink := Color.WHITE
	var width := 1.0

var sparks: Array[Spark] = []
var trail := PackedVector2Array()
var trail_head := 0
var player_hit_at := -10.0
var player_hit_direction := Vector2.ZERO
var counter_at := -10.0
var counter_point := Vector2.ZERO
var _last_regular_at := -10.0
var _last_regular_point := Vector2.ZERO
var _last_guard_at := -10.0
var _last_guard_point := Vector2.ZERO
var _last_wall_at := -10.0
var _last_wall_point := Vector2.ZERO
var _regular_head := 0
var _priority_head := REGULAR_SLOTS
var _rng := RandomNumberGenerator.new()

func _init() -> void:
	for i in POOL_SIZE:
		sparks.append(Spark.new())
	trail.resize(TRAIL_SIZE)
	_rng.randomize()

static func now() -> float:
	return Time.get_ticks_usec() / 1000000.0

func reset(position: Vector2) -> void:
	for spark in sparks:
		spark.time = -10.0
	trail.fill(position)
	trail_head = 0
	player_hit_at = -10.0
	counter_at = -10.0
	_last_regular_at = -10.0
	_last_guard_at = -10.0
	_last_wall_at = -10.0

func record_position(position: Vector2) -> void:
	trail_head = (trail_head + 1) % TRAIL_SIZE
	trail[trail_head] = position

func draw_trail(canvas: CanvasItem, center: Vector2, speed: float, ink: Color) -> void:
	var strength := smoothstep(20.0, 315.0, speed)
	if strength <= 0.0:
		return
	var previous := center
	for age in range(1, TRAIL_SIZE):
		var point := trail[(trail_head + TRAIL_SIZE - age) % TRAIL_SIZE]
		var progress := float(age - 1) / (TRAIL_SIZE - 1)
		var fade := (1.0 - progress) * strength
		canvas.draw_line(previous, point, Color(ink, fade * 0.60), lerpf(2.0, 10.0, fade), true)
		previous = point
		if age % 3 == 0 and point.distance_squared_to(center) > 25.0:
			var size := 12.0 - progress * 7.0
			canvas.draw_colored_polygon(PackedVector2Array([point + Vector2.UP * size, point + Vector2.RIGHT * size, point + Vector2.DOWN * size, point + Vector2.LEFT * size]), Color(ink, fade * 0.54))

func emit_impact(point: Vector2, axis: Vector2, kind: int, time: float) -> bool:
	var direction := axis if axis != Vector2.ZERO else Vector2.RIGHT
	match kind:
		BODY:
			if time - _last_regular_at < 0.045 and point.distance_squared_to(_last_regular_point) < 52.0 * 52.0:
				return false
			_last_regular_at = time
			_last_regular_point = point
			_burst(point, direction, time, 4, Color("#ffd394"), 145.0, false, false)
		WALL:
			if time - _last_wall_at < 0.048 and point.distance_squared_to(_last_wall_point) < 54.0 * 54.0:
				return false
			_last_wall_at = time
			_last_wall_point = point
			_burst(point, direction, time, 5, Color("#84d8ff"), 150.0, true, false)
		GUARD:
			if time - _last_guard_at < 0.07 and point.distance_squared_to(_last_guard_point) < 54.0 * 54.0:
				return false
			_last_guard_at = time
			_last_guard_point = point
			_burst(point, direction, time, 9, Color("#9fffe1"), 220.0, true, true)
		COUNTER:
			if time - counter_at < 0.10 and point.distance_squared_to(counter_point) < 78.0 * 78.0:
				return false
			counter_at = time
			counter_point = point
			_burst(point, direction, time, 13, Color("#efd2ff"), 280.0, false, true)
		SHIELD:
			if time - _last_wall_at < 0.048 and point.distance_squared_to(_last_wall_point) < 54.0 * 54.0:
				return false
			_last_wall_at = time
			_last_wall_point = point
			_burst(point, direction.orthogonal(), time, 5, Color("#fff2b5"), 160.0, true, false)
		ALLY:
			if time - _last_regular_at < 0.045 and point.distance_squared_to(_last_regular_point) < 52.0 * 52.0:
				return false
			_last_regular_at = time
			_last_regular_point = point
			_burst(point, direction, time, 5, Color("#ffbc8e"), 155.0, false, false)
		PLAYER:
			if time - player_hit_at < 0.075:
				return false
			player_hit_at = time
			player_hit_direction = -direction
			_burst(point, -direction, time, 7, Color("#ff7b8a"), 180.0, false, true)
	return true

func _burst(point: Vector2, axis: Vector2, time: float, amount: int, ink: Color, speed: float, along_wall: bool, priority: bool) -> void:
	for i in amount:
		var slot := _priority_head if priority else _regular_head
		if priority:
			_priority_head = REGULAR_SLOTS + (_priority_head - REGULAR_SLOTS + 1) % (POOL_SIZE - REGULAR_SLOTS)
		else:
			_regular_head = (_regular_head + 1) % REGULAR_SLOTS
		var spark := sparks[slot]
		var facing := -axis if along_wall and i % 2 == 1 else axis
		var spread := 0.22 if along_wall else 0.90
		spark.point = point
		spark.velocity = facing.rotated(_rng.randf_range(-spread, spread)) * speed * _rng.randf_range(0.55, 1.25)
		spark.time = time
		spark.life = _rng.randf_range(0.11, 0.23) if priority else _rng.randf_range(0.08, 0.15)
		spark.ink = ink
		spark.width = _rng.randf_range(2.5, 4.8) if priority else _rng.randf_range(1.4, 2.6)

func draw_impacts(canvas: CanvasItem, time: float) -> void:
	for spark in sparks:
		var age := time - spark.time
		if age >= spark.life:
			continue
		var fade := 1.0 - age / spark.life
		var position := spark.point + spark.velocity * age * (0.6 + fade * 0.4)
		canvas.draw_line(position, position - spark.velocity * (0.018 + fade * 0.015), Color(spark.ink, fade), spark.width, true)
	var guard_age := time - _last_guard_at
	if guard_age < 0.11:
		var fade := 1.0 - guard_age / 0.11
		canvas.draw_circle(_last_guard_point, 4.0 + fade * 3.0, Color(0.85, 1.0, 0.96, fade), true, -1.0, true)
	var age := time - counter_at
	if age < 0.19:
		var fade := 1.0 - age / 0.19
		canvas.draw_arc(counter_point, lerpf(56.0, 10.0, fade), 0, TAU, 27, Color(0.94, 0.78, 1.0, fade), 3.0, true)

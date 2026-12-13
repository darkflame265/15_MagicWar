class_name PlayerPose
extends RefCounted

const ATLAS := preload("res://art/units/player/archmage_gold_atlas.webp")
const CELL := 192.0
const DISPLAY_SIZE := 54.0
const PIVOT := Vector2(96.0, 98.0)
const ATLAS_COLUMNS := 4
const DIRECTION_COUNT := 8
const STRIP_EDGES := [0.0, 0.48, 0.72, 1.0]
const CLOAK_WEIGHTS := [0.0, 0.0, 0.30, 1.0]
const TURN_STEP := PI / 4.0
const DIRECTION_SLOP := 0.085
const GLIDE_REFERENCE_SPEED := 380.0
const CAST_LIFE := 0.14
const CAST_MIN_GAP := 0.17
const ATTACK_WINDUP := 0.075
const ATTACK_RECOVERY := 0.12
const RESURRECTION_LIFE := 0.42
const DASH_ECHO_LIFE := 0.24
const ROBE_LIGHT := Color(1.06, 1.07, 1.10)

var _sector := 2
var _motion := Vector2.ZERO
var _lean := Vector2.ZERO
var _carry := Vector2.ZERO
var _previous_motion := Vector2.ZERO
var _attack_amount := 0.0
var _resurrection_at := -INF
var _dash_blend := 0.0
var _dashing := false
var _phase := 0.0
var _cast_direction := Vector2.ZERO
var _cast_at := -INF
var _uvs: Array[PackedVector2Array] = []
var _quad := PackedVector2Array([Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO])
var _ink := PackedColorArray([Color.WHITE])

func _init() -> void:
	var atlas_size := ATLAS.get_size()
	for pose in 2:
		for direction in DIRECTION_COUNT:
			var cell := _region(direction, pose == 1)
			var left := cell.position.x + 0.5
			var right := cell.end.x - 0.5
			for i in range(STRIP_EDGES.size() - 1):
				var top := cell.position.y + 0.5 + (CELL - 1.0) * float(STRIP_EDGES[i])
				var bottom := cell.position.y + 0.5 + (CELL - 1.0) * float(STRIP_EDGES[i + 1])
				_uvs.append(PackedVector2Array([Vector2(left, top) / atlas_size, Vector2(right, top) / atlas_size,
					Vector2(right, bottom) / atlas_size, Vector2(left, bottom) / atlas_size]))

func reset() -> void:
	_sector = 2
	_phase = 0.0
	settle()

func settle(facing := Vector2.ZERO) -> void:
	_motion = Vector2.ZERO
	_lean = Vector2.ZERO
	_carry = Vector2.ZERO
	_previous_motion = Vector2.ZERO
	_attack_amount = 0.0
	_resurrection_at = -INF
	_dash_blend = 0.0
	_dashing = false
	_cast_at = -INF
	_cast_direction = Vector2.ZERO
	_face(facing, true)

func advance(delta: float, movement: Vector2, aim: Vector2, dashing: bool, clock: float, move_intent := Vector2.ZERO) -> void:
	_dashing = dashing
	var speed := movement.length()
	var heading := movement if speed >= 24.0 else Vector2.ZERO
	if not dashing:
		if aim.length_squared() > 12.0 ** 2:
			heading = aim
		elif clock - _cast_at < CAST_LIFE:
			heading = _cast_direction
		elif move_intent != Vector2.ZERO:
			heading = move_intent
	_face(heading, dashing)
	var blend := 1.0 - exp(-delta * 15.0)
	var motion := movement.limit_length(GLIDE_REFERENCE_SPEED) / GLIDE_REFERENCE_SPEED
	_motion = _motion.lerp(motion, blend)
	# Keep direction selection immediate. Only the cloth retains velocity from the turn.
	var impulse := _previous_motion - motion
	_carry = (_carry + impulse * 4.0).limit_length(6.0) * exp(-delta * 12.0)
	_previous_motion = motion
	var holding := aim.length_squared() > 12.0 ** 2 and not dashing
	var duration := ATTACK_WINDUP if holding else ATTACK_RECOVERY
	_attack_amount = move_toward(_attack_amount, float(holding), delta / duration)
	_dash_blend = move_toward(_dash_blend, float(dashing), delta * (15.0 if dashing else 9.0))
	_lean = _lean.lerp(_motion * (2.7 + 3.0 * _dash_blend), blend)
	_phase = fposmod(_phase + delta * (3.5 + _motion.length() * 2.3), TAU)

func cast(heading: Vector2, clock: float) -> void:
	if heading.length_squared() <= 12.0 ** 2 or clock - _cast_at < CAST_MIN_GAP:
		return
	_cast_direction = heading.normalized()
	_cast_at = clock
	if not _dashing:
		_face(heading, true)

func resurrect(clock: float) -> void:
	_resurrection_at = clock

func resurrection_progress(clock: float) -> float:
	var age := clock - _resurrection_at
	return age / RESURRECTION_LIFE if age >= 0.0 and age < RESURRECTION_LIFE else 0.0

# Return the actual displayed eight-way heading, including cast/attack turns.
func facing_direction() -> Vector2:
	return Vector2.RIGHT.rotated(float(_sector) * TURN_STEP)

static func sector_for(direction: Vector2) -> int:
	return posmod(roundi(direction.angle() / TURN_STEP), DIRECTION_COUNT)

func _face(direction: Vector2, immediate: bool) -> void:
	if direction == Vector2.ZERO:
		return
	if immediate or absf(angle_difference(float(_sector) * TURN_STEP, direction.angle())) > TURN_STEP * 0.5 + DIRECTION_SLOP:
		_sector = sector_for(direction)

func render_key(clock: float,hit: float,hit_direction: Vector2,attack_pose: bool,opacity: float) -> Array:
	var age:=clock-_cast_at
	return [_sector,_motion,_lean,_carry,_attack_amount,resurrection_progress(clock),_dash_blend,_phase,_cast_direction,age if not attack_pose and age>=0.0 and age<CAST_LIFE else INF,hit,hit_direction,attack_pose,opacity]

func draw(canvas: CanvasItem, center: Vector2, clock: float, hit: float, hit_direction: Vector2, attack_pose: bool, opacity := 1.0) -> void:
	var speed := _motion.length()
	var ritual := resurrection_progress(clock)
	var ritual_open := sin(PI * ritual)
	var bob := sin(_phase) * lerpf(1.15, 2.0, speed) * (1.0 - ritual_open * 0.55)
	var cast_age := clock - _cast_at
	var gesture := sin(PI * cast_age / CAST_LIFE) if not attack_pose and cast_age >= 0.0 and cast_age < CAST_LIFE else 0.0
	var facing := facing_direction()
	var attack := smoothstep(0.0, 1.0, _attack_amount)
	var casting := _attack_amount >= 0.53 and not _dashing
	# Anticipation loads backward before the held casting frame opens.
	var anticipation := sin(PI * clampf(attack / 0.53, 0.0, 1.0)) if not casting else 0.0
	var body := center + Vector2(0, -2.0 + bob - ritual_open * 1.8) + _lean 		+ facing * (attack * 1.65 - anticipation * 1.35) + _cast_direction * gesture * 2.0 + hit_direction * hit * 2.0
	var shadow_scale := 1.0 + bob * 0.06
	canvas.draw_set_transform(center + Vector2(0, 13.0), 0.0, Vector2(shadow_scale, shadow_scale * 0.40))
	canvas.draw_circle(Vector2.ZERO, 19.5, Color("#080e175f"), true, -1.0, true)
	canvas.draw_circle(Vector2.ZERO, 13.0, Color("#050a136e"), true, -1.0, true)
	canvas.draw_set_transform(Vector2.ZERO)

	var body_roll := _motion.x * (0.054 + 0.13 * _dash_blend) - _carry.x * 0.008 		+ _cast_direction.x * gesture * 0.038 + facing.x * (attack * 0.030 - anticipation * 0.025)
	var drift := -_motion * (3.8 + 5.3 * _dash_blend) + _carry
	drift.x += sin(_phase * 2.0) * (0.55 + speed * 1.45)
	var ink := ROBE_LIGHT.lerp(Color(1.36, 0.78, 0.87), clampf(hit, 0.0, 1.0) * 0.58)
	ink.a = opacity
	var stretch := Vector2(1.0 + _dash_blend * 0.05, 1.0 - _dash_blend * 0.07 - anticipation * 0.025)
	if ritual_open > 0.0:
		ink = ink.lerp(Color(1.13, 1.0, 1.33, opacity), ritual_open * 0.55)
		var core := body + Vector2(facing.x * 4.0, 4.0)
		canvas.draw_circle(core, 9.0 + ritual_open * 4.0, Color(0.58, 0.37, 0.92, ritual_open * 0.13 * opacity), true, -1.0, true)
	canvas.draw_set_transform(body, body_roll, stretch)
	_draw_cloak(canvas, drift, ink, casting, ritual_open * 3.2)
	canvas.draw_set_transform(Vector2.ZERO)

func _draw_cloak(canvas: CanvasItem, drift: Vector2, ink: Color, casting: bool, opening: float) -> void:
	var scale := DISPLAY_SIZE / CELL
	var bounds := Rect2(-PIVOT * scale, Vector2.ONE * DISPLAY_SIZE)
	_ink[0] = ink
	var strip_count := STRIP_EDGES.size() - 1
	var pose_offset := (_sector + (DIRECTION_COUNT if casting else 0)) * strip_count
	for i in strip_count:
		var top := Vector2(0, float(STRIP_EDGES[i]) * DISPLAY_SIZE) + drift * float(CLOAK_WEIGHTS[i])
		var bottom := Vector2(0, float(STRIP_EDGES[i + 1]) * DISPLAY_SIZE) + drift * float(CLOAK_WEIGHTS[i + 1])
		var top_spread := Vector2.RIGHT * opening * float(CLOAK_WEIGHTS[i])
		var bottom_spread := Vector2.RIGHT * opening * float(CLOAK_WEIGHTS[i + 1])
		_quad[0] = bounds.position + top - top_spread
		_quad[1] = Vector2(bounds.end.x, bounds.position.y) + top + top_spread
		_quad[2] = Vector2(bounds.end.x, bounds.position.y) + bottom + bottom_spread
		_quad[3] = bounds.position + bottom - bottom_spread
		canvas.draw_polygon(_quad, _ink, _uvs[pose_offset + i], ATLAS)

func draw_dash_echoes(canvas: CanvasItem, center: Vector2, dash: FlightDash, clock: float) -> void:
	var age := clock - dash.started_at
	if age < 0.0 or age >= DASH_ECHO_LIFE or center.distance_squared_to(dash.origin) < 7.0 ** 2:
		return
	var sector := sector_for(dash.direction)
	var scale := DISPLAY_SIZE / CELL
	var frame := _region(sector)
	for i in range(3, 0, -1):
		var weight := i * 0.20
		var point := center.lerp(dash.origin, weight) + Vector2(0, -1.8)
		var size := 1.0 - weight * 0.21
		var alpha := (1.0 - age / DASH_ECHO_LIFE) * (0.54 - weight * 0.43)
		canvas.draw_set_transform(point, dash.direction.x * 0.12, Vector2.ONE * size)
		canvas.draw_texture_rect_region(ATLAS, Rect2(-PIVOT * scale, Vector2.ONE * DISPLAY_SIZE),
			frame, Color(0.83, 1.12, 1.4, alpha))
	canvas.draw_set_transform(Vector2.ZERO)

static func _region(sector: int, casting := false) -> Rect2:
	var cell := sector + (DIRECTION_COUNT if casting else 0)
	return Rect2(Vector2(cell % ATLAS_COLUMNS, floori(float(cell) / ATLAS_COLUMNS)) * CELL, Vector2.ONE * CELL)

class_name PlayerPose
extends RefCounted

enum FlightPose { GATHER, LIFT, BRAKE, RECOVER }
const EAST_FLIGHT := preload("res://art/units/player/archmage_flight_east.webp")
const MotionFrames := preload("res://ui/combat/player_motion_frames.gd")
# Only complete, reviewed direction sets. Keep the asymmetric original for the rest.
const GLIDES := [
	[preload("res://art/units/player/archmage_glide_east_01.webp"),
	 preload("res://art/units/player/archmage_glide_east_02.webp"),
	 preload("res://art/units/player/archmage_glide_east_03.webp")],
	[preload("res://art/units/player/archmage_glide_southeast_01.webp"),
	 preload("res://art/units/player/archmage_glide_southeast_02.webp"),
	 preload("res://art/units/player/archmage_glide_southeast_03.webp")],
]
const ATLAS := preload("res://art/units/player/archmage_gold_atlas.webp")
const RESURRECTION_SPRITES := [
	preload("res://art/units/player/archmage_resurrection_east.webp"),
	preload("res://art/units/player/archmage_resurrection_southeast.webp"),
	preload("res://art/units/player/archmage_resurrection.webp"),
	preload("res://art/units/player/archmage_resurrection_northeast.webp"),
	preload("res://art/units/player/archmage_resurrection_north.webp"),
]
const RESURRECTION_FRAMES := [0, 1, 2, 1, 0, 3, 4, 3]
const RESURRECTION_FLIPS := [false, false, false, true, true, true, false, false]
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
const RESURRECTION_LIFE := 0.43
const RESURRECTION_HEIGHT := 50.0
const DASH_ECHO_LIFE := 0.24
const ROBE_LIGHT := Color(1.06, 1.07, 1.10)

var _frames := MotionFrames.new()
var _transition := -1
var _pitch := Vector2.ZERO
var _sector := 2
var _motion := Vector2.ZERO
var _lean := Vector2.ZERO
var _dash_blend := 0.0
var _dashing := false
var _phase := 0.0
var _cast_direction := Vector2.ZERO
var _cast_at := -INF
var _resurrection_at := -INF
var _resurrection_sector := 2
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
	_dash_blend = 0.0
	_dashing = false
	_cast_at = -INF
	_resurrection_at = -INF
	_cast_direction = Vector2.ZERO
	_face(facing, true)
	_frames.reset(_sector)
	_transition = -1
	_pitch = Vector2.ZERO

func advance(delta: float, movement: Vector2, aim: Vector2, dashing: bool, clock: float,
		intent := Vector2.INF, traveled := true, busy := false) -> void:
	_dashing = dashing
	var speed := movement.length()
	var heading := movement if speed >= 24.0 else Vector2.ZERO
	if not dashing:
		if aim.length_squared() > 12.0 ** 2:
			heading = aim
		elif clock - _cast_at < CAST_LIFE:
			heading = _cast_direction
	_face(heading, dashing)
	var blend := 1.0 - exp(-delta * 15.0)
	var target := movement.normalized() * minf(speed / GLIDE_REFERENCE_SPEED, 1.0) if traveled else Vector2.ZERO
	var suspended := busy or dashing or not aim.is_zero_approx() or clock - _cast_at < CAST_LIFE or resurrection_progress(clock) >= 0.0
	_frames.advance(delta, movement if traveled else Vector2.ZERO, movement if intent == Vector2.INF else intent, _sector, suspended)
	var previous := _transition
	_transition = -1
	if _sector == 0:
		if _frames.clip == &"move_start" and traveled and target.x > 0.0:
			_transition = _frames.frame
		elif _frames.clip == &"move_stop" and _frames.frame < 2:
			# A tap or blocked input should never show a full-speed brake.
			if _frames.frame == 0 and (previous == FlightPose.BRAKE or (previous != FlightPose.RECOVER and _motion.x > 0.30)):
				_transition = FlightPose.BRAKE
			elif previous >= 0 or _motion.x > 0.045:
				_transition = FlightPose.RECOVER
	# The velocity lag changes sign on braking. Filter it once more so instant
	# movement upgrades and reversals cannot snap the hood between extremes.
	var impulse := (target - _motion).limit_length()
	_pitch = Vector2.ZERO if suspended else _pitch.lerp(impulse, 1.0 - exp(-delta * 23.0))
	_motion = _motion.lerp(target, blend)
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
	_resurrection_sector = _sector

func resurrection_progress(clock: float) -> float:
	var age := clock - _resurrection_at
	return age / RESURRECTION_LIFE if age >= 0.0 and age < RESURRECTION_LIFE else -1.0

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

func _movement_visible(clock: float, attacking: bool) -> bool:
	return not attacking and not _dashing and clock - _cast_at >= CAST_LIFE and resurrection_progress(clock) < 0.0 and _frames.sector == _sector

func _glide_frame(clock: float, attacking: bool) -> int:
	if not _movement_visible(clock, attacking):
		return -1
	if _frames.clip != &"glide" or _sector >= GLIDES.size():
		return -1
	return _frames.frame

func render_key(clock: float,hit: float,hit_direction: Vector2,attack_pose: bool,opacity: float) -> Array:
	var age:=clock-_cast_at
	return [_sector,_motion,_lean,_dash_blend,_phase,resurrection_progress(clock),_resurrection_sector,_cast_direction,age if not attack_pose and age>=0.0 and age<CAST_LIFE else INF,hit,hit_direction,attack_pose,opacity,_pitch,_transition,_glide_frame(clock,attack_pose)]

func draw(canvas: CanvasItem, center: Vector2, clock: float, hit: float, hit_direction: Vector2, attack_pose: bool, opacity := 1.0) -> void:
	var speed := _motion.length()
	var bob := sin(_phase) * lerpf(1.6, 2.5, speed)
	var cast_age := clock - _cast_at
	var gesture := sin(PI * cast_age / CAST_LIFE) if not attack_pose and cast_age >= 0.0 and cast_age < CAST_LIFE else 0.0
	var body := center + Vector2(0, -1.8 + bob) + _lean + _cast_direction * gesture * 3.0 + hit_direction * hit * 2.0
	var shadow_scale := 1.0 + bob * 0.05
	canvas.draw_set_transform(center + Vector2(2.5, 13.0) + _lean * 0.25, 0.0, Vector2(shadow_scale, shadow_scale * 0.47))
	canvas.draw_circle(Vector2.ZERO, 19.5, Color("#080e175f"), true, -1.0, true)
	canvas.draw_circle(Vector2.ZERO, 13.0, Color("#050a136e"), true, -1.0, true)
	canvas.draw_set_transform(Vector2.ZERO)

	var body_roll := _motion.x * (0.054 + 0.13 * _dash_blend) + _cast_direction.x * gesture * 0.038
	var drift := -_motion * (3.8 + 5.3 * _dash_blend)
	drift.x += sin(_phase * 2.0) * (1.0 + speed * 1.8)
	var ink := ROBE_LIGHT.lerp(Color(1.36, 0.78, 0.87), clampf(hit, 0.0, 1.0) * 0.58)
	ink.a = opacity
	var ritual := resurrection_progress(clock)
	if ritual >= 0.0 and not _dashing:
		_draw_resurrection(canvas, center, ritual, ink)
		return
	var frame := _glide_frame(clock, attack_pose)
	var transition := _transition if _movement_visible(clock, attack_pose) else -1
	if transition >= 0:
		# Acceleration and counter-lean are already in the full-body drawings.
		body_roll = 0.0
	elif not attack_pose and not _dashing and cast_age >= CAST_LIFE:
		# Once the painted recovery has settled, avoid a second recoil
		# while physical deceleration finishes.
		if _sector != 0 or _frames.clip != &"move_stop":
			body_roll += _pitch.x * 0.23
			body.y += _pitch.y * 4.0 - _pitch.length() * 2.0
			drift -= _pitch * 4.0
	var stretch := Vector2(1.0 + _dash_blend * 0.05, 1.0 - _dash_blend * 0.07)
	canvas.draw_set_transform(body, body_roll, stretch)
	if transition >= 0:
		var destination := Rect2(-PIVOT * (DISPLAY_SIZE / CELL), Vector2.ONE * DISPLAY_SIZE)
		canvas.draw_texture_rect_region(EAST_FLIGHT, destination, Rect2(transition * CELL, 0, CELL, CELL), ink)
	elif frame >= 0:
		# The painted hem already carries the cloth motion. Never warp it again.
		var bounds := Rect2(-PIVOT * (DISPLAY_SIZE / CELL), Vector2.ONE * DISPLAY_SIZE)
		canvas.draw_texture_rect(GLIDES[_sector][frame], bounds, false, ink)
	else:
		_draw_cloak(canvas, drift, ink, attack_pose)
	canvas.draw_set_transform(Vector2.ZERO)

func _draw_resurrection(canvas: CanvasItem, center: Vector2, phase: float, ink: Color) -> void:
	var lift := smoothstep(0.0, 0.20, phase) * (1.0 - smoothstep(0.64, 1.0, phase))
	var sprite: Texture2D = RESURRECTION_SPRITES[RESURRECTION_FRAMES[_resurrection_sector]]
	var width := RESURRECTION_HEIGHT * sprite.get_width() / sprite.get_height()
	var top_left := Vector2(-width * 0.5, 21.0 - RESURRECTION_HEIGHT - lift * 4.0)
	var mirror_x := -1.0 if RESURRECTION_FLIPS[_resurrection_sector] else 1.0
	canvas.draw_set_transform(center, 0.0, Vector2(mirror_x, 1.0))
	canvas.draw_texture_rect(sprite, Rect2(top_left, Vector2(width, RESURRECTION_HEIGHT)), false, ink)
	canvas.draw_set_transform(Vector2.ZERO)

func _draw_cloak(canvas: CanvasItem, drift: Vector2, ink: Color, casting: bool) -> void:
	var scale := DISPLAY_SIZE / CELL
	var bounds := Rect2(-PIVOT * scale, Vector2.ONE * DISPLAY_SIZE)
	_ink[0] = ink
	var strip_count := STRIP_EDGES.size() - 1
	var pose_offset := (_sector + (DIRECTION_COUNT if casting else 0)) * strip_count
	for i in strip_count:
		var top := Vector2(0, float(STRIP_EDGES[i]) * DISPLAY_SIZE) + drift * float(CLOAK_WEIGHTS[i])
		var bottom := Vector2(0, float(STRIP_EDGES[i + 1]) * DISPLAY_SIZE) + drift * float(CLOAK_WEIGHTS[i + 1])
		_quad[0] = bounds.position + top
		_quad[1] = Vector2(bounds.end.x, bounds.position.y) + top
		_quad[2] = Vector2(bounds.end.x, bounds.position.y) + bottom
		_quad[3] = bounds.position + bottom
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

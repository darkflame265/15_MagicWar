class_name ResurrectionFx
extends RefCounted

const VIOLET := Color("#b686f5")
const JADE := Color("#93f5cd")
const PALE := Color("#ebdfff")
const RING_DURATION := 0.56
const INTRO_RING_RADIUS := 180.0
const GLOBAL_DURATION := 0.9
const LOCAL_WAVE_DURATION := 0.70
const LOCAL_WAVE_FADE := 0.12
const GRAVE_TRANSITION_DURATION := 0.20
const PLAYER_RISE_DURATION := SkeletonInfantry.RISE_TIME
const RANGE_DURATION := 1.1
const RANGE_FADE_START := 0.48
const NOTICE_DURATION := 1.6
const RECOVERY_DURATION := 0.62
const PRIEST_RELEASE := 0.58
const RING_TEXTURE_RADIUS := 0.4140625
const DETAIL_BUDGET := 12

class Quads:
	const STRIDE := 12
	var mesh := MultiMesh.new()
	var buffer := PackedFloat32Array()
	var count := 0

	func _init(quad: QuadMesh) -> void:
		mesh.transform_format = MultiMesh.TRANSFORM_2D
		mesh.use_colors = true
		mesh.mesh = quad

	func add(center: Vector2, size: Vector2, ink: Color) -> void:
		if count == mesh.instance_count:
			mesh.instance_count = maxi(16, mesh.instance_count * 2)
			buffer.resize(mesh.instance_count * STRIDE)
		var offset := count * STRIDE
		buffer[offset] = size.x
		buffer[offset + 3] = center.x
		buffer[offset + 5] = size.y
		buffer[offset + 7] = center.y
		buffer[offset + 8] = ink.r
		buffer[offset + 9] = ink.g
		buffer[offset + 10] = ink.b
		buffer[offset + 11] = ink.a
		count += 1

	func submit(canvas: CanvasItem, texture: Texture2D) -> void:
		if count > 0:
			mesh.buffer = buffer
			mesh.visible_instance_count = count
			canvas.draw_multimesh(mesh, texture)
		count = 0

static var _quad: QuadMesh
static var _ring_texture: Texture2D
static var _beam_texture: Texture2D
# Rendering resources must outlive retained CanvasItem commands. Stage FX
# own gameplay/animation state, but the active arena owns the render pool.
# Standalone users keep their own pool; no shared global mutable buffers.
class RenderPool:
	var rise_layers: Array[Quads] = []
	var landing_rings: Quads
	var landing_beams: Quads

var _render_pool := RenderPool.new()
var _rise_layer_index := 0
var _rise_details_left := DETAIL_BUDGET

func set_render_pool(pool: RenderPool) -> void:
	_render_pool = pool

var _from := Vector2.ZERO
var _center := Vector2.ZERO
var _cast_at := -INF
var _global := false
var _raised := PackedVector2Array()
var _wave_reach := 0.0
var _range_at := -INF
var _range_origin := Vector2.ZERO
var _range_valid := false
var _local_cast := false
var _raised_at := PackedFloat32Array()
var _raised_graves := PackedVector2Array()
var _last_landing_at := -INF
var _first_live_landing := 0

static func prepare_batches() -> void:
	if _quad != null:
		return
	_quad = QuadMesh.new()
	_quad.size = Vector2.ONE
	var ring := Image.create_empty(128, 128, false, Image.FORMAT_RGBA8)
	for y in 128:
		for x in 128:
			var distance := absf((Vector2(x, y) + Vector2.ONE * 0.5 - Vector2.ONE * 64.0).length() - RING_TEXTURE_RADIUS * 128.0)
			ring.set_pixel(x, y, Color(Color.WHITE, 1.0 - smoothstep(2.0, 5.0, distance)))
	_ring_texture = ImageTexture.create_from_image(ring)
	var beam := Image.create_empty(48, 32, false, Image.FORMAT_RGBA8)
	for y in 32:
		var end_fade := smoothstep(0.0, 2.0, minf(y + 0.5, 31.5 - y))
		for x in 48:
			var across := absf(x + 0.5 - 24.0) / 24.0
			var core := 1.0 - smoothstep(0.10, 0.20, across)
			var halo := (1.0 - smoothstep(0.12, 1.0, across)) * 0.24
			beam.set_pixel(x, y, Color(Color.WHITE, end_fade * maxf(core, halo)))
	_beam_texture = ImageTexture.create_from_image(beam)

func begin_draw() -> void:
	_rise_layer_index = 0
	_rise_details_left = DETAIL_BUDGET

func draw_rise_layer(canvas: CanvasItem, points: PackedVector3Array, total_visible: int, player: Vector2) -> void:
	if points.is_empty():
		return
	prepare_batches()
	# Separate meshes let buildings stay between the original depth slices.
	if _rise_layer_index >= _render_pool.rise_layers.size():
		_render_pool.rise_layers.append(Quads.new(_quad))
	var rings := _render_pool.rise_layers[_rise_layer_index]
	_rise_layer_index += 1
	var density_fade := 1.0 - smoothstep(18.0, 80.0, total_visible)
	for marker in points:
		var point := Vector2(marker.x, marker.y)
		var progress := marker.z
		var foot := point + Vector2(0.0, 9.0)
		var fade := 1.0 - progress
		_add_ring(rings, foot, lerpf(13.0, 24.0, progress), 0.48, 0.82 * fade)
		var detail := density_fade * (1.0 - smoothstep(180.0 ** 2, 460.0 ** 2, point.distance_squared_to(player)))
		if detail > 0.04 and _rise_details_left > 0:
			_rise_details_left -= 1
			for index in 3:
				var drift := Vector2.from_angle(index * TAU / 3.0 + 0.6) * Vector2(1.0, 0.5)
				var dust := foot + drift * (7.0 + progress * 19.0) - Vector2(0.0, sin(progress * PI) * (8.0 + index * 4.0))
				canvas.draw_circle(dust, lerpf(2.7, 1.2, progress), Color("#b79b78", fade * detail * 0.76))
	rings.submit(canvas, _ring_texture)

static func _add_ring(batch: Quads, foot: Vector2, radius: float, flatten: float, alpha: float, ink := JADE) -> void:
	var size := radius / RING_TEXTURE_RADIUS
	batch.add(foot, Vector2(size, size * flatten), Color(ink, alpha))

func cast(origin: Vector2, center: Vector2, clock: float) -> void:
	_local_cast = false
	_range_at = -INF
	_global = false
	_raised.clear()
	_raised_at.clear()
	_raised_graves.clear()
	_first_live_landing = 0
	_from = origin
	_center = center
	_cast_at = clock

func cast_global(origin: Vector2, raised: PackedVector2Array, field: Rect2, clock: float) -> void:
	_local_cast = false
	_range_at = -INF
	_global = true
	_from = origin
	_center = origin
	_cast_at = clock
	_raised.clear()
	_raised_at.clear()
	_raised_graves.clear()
	_first_live_landing = 0
	_last_landing_at = clock
	add_global_landings(raised, clock)
	_wave_reach = 0.0
	for corner: Vector2 in [field.position, field.end, Vector2(field.position.x, field.end.y), Vector2(field.end.x, field.position.y)]:
		_wave_reach = maxf(_wave_reach, origin.distance_to(corner))

# Fixed at cast origin, never follows the player or implies a lasting zone.
func show_range(origin: Vector2, clock: float, accepted: bool) -> void:
	_range_origin = origin
	_range_at = clock
	_range_valid = accepted

func range_alpha(clock: float) -> float:
	var age := clock - _range_at
	if age < 0.0 or age >= RANGE_DURATION:
		return 0.0
	return (0.82 if _range_valid else 0.35) * (1.0 - smoothstep(RANGE_FADE_START, RANGE_DURATION, age))

func cast_local(origin: Vector2, clock: float) -> void:
	cast_global(origin, PackedVector2Array(), Rect2(origin, Vector2.ZERO), clock)
	_local_cast = true
	_wave_reach = BattleSpells.RESURRECTION_RADIUS

func add_global_landings(points: PackedVector2Array, clock: float) -> void:
	for point in points:
		_add_landing(Vector2.INF, point, clock)

func add_player_landing(grave: Vector2, point: Vector2, clock: float) -> void:
	_add_landing(grave, point, clock)

func _add_landing(grave: Vector2, point: Vector2, clock: float) -> void:
	_raised.append(point)
	_raised_graves.append(grave)
	_raised_at.append(clock)
	_last_landing_at = clock

func may_draw(clock: float) -> bool:
	if range_alpha(clock)>0.0:return true
	var age:=clock-_cast_at
	if _global:return age>=0.0 and age<=maxf(GLOBAL_DURATION,_last_landing_at-_cast_at+GLOBAL_DURATION)
	return age<RING_DURATION

func draw(canvas: CanvasItem, clock: float) -> void:
	var alpha := range_alpha(clock)
	if alpha > 0.0:
		var ink := JADE if _range_valid else Color("#a3afb0")
		canvas.draw_arc(_range_origin, BattleSpells.RESURRECTION_RADIUS, 0.0, TAU, 96, Color(ink, alpha * 0.28), 6.0, true)
		canvas.draw_arc(_range_origin, BattleSpells.RESURRECTION_RADIUS, 0.0, TAU, 96, Color(ink, alpha), 2.0, true)
	var age := clock - _cast_at
	if _global:
		_draw_global(canvas, age)
		return
	if age >= RING_DURATION:
		return
	var fade := 1.0 - age / RING_DURATION
	var radius := INTRO_RING_RADIUS
	var sweep := smoothstep(0.0, 0.29, age)
	canvas.draw_arc(_center, radius, 0.0, TAU, 64, Color(VIOLET, fade * 0.32), 7.0, true)
	canvas.draw_arc(_center, radius, -PI * 0.5, -PI * 0.5 + TAU * maxf(sweep, 0.03), 64, Color(PALE, fade * 0.85), 2.7, true)
	canvas.draw_arc(_center, radius - 9.0, 0.0, TAU, 64, Color(VIOLET, fade * 0.48), 1.2, true)
	for i in 8:
		var axis := Vector2.from_angle(i * TAU / 8.0)
		var root := _center + axis * (radius - 8.0)
		canvas.draw_line(root, root + axis * (11.0 + sweep * 5.0), Color(JADE, fade), 1.9, true)
	if age < 0.25:
		var aim := _from.direction_to(_center)
		var origin := _from + aim * 22.0
		draw_emblem(canvas, origin, lerpf(25.0, 8.0, age / 0.25), 1.0 - age / 0.25)

func _draw_global(canvas: CanvasItem, age: float) -> void:
	if age < 0.0 or age > maxf(GLOBAL_DURATION, _last_landing_at - _cast_at + GLOBAL_DURATION):
		return
	var progress := clampf(age / GLOBAL_DURATION, 0.0, 1.0)
	var fade := 1.0 - progress
	var radius := lerpf(28.0, _wave_reach, progress)
	if _local_cast:
		_draw_local_wave(canvas, age)
	elif age < GLOBAL_DURATION:
		canvas.draw_arc(_from, radius, 0.0, TAU, 96, Color(JADE, fade * 0.38), 9.0, true)
		canvas.draw_arc(_from, radius, 0.0, TAU, 96, Color(JADE, fade * 0.84), 2.5, true)
	if age < 0.35 and not _local_cast:
		draw_emblem(canvas, _from, lerpf(24.0, 44.0, age / 0.35), 1.0 - age / 0.35)
	prepare_batches()
	if _render_pool.landing_rings == null:
		_render_pool.landing_rings = Quads.new(_quad)
		_render_pool.landing_beams = Quads.new(_quad)
	var view := canvas.get_global_transform_with_canvas().affine_inverse() * canvas.get_viewport_rect()
	var view_margin := view.grow(105.0)
	var cutoff := _cast_at + age - GLOBAL_DURATION
	while _first_live_landing < _raised_at.size() and _raised_at[_first_live_landing] <= cutoff:
		_first_live_landing += 1
	var grave_details_left := DETAIL_BUDGET
	var soul_details_left := DETAIL_BUDGET
	for i in range(_first_live_landing, _raised.size()):
		var landing_age := _cast_at + age - _raised_at[i]
		var grave := _raised_graves[i]
		if grave.is_finite():
			if landing_age >= 0.0 and landing_age < GRAVE_TRANSITION_DURATION and view_margin.has_point(grave):
				_draw_grave_transition(canvas, grave, landing_age, grave_details_left > 0)
				grave_details_left -= 1
			var landing := _raised[i]
			if landing_age >= 0.08 and landing_age < PLAYER_RISE_DURATION and view_margin.has_point(landing):
				var rise := clampf(landing_age / PLAYER_RISE_DURATION, 0.0, 1.0)
				var ring_alpha := smoothstep(0.2, 0.4, rise) * (1.0 - smoothstep(0.51, 1.0, rise))
				_add_ring(_render_pool.landing_rings, landing + Vector2(0.0, 9.0),
					lerpf(12.0, 24.0, rise), 0.48, 0.83 * ring_alpha, VIOLET)
				if soul_details_left > 0 and ring_alpha > 0.01:
					soul_details_left -= 1
					_draw_soul_trails(canvas, grave, landing, rise, ring_alpha)
			continue
		var foot := _raised[i] + Vector2(0.0, 8.0)
		if not view_margin.has_point(foot):
			continue
		var local := clampf((age - (_raised_at[i] - _cast_at)) / GLOBAL_DURATION, 0.0, 1.0)
		var alpha := 1.0 - local
		var height := lerpf(26.0, 92.0, local)
		_render_pool.landing_beams.add(foot - Vector2(0.0, height * 0.5), Vector2(16.0, height), Color(JADE, alpha * 0.72))
		_add_ring(_render_pool.landing_rings, foot, lerpf(12.0, 33.0, local), 1.0, alpha * 0.7)
	_render_pool.landing_beams.submit(canvas, _beam_texture)
	_render_pool.landing_rings.submit(canvas, _ring_texture)

static func _draw_soul_trails(canvas: CanvasItem, grave: Vector2, landing: Vector2, rise: float, alpha: float) -> void:
	# A displaced landing still draws its light from the original grave.
	var t := smoothstep(0.20, 0.94, rise)
	var center := grave.lerp(landing, smoothstep(0.20, 0.54, rise))
	for i in 3:
		var side := float(i - 1)
		var offset := Vector2(side * (5.0 + 9.0 * sin(PI * t)), 4.0 - t * (33.0 + 7.0 * i))
		var spark := center + offset
		var tail := spark + Vector2(-side * 2.0, 3.0 + t * 5.0)
		canvas.draw_line(tail, spark, Color(VIOLET, alpha * 0.65), 1.7, true)
		canvas.draw_circle(spark, 1.6 - 0.6 * t, Color(PALE, alpha), true, -1.0, true)

static func player_rise_opacity(progress: float) -> float:
	return smoothstep(0.24, 0.54, progress)

static func _draw_grave_transition(canvas: CanvasItem, grave: Vector2, age: float, detail: bool) -> void:
	var collapse := smoothstep(0.10, GRAVE_TRANSITION_DURATION, age)
	var glow := smoothstep(0.0, 0.045, age) * (1.0 - collapse)
	var notch := grave + Vector2(-1.0, -13.0 + 10.0 * collapse)
	canvas.draw_circle(notch, 8.0 + 5.0 * glow, Color(0.48, 0.19, 0.84, 0.25 * glow), true, -1.0, true)
	SkeletonPose.draw_grave(canvas, grave, false, Color(1.0, 0.83, 1.15, 1.0 - collapse),
		lerpf(1.0, 0.45, collapse))
	var bend := notch + Vector2(3.0, 5.0)
	var end := notch + Vector2(-2.0, 12.0)
	canvas.draw_line(notch + Vector2(-2.0, -4.0), bend, Color(PALE, 0.95 * glow), 1.4, true)
	canvas.draw_line(bend, end, Color(VIOLET, 0.9 * glow), 1.7, true)
	if detail:
		canvas.draw_line(bend, notch + Vector2(6.0, 1.0), Color(VIOLET, glow), 1.3, true)
		canvas.draw_circle(bend, 2.2, Color(PALE, glow), true, -1.0, true)
	if detail and collapse > 0.0:
		for i in 3:
			var offset := Vector2((float(i) - 1.0) * (6.0 + 10.0 * collapse), -12.0 + collapse * 15.0)
			canvas.draw_circle(grave + offset, 2.0 - collapse, Color(0.39, 0.18, 0.55, 0.8 * (1.0 - collapse)))

func _draw_local_wave(canvas: CanvasItem, age: float) -> void:
	if age < 0.0 or age >= LOCAL_WAVE_DURATION + LOCAL_WAVE_FADE:
		return
	var progress := minf(age / LOCAL_WAVE_DURATION, 1.0)
	var radius := maxf(1.0, _wave_reach * progress)
	var opacity := 1.0 - smoothstep(LOCAL_WAVE_DURATION - 0.06, LOCAL_WAVE_DURATION + LOCAL_WAVE_FADE, age)
	# Keep the contact edge circular. Only the wake ripples behind it.
	if radius > 12.0:
		var wake := PackedVector2Array()
		wake.resize(97)
		for i in 96:
			var a := TAU * i / 96.0
			var ripple := sin(7.0 * a - age * 9.0) * 4.0 + sin(13.0 * a + age * 6.0) * 2.5
			wake[i] = _from + Vector2.from_angle(a) * (radius - minf(radius * 0.55, 14.0 + ripple))
		wake[96] = wake[0]
		canvas.draw_polyline(wake, Color(0.10, 0.025, 0.19, 0.44 * opacity), 11.0, true)
		canvas.draw_polyline(wake, Color(0.56, 0.27, 0.90, 0.48 * opacity), 2.0, true)
	canvas.draw_arc(_from, radius, 0.0, TAU, 96, Color(0.075, 0.025, 0.13, 0.70 * opacity), 13.0, true)
	canvas.draw_arc(_from, radius, 0.0, TAU, 96, Color(0.55, 0.24, 0.82, 0.75 * opacity), 4.0, true)
	canvas.draw_arc(_from, radius, 0.0, TAU, 96, Color(VIOLET, 0.82 * opacity), 1.5, true)
	if age < 0.22:
		var crack_fade := 1.0 - age / 0.22
		for i in 5:
			var angle := float(i) * TAU / 5.0 + 0.3
			var corner := _from + Vector2.from_angle(angle) * 13.0
			var tip := _from + Vector2.from_angle(angle + 0.19) * (20.0 + 2.0 * i)
			canvas.draw_line(_from, corner, Color(VIOLET, 0.6 * crack_fade), 1.6, true)
			canvas.draw_line(corner, tip, Color(VIOLET, 0.6 * crack_fade), 1.3, true)

func notice_render_key(clock: float) -> Array:
	var age:=clock-_cast_at
	if not _global or _raised.is_empty() or age<0.0 or clock>=_last_landing_at+NOTICE_DURATION:
		return []
	return [age,clock-_last_landing_at,_raised.size()]

func draw_notice(canvas: CanvasItem, font: Font, point: Vector2, clock: float) -> void:
	var age := clock - _cast_at
	if not _global or _raised.is_empty() or age < 0.0 or clock >= _last_landing_at + NOTICE_DURATION:
		return
	var fade := 1.0 - smoothstep(1.05, NOTICE_DURATION, clock - _last_landing_at)
	var label := "아군 %d기 소생" % _raised.size()
	var baseline := point + Vector2(-110.0, -78.0 - age * 12.0)
	canvas.draw_string_outline(font, baseline, label, HORIZONTAL_ALIGNMENT_CENTER, 220.0, 20, 5, Color("#10251d", fade))
	canvas.draw_string(font, baseline, label, HORIZONTAL_ALIGNMENT_CENTER, 220.0, 20, Color(PALE if _local_cast else JADE, fade))

static func draw_priest_cast(canvas: CanvasItem, lantern: Vector2, grave: Vector2, progress: float) -> void:
	canvas.draw_circle(lantern, 3.5 + progress * 2.0, Color(JADE, 0.18 + progress * 0.28), true, -1.0, true)
	canvas.draw_circle(lantern, 1.7 + progress, Color(JADE, 0.55 + progress * 0.40), true, -1.0, true)
	if progress < PRIEST_RELEASE:
		return
	var flight := inverse_lerp(PRIEST_RELEASE, 1.0, progress)
	var foot := grave + Vector2(0.0, 8.0)
	for index in range(6, -1, -1):
		var tail := maxf(0.0, flight - index * 0.053)
		var ember := lantern.lerp(foot, tail) + Vector2.UP * (sin(tail * PI) * 19.0)
		canvas.draw_circle(ember, 3.0 - index * 0.33, Color(JADE, 0.95 - index * 0.115), true, -1.0, true)
	var ring := smoothstep(0.48, 1.0, flight)
	canvas.draw_set_transform(foot, 0.0, Vector2(1.0, 0.48))
	canvas.draw_arc(Vector2.ZERO, 14.0, -PI * 0.5, -PI * 0.5 + TAU * maxf(0.02, ring), 20, Color(JADE, ring * 0.86), 2.0, true)
	canvas.draw_set_transform_matrix(Transform2D.IDENTITY)

static func draw_rise(canvas: CanvasItem, point: Vector2, progress: float, lod := 0) -> void:
	var fade := 1.0 - progress
	var y := point + Vector2(0.0, 9.0)
	canvas.draw_set_transform(y, 0.0, Vector2(1.0, 0.48))
	canvas.draw_arc(Vector2.ZERO, 13.0 + progress * 11.0, 0.0, TAU, 24, Color(JADE, fade * 0.82), 2.8, true)
	canvas.draw_set_transform_matrix(Transform2D.IDENTITY)
	for i in (7 if lod == 0 else (2 if lod == 1 else 0)):
		var direction := Vector2.from_angle(i * TAU / 7.0 + 0.6)
		var dust := y + direction * (7.0 + progress * (15.0 + i % 3 * 4.0)) * Vector2(1.0, 0.5)
		dust.y -= sin(progress * PI) * (8.0 + i % 4 * 4.0)
		canvas.draw_circle(dust, (2.7 - progress * 1.5), Color("#b79b78", fade * 0.76))
	for i in (3 if lod == 0 else (1 if lod == 1 else 0)):
		var spark := y + Vector2(-12.0 + i * 12.0, -progress * (22.0 + i * 8.0))
		canvas.draw_line(spark, spark + Vector2(1.0, -6.0), Color(JADE, fade * 0.85), 1.75, true)

static func draw_recovery(canvas: CanvasItem, foot: Vector2, body_radius: float, age: float) -> void:
	if age < 0.0 or age >= RECOVERY_DURATION:
		return
	var progress := age / RECOVERY_DURATION
	var fade := 1.0 - progress
	var radius := body_radius * lerpf(0.75, 1.95, ease(progress, 0.50))
	canvas.draw_set_transform(foot, 0.0, Vector2(1.0, 0.51))
	canvas.draw_arc(Vector2.ZERO, radius, 0.0, TAU, 24, Color(VIOLET, fade * 0.82), 3.3, true)
	canvas.draw_arc(Vector2.ZERO, radius - 3.0, 0.0, TAU, 24, Color(PALE, fade * 0.66), 1.4, true)
	canvas.draw_set_transform_matrix(Transform2D.IDENTITY)
	for index in 4:
		var point := foot + Vector2((float(index) - 1.5) * body_radius * 0.52, -progress * (28.0 + 5.0 * index))
		canvas.draw_circle(point, lerpf(2.5, 0.8, progress), Color(PALE, fade * 0.80), true)

static func draw_emblem(canvas: CanvasItem, center: Vector2, radius: float, opacity := 1.0) -> void:
	var ring := Color(VIOLET, opacity * 0.74)
	canvas.draw_arc(center, radius, TAU * 0.06, TAU * 0.44, 20, ring, maxf(1.0, radius * 0.06), true)
	canvas.draw_arc(center, radius, TAU * 0.56, TAU * 0.94, 20, ring, maxf(1.0, radius * 0.06), true)
	var silhouette := PackedVector2Array([center + Vector2(-0.53, 0.60) * radius,
		center + Vector2(-0.44, -0.19) * radius, center + Vector2(-0.23, -0.42) * radius,
		center + Vector2(0.22, -0.42) * radius, center + Vector2(0.43, -0.18) * radius,
		center + Vector2(0.53, 0.60) * radius])
	canvas.draw_polygon(silhouette, PackedColorArray([Color(VIOLET.darkened(0.36), opacity), Color(VIOLET, opacity),
		Color(PALE, opacity), Color(PALE, opacity), Color(VIOLET, opacity), Color(VIOLET.darkened(0.36), opacity)]))
	var path := PackedVector2Array([center + Vector2(-0.21, -0.02) * radius, center + Vector2(0, -0.25) * radius,
		center + Vector2(0.21, -0.02) * radius])
	canvas.draw_polyline(path, Color(JADE, opacity), maxf(1.0, radius * 0.092), true)
	canvas.draw_line(center + Vector2(0, -0.23) * radius, center + Vector2(0, 0.27) * radius,
		Color(JADE, opacity), maxf(1.0, radius * 0.092), true)

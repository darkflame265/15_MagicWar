class_name BarrierCastFx
extends RefCounted

const ARRIVAL_TIME := 0.15
const READY_FLASH_TIME := 0.22
const TIMER_OFFSET := Vector2(0.0, -28.0)
const WARD_PANEL_WIDTH := 23.0
const WARD_OPEN_TIME := 0.15
const WARD_CLOSE_TIME := 0.24
const WARD_RIPPLE_TIME := 0.25
const SHIELD_RIPPLE_CELLS := [Vector2.ZERO, Vector2(0, -16.45), Vector2(-14.25, -8.23), Vector2(-14.25, 8.23), Vector2(0, 16.45)]
const BASE_CELL_RADIUS := 9.5

static var _hexagon := PackedVector2Array()
static var _hex_edge := PackedVector2Array()
# Experimental: keep a single local coordinate system for an entire ripple.
# Default stays off until the matched rendered probe accepts it.
static var use_shared_impact_transform := false
# Ordered native submission accepted by two rendered A/B runs.
# Keep script reference for regression comparisons; visual formula changes
# must be mirrored in native/shield_impact_render.hpp and pixel-tested.
static var use_native_impact_commands := true
# Retained tessellation accepted by matched rendered A/B on this build.
# Other Godot builds/renderers keep the original native polygon path.
static var use_impact_meshes:=true
static var _impact_mesh_compatibility:=-1
static var _impact_fill_mesh: ArrayMesh
static var _impact_rim_mesh: ArrayMesh
const ImpactGeometry=preload("res://combat/barriers/shield_impact_geometry.gd")

static func impact_meshes_available() -> bool:
	if not use_impact_meshes:return false
	if _impact_mesh_compatibility<0:
		_impact_mesh_compatibility=int(str(Engine.get_version_info().get("hash","")).begins_with("ed1daf0bf") and RenderingServer.get_current_rendering_method()=="gl_compatibility")
	return _impact_mesh_compatibility==1

static func _cache_impact_meshes() -> void:
	if _impact_fill_mesh!=null:return
	_cache_hexagons()
	_impact_fill_mesh=ImpactGeometry.fill(_hexagon)
	_impact_rim_mesh=ImpactGeometry.rim(_hex_edge)

static var _impact_hexagons: Array[PackedVector2Array] = []
static var _impact_edges: Array[PackedVector2Array] = []

static func _cache_impact_geometry() -> void:
	if not _impact_hexagons.is_empty():
		return
	_cache_hexagons()
	for offset: Vector2 in SHIELD_RIPPLE_CELLS:
		var polygon:=PackedVector2Array()
		for corner in _hexagon:
			polygon.append(corner+offset)
		var edge:=polygon.duplicate()
		edge.append(polygon[0])
		_impact_hexagons.append(polygon)
		_impact_edges.append(edge)

static func _cache_hexagons() -> void:
	if not _hexagon.is_empty():
		return
	for corner in 6:
		_hexagon.append(Vector2.from_angle(corner * TAU / 6.0) * BASE_CELL_RADIUS)
	_hex_edge = _hexagon.duplicate()
	_hex_edge.append(_hexagon[0])

static func draw_impact_cells(canvas, contact: Vector2, outward: Vector2, age: float, ink: Color) -> void:
	_cache_hexagons()
	var angle := outward.angle()
	var origin := contact - outward * 12.0
	if use_shared_impact_transform:
		_cache_impact_geometry()
		canvas.draw_set_transform(origin, angle)
	for index in SHIELD_RIPPLE_CELLS.size():
		var delay := 0.0 if index == 0 else 0.10 + (index - 1) * 0.04
		if age < delay:
			continue
		var fade := (1.0 - age) / (1.0 - delay)
		var tint := ink.lerp(Color.WHITE, fade * 0.82) if index == 0 else ink
		if not use_shared_impact_transform:
			canvas.draw_set_transform(origin + SHIELD_RIPPLE_CELLS[index].rotated(angle), angle)
		var polygon:=_impact_hexagons[index] if use_shared_impact_transform else _hexagon
		var edge:=_impact_edges[index] if use_shared_impact_transform else _hex_edge
		canvas.draw_colored_polygon(polygon, Color(tint, fade * (0.52 if index == 0 else 0.26)))
		canvas.draw_polyline(edge, Color(tint, fade * (1.0 if index == 0 else 0.86)), 1.7, true)
	canvas.draw_set_transform(Vector2.ZERO)

# Interior absorption is centered on the removed projectile, not the shield rim.
static func draw_purge_cell(canvas: CanvasItem, point: Vector2, angle: float, age: float, ink: Color) -> void:
	_cache_hexagons()
	var fade := 1.0 - clampf(age, 0.0, 1.0)
	var scale := lerpf(0.70, 1.35, smoothstep(0.0, 0.75, age))
	canvas.draw_set_transform(point, angle, Vector2.ONE * scale)
	var tint:=ink.lerp(Color.WHITE, fade * 0.7)
	canvas.draw_colored_polygon(_hexagon, Color(tint, fade * 0.48))
	canvas.draw_polyline(_hex_edge, Color(tint, fade), 1.8, true)
	canvas.draw_set_transform(Vector2.ZERO)

static func draw_ward(canvas: CanvasItem, wall: BarrierSystem.Wall, clock: float, ink: Color) -> void:
	var age := clock - wall.deploy_at
	var time_left := wall.expires_at - clock
	var opening := smoothstep(0.0, WARD_OPEN_TIME, age)
	var closing := smoothstep(0.0, WARD_CLOSE_TIME, time_left)
	var reveal := opening * closing
	if reveal < 0.01:
		return
	var half := wall.length * 0.5
	var front := wall.points if reveal >= 1.0 else _path_span(wall.points, half * (1.0 - reveal), half * (1.0 + reveal))
	if front.size() < 2:
		return
	# The lit edge is the collision path. The translucent surface extends toward the protected unit.
	var inward := front[0].direction_to(front[-1]).orthogonal()
	var rear := PackedVector2Array()
	var vertices := front.duplicate()
	var colors := PackedColorArray()
	var opacity := smoothstep(0.0, 0.24, reveal)
	for i in front.size():
		var across := float(i) / float(front.size() - 1)
		var width := lerpf(9.0, WARD_PANEL_WIDTH, sin(across * PI)) * lerpf(0.6, 1.0, opacity)
		rear.append(front[i] + inward * width)
		colors.append(Color(ink, 0.30 * opacity))
	for i in range(rear.size() - 1, -1, -1):
		vertices.append(rear[i])
		colors.append(Color(ink, 0.08 * opacity))
	canvas.draw_polyline(front, Color(ink, 0.12 * opacity), 8.0, true)
	canvas.draw_polygon(vertices, colors)
	canvas.draw_polyline(rear, Color(ink, 0.33 * opacity), 1.2, true)
	var rim := ink.lerp(Color.WHITE, 0.32)
	canvas.draw_polyline(front, Color(rim, 0.92 * opacity), 2.4, true)
	canvas.draw_line(front[0], rear[0], Color(ink, 0.56 * opacity), 1.4, true)
	canvas.draw_line(front[-1], rear[-1], Color(ink, 0.56 * opacity), 1.4, true)
	if wall.hp < wall.max_hp * 0.55:
		var stress := 1.0 - wall.hp / (wall.max_hp * 0.55)
		for fraction in [0.15, 0.84]:
			var sample: float = fraction * (front.size() - 1)
			var segment := floori(sample)
			var point := front[segment].lerp(front[segment + 1], sample - segment)
			var axis := front[segment].direction_to(front[segment + 1])
			var crack := PackedVector2Array([point, point + inward * 5.0 + axis * 4.0,
				point + inward * (7.0 + 6.0 * stress) - axis * 1.5, point + inward * 16.0 + axis * 4.0])
			canvas.draw_polyline(crack, Color(rim, opacity * (0.30 + 0.61 * stress)), 1.25, true)
	var center := wall.points[wall.points.size() >> 1]
	for hit in wall.ward_hits:
		var progress := (clock - hit.z) / WARD_RIPPLE_TIME
		if progress >= 0.0 and progress < 1.0:
			_draw_ward_contact(canvas, center + Vector2(hit.x, hit.y), inward, ink, progress, opacity)

static func _draw_ward_contact(canvas: CanvasItem, point: Vector2, inward: Vector2, ink: Color, progress: float, opacity: float) -> void:
	_cache_hexagons()
	var fade := (1.0 - progress) * opacity
	var radius := lerpf(5.0, 19.0, progress)
	var glass_tint := ink.lerp(Color.WHITE, 0.75)
	var facing := inward.angle()
	canvas.draw_circle(point, 3.0 + 2.0 * (1.0 - progress), Color(glass_tint, fade), true, -1.0, true)
	canvas.draw_arc(point, radius, facing - 1.05, facing + 1.05, 14, Color(ink, fade * 0.78), 1.5, true)
	var cell_fade := fade * (1.0 - smoothstep(0.24, 0.72, progress))
	if cell_fade > 0.01:
		canvas.draw_set_transform(point + inward * 8.0, facing, Vector2.ONE * 0.68)
		canvas.draw_polyline(_hex_edge, Color(glass_tint, cell_fade * 0.78), 1.6, true)
		canvas.draw_set_transform(Vector2.ZERO)

static func draw_shatter_cell(canvas: CanvasItem, point: Vector2, angle: float, scale: float, ink: Color, fade: float) -> void:
	_cache_hexagons()
	canvas.draw_set_transform(point, angle, Vector2.ONE * scale)
	canvas.draw_colored_polygon(_hexagon, Color(ink, fade * 0.52))
	canvas.draw_polyline(_hex_edge, Color(ink.lerp(Color.WHITE, 0.4), fade), 2.0, true)
	canvas.draw_set_transform(Vector2.ZERO)

static func ward_ink(team: int) -> Color:
	return Color("#8ceaff") if team == 0 else Color("#ff9aba")

static func draw_seed(canvas: CanvasItem, caster: Vector2, target: Vector2, progress: float, ink: Color, initial_offset := 13.0) -> void:
	var direction := caster.direction_to(target)
	var start := caster + direction * minf(initial_offset, caster.distance_to(target) * 0.24)
	var head := start.lerp(target, pow(clampf(progress, 0.0, 1.0), 1.20))
	var tail := head.move_toward(start, 90.0)
	var glint := clampf(1.0 - progress * 2.8, 0.0, 1.0)
	if glint > 0.0:
		canvas.draw_arc(start, 5.0 + progress * 13.0, 0, TAU, 14, Color(ink, glint * 0.88), 2.0, true)
	if head.distance_squared_to(tail) > 0.1:
		canvas.draw_line(tail, head, Color(ink, 0.30), 4.5, true)
		canvas.draw_line(tail.lerp(head, 0.42), head, Color(ink, 0.80), 1.7, true)
	canvas.draw_circle(head, 6.7, Color(ink, 0.28), true, -1.0, true)
	canvas.draw_circle(head, 4.0, ink, true, -1.0, true)
	canvas.draw_circle(head, 1.9, Color.WHITE, true, -1.0, true)

static func draw_arrival(canvas: CanvasItem, wall: BarrierSystem.Wall, age: float, ink: Color) -> void:
	var progress := clampf(age / ARRIVAL_TIME, 0.0, 1.0)
	var flash := 1.0 - progress
	var center := wall.midpoint()
	var half := wall.length * 0.5
	var distance := half * lerpf(0.04, 1.0, progress)
	var width := minf(26.0, half * 0.44)
	var left := _path_span(wall.points, half - distance, minf(half, half - distance + width))
	var right := _path_span(wall.points, maxf(half, half + distance - width), half + distance)
	for pulse in [left, right]:
		if pulse.size() >= 2:
			canvas.draw_polyline(pulse, Color(ink, flash * 0.52), 13.0, true)
			canvas.draw_polyline(pulse, Color(Color.WHITE, flash * 0.92), 3.0, true)
	canvas.draw_arc(center, 5.0 + progress * 23.0, 0, TAU, 20, Color(ink, flash), 2.4, true)
	canvas.draw_circle(center, 4.8 * flash, Color(Color.WHITE, flash), true, -1.0, true)
	var tail := center.move_toward(wall.cast_origin, 90.0)
	if center.distance_squared_to(tail) > 0.1:
		canvas.draw_line(tail, center, Color(ink, flash * 0.26), 3.0, true)

static func _path_span(points: PackedVector2Array, start: float, finish: float) -> PackedVector2Array:
	var walked := 0.0
	var revealed := PackedVector2Array()
	for i in range(1, points.size()):
		var a := points[i - 1]
		var b := points[i]
		var segment := a.distance_to(b)
		if segment <= 0.001:
			continue
		var next := walked + segment
		if next > start and walked < finish:
			if revealed.is_empty():
				revealed.append(a.lerp(b, clampf((start - walked) / segment, 0.0, 1.0)))
			revealed.append(a.lerp(b, clampf((finish - walked) / segment, 0.0, 1.0)))
		if next >= finish:
			break
		walked = next
	return revealed

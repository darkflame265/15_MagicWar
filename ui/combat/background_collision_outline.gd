extends RefCounted
## Whole-part reveal for baked obstacle regions. No runtime image processing.
const CONTACT := 18.0
const APPROACH := 40.0
const FADE_IN := 0.10
const FADE_OUT := 0.20
const REVEALED_ALPHA := 0.40

class Part:
	var edge: PackedVector2Array
	var closed: PackedVector2Array
	var bounds: Rect2
	var polygon: PackedVector2Array
	var uvs: PackedVector2Array
	var reveal := 0.0
	var fade_enabled := true
	var upper := false
	var texture: Texture2D
	var source_rect := Rect2()
	var world_rect := Rect2()

var parts: Array[Part] = []
var _target_player := Vector2.INF
var _targets := PackedFloat64Array()
var _contact_queries := 0

func clear() -> void:
	parts.clear()
	_targets.clear()
	_target_player=Vector2.INF

func add_part(edge: PackedVector2Array, outer_y: float, field: Rect2) -> void:
	if edge.size() < 2:
		return
	var part := Part.new()
	part.edge = edge
	part.upper = is_equal_approx(outer_y, field.position.y)
	part.polygon.append(Vector2(edge[0].x, outer_y))
	part.polygon.append_array(edge)
	part.polygon.append(Vector2(edge[-1].x, outer_y))
	part.closed = part.polygon.duplicate()
	part.closed.append(part.polygon[0])
	part.bounds = Rect2(edge[0], Vector2.ZERO)
	for point in edge:
		part.bounds = part.bounds.expand(point)
	part.bounds = part.bounds.grow(CONTACT + APPROACH + 1.0)
	for point in part.polygon:
		part.uvs.append((point - field.position) / field.size)
	parts.append(part)

# General atlas/texture region; contact is measured on the complete footprint.
func add_region(polygon: PackedVector2Array, texture: Texture2D, source: Rect2, world: Rect2) -> void:
	if polygon.size() < 3 or texture == null:
		return
	var part := Part.new()
	part.polygon = polygon
	part.closed = polygon.duplicate()
	part.closed.append(polygon[0])
	part.edge = part.closed
	part.bounds = Rect2(polygon[0], Vector2.ZERO)
	for point in polygon:
		part.bounds = part.bounds.expand(point)
	part.bounds = part.bounds.grow(CONTACT + APPROACH + 1.0)
	part.texture = texture
	part.source_rect = source
	part.world_rect = world
	parts.append(part)

static func contact_strength(distance: float) -> float:
	return 1.0 - smoothstep(CONTACT + 1.0, CONTACT + APPROACH, distance)

static func advance_reveal(current: float, target: float, delta: float) -> float:
	return move_toward(current, target, delta / (FADE_IN if target > current else FADE_OUT))

func advance(player: Vector2, delta: float) -> void:
	# Physics owns the input position; visual fade still advances each frame.
	# Geometry changes only through clear/add_part/add_region.
	if player!=_target_player or _targets.size()!=parts.size():
		_target_player=player
		_targets.resize(parts.size())
		for index in parts.size():
			var part := parts[index]
			var target := 0.0
			if part.fade_enabled and part.bounds.has_point(player):
				var nearest := INF
				for i in range(part.edge.size() - 1):
					var point := Geometry2D.get_closest_point_to_segment(player, part.edge[i], part.edge[i + 1])
					nearest = minf(nearest, player.distance_to(point))
					_contact_queries+=1
				target = contact_strength(nearest)
			_targets[index]=target
	for index in parts.size():
		var part := parts[index]
		part.reveal=advance_reveal(part.reveal,_targets[index],delta)

# Crop the separate transparent obstacle layers at the existing part boundaries.
# Cache both the world and source rectangles once, not during drawing.
func configure_layers(upper: Texture2D, lower: Texture2D, floor_size: Vector2, field: Rect2) -> void:
	for part in parts:
		var texture := upper if part.upper else lower
		part.texture = texture
		var image_size := texture.get_size()
		var x0 := roundf((part.edge[0].x - field.position.x) / field.size.x * floor_size.x)
		var x1 := roundf((part.edge[-1].x - field.position.x) / field.size.x * floor_size.x)
		var y0 := 0.0 if part.upper else floor_size.y - image_size.y
		part.source_rect = Rect2(x0, 0.0, x1 - x0, image_size.y)
		part.world_rect = Rect2(field.position + Vector2(x0, y0) / floor_size * field.size,
			Vector2(x1 - x0, image_size.y) / floor_size * field.size)

func draw_parts(canvas: CanvasItem, view: Rect2) -> void:
	for part in parts:
		var texture := part.texture
		if texture == null or not view.intersects(part.world_rect):
			continue
		var opacity := lerpf(1.0, REVEALED_ALPHA, part.reveal)
		canvas.draw_texture_rect_region(texture, part.world_rect, part.source_rect, Color(1, 1, 1, opacity))
		if part.reveal > 0.001:
			canvas.draw_polyline(part.closed, Color(0.16, 0.12, 0.16, part.reveal * 0.48), 4.0, true)
			canvas.draw_polyline(part.closed, Color(0.87, 0.79, 0.68, part.reveal * 0.8), 1.5, true)

extends RefCounted
## One instance per BattleStage. Only the active stage advances or draws.
const Reveal = preload("res://ui/combat/background_collision_outline.gd")
var reveal := Reveal.new()
var floor: Texture2D
var field := Rect2()
var _debug_shapes: Array[PackedVector2Array] = []
var _debug_edges: Array[PackedVector2Array] = []
var _debug_clearance: Array[PackedVector2Array] = []

func clear() -> void:
	reveal.clear()
	floor = null
	_debug_shapes.clear()
	_debug_edges.clear()
	_debug_clearance.clear()

func reset_reveal() -> void:
	for part in reveal.parts:
		part.reveal = 0.0

func register_footprint(polygon: PackedVector2Array) -> void:
	# Physics is owned by FormationCover; this only caches debug geometry.
	_debug_shapes.append(polygon)
	var closed := polygon.duplicate()
	closed.append(polygon[0])
	_debug_edges.append(closed)
	for outline in Geometry2D.offset_polygon(polygon, FormationCover.BODY_CLEARANCE, Geometry2D.JOIN_ROUND):
		if outline.size() >= 3:
			outline.append(outline[0])
			_debug_clearance.append(outline)

func load_atlas(floor_path: String, atlas_path: String, manifest_path: String, bounds: Rect2, foundations: Array) -> bool:
	if not ResourceLoader.exists(floor_path) or not ResourceLoader.exists(atlas_path) or not FileAccess.file_exists(manifest_path):
		push_warning("Background obstacle layers unavailable: " + manifest_path)
		return false
	var ground := load(floor_path) as Texture2D
	var atlas := load(atlas_path) as Texture2D
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(manifest_path))
	if ground == null or atlas == null or not data is Dictionary:
		return false
	var entries: Variant = data.get("parts", [])
	if not entries is Array or entries.size() != foundations.size():
		return false
	# Validate the whole manifest before changing live state.
	var used := {}
	for entry in entries:
		if not entry is Dictionary:
			return false
		var index := int(entry.get("foundation_index", -1))
		var source: Variant = entry.get("source", [])
		var world: Variant = entry.get("world", [])
		if index < 0 or index >= foundations.size() or used.has(index) or not source is Array or not world is Array or source.size() != 4 or world.size() != 4:
			return false
		var src := Rect2(float(source[0]), float(source[1]), float(source[2]), float(source[3]))
		var dst := Rect2(float(world[0]), float(world[1]), float(world[2]), float(world[3]))
		if not src.has_area() or not dst.has_area() or not Rect2(Vector2.ZERO, atlas.get_size()).encloses(src):
			return false
		used[index] = true
	reveal.clear()
	floor = ground
	field = bounds
	for entry in entries:
		var source: Array = entry["source"]
		var world: Array = entry["world"]
		var polygon := PackedVector2Array(foundations[int(entry["foundation_index"])])
		reveal.add_region(polygon, atlas,
			Rect2(float(source[0]), float(source[1]), float(source[2]), float(source[3])),
			Rect2(float(world[0]), float(world[1]), float(world[2]), float(world[3])))
	return true

func advance(player: Vector2, delta: float) -> void:
	if not reveal.parts.is_empty():
		reveal.advance(player, delta)

func draw_floor(canvas: CanvasItem) -> bool:
	if floor == null:
		return false
	canvas.draw_texture_rect(floor, field, false)
	return true

func draw_foreground(canvas: CanvasItem, view: Rect2, debug: bool) -> void:
	if not reveal.parts.is_empty():
		reveal.draw_parts(canvas, view)
	if debug:
		for polygon in _debug_shapes:
			canvas.draw_colored_polygon(polygon, Color(0.95, 0.57, 0.27, 0.15))
		for line in _debug_edges:
			canvas.draw_polyline(line, FormationCover.DEBUG_COLLISION, 2.0, true)
		for line in _debug_clearance:
			canvas.draw_polyline(line, FormationCover.DEBUG_CLEARANCE, 1.4, true)

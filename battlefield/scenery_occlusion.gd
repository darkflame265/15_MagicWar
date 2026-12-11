extends RefCounted
# Shared visual policy: faction and combat phase never affect occlusion.
const NORMAL_ALPHA := 1.0
const OCCLUDED_ALPHA := 0.38
const FADE_SPEED := 4.0
const SAMPLE_OFFSETS := [Vector2(0,-12), Vector2(0,-22), Vector2(-9,-8), Vector2(9,-8)]
const LOW_SAMPLE_OFFSETS := [Vector2(0,-12), Vector2(0,-22), Vector2(-9,-8), Vector2(9,-8),
	Vector2(0,-2), Vector2(-7,1), Vector2(7,1)]
const ALPHA_THRESHOLD := 0.55

static func occludes(point: Vector2, depth: float, bounds: Rect2, image: Image, source: Rect2i,
		world_to_local := Transform2D.IDENTITY, samples: Array = SAMPLE_OFFSETS,
		layer := PackedVector2Array()) -> bool:
	if point.y >= depth or image == null:
		return false
	for offset: Vector2 in samples:
		var sample: Vector2 = world_to_local * (point + offset)
		if not bounds.has_point(sample):
			continue
		if not layer.is_empty() and not Geometry2D.is_point_in_polygon(sample, layer):
			continue
		var uv := (sample - bounds.position) / bounds.size
		var pixel := source.position + Vector2i(uv * Vector2(source.size))
		if image.get_pixelv(pixel).a > ALPHA_THRESHOLD:
			return true
	return false

static func target_alpha(actors: Variant, depth: float, bounds: Rect2, image: Image, source: Rect2i,
		world_to_local := Transform2D.IDENTITY, samples: Array = SAMPLE_OFFSETS,
		layer := PackedVector2Array()) -> float:
	# World-space broad phase includes the head/body sample offsets.
	var candidates := (world_to_local.affine_inverse() * bounds).grow(24.0)
	var points: PackedVector2Array = actors.query(candidates,depth) if actors is FramePoints else actors
	for point in points:
		if candidates.has_point(point) and occludes(point, depth, bounds, image, source, world_to_local, samples, layer):
			return OCCLUDED_ALPHA
	return NORMAL_ALPHA

static func fade(current: float, target: float, delta: float) -> float:
	return move_toward(current, target, delta * FADE_SPEED)

# Common frame-local candidate index used by any scenery owner. No simulation
# state is cached across frames. A small roster uses the exact native scan;
# large rosters use cells, with a bounded fallback for oversized query boxes.
class FramePoints:
	const CELL := 128.0
	const GRID_THRESHOLD := 96
	var points: PackedVector2Array
	var cells: Dictionary={}
	func _init(source: PackedVector2Array) -> void:
		points=source
		if source.size()<GRID_THRESHOLD:
			return
		for p in source:
			if not p.is_finite():
				continue
			var key:=Vector2i(floori(p.x/CELL),floori(p.y/CELL))
			if not cells.has(key):
				cells[key]=PackedVector2Array()
			var bucket: PackedVector2Array=cells[key]
			bucket.append(p)
			cells[key]=bucket
	func query(bounds: Rect2,depth: float) -> PackedVector2Array:
		if cells.is_empty() or not bounds.position.is_finite() or not bounds.end.is_finite():
			return BulletSimulation.scenery_candidates(points,bounds,depth)
		var lo:=Vector2i(floori(bounds.position.x/CELL),floori(bounds.position.y/CELL))
		var hi:=Vector2i(floori(bounds.end.x/CELL),floori(bounds.end.y/CELL))
		if float(hi.x-lo.x+1)*float(hi.y-lo.y+1)>float(cells.size())*2.0:
			return BulletSimulation.scenery_candidates(points,bounds,depth)
		var result:=PackedVector2Array()
		for y in range(lo.y,hi.y+1):
			for x in range(lo.x,hi.x+1):
				var key:=Vector2i(x,y)
				if cells.has(key):
					result.append_array(BulletSimulation.scenery_candidates(cells[key],bounds,depth))
		return result

# Bounded, exact broad-phase reuse for an immutable scenery layout.
# Only the ordered candidate lists are retained, never visual alpha or
# animation state. Consumers must treat the returned arrays as read-only.
class CandidateBatchCache:
	var _bounds: Array[Rect2]=[]
	var _depths:=PackedFloat64Array()
	var _points:=PackedVector2Array()
	var _visible:=PackedByteArray()
	var _batch: Array=[]
	var _valid:=false
	var hits:=0
	var misses:=0

	func configure(bounds: Array[Rect2],depths: PackedFloat64Array) -> void:
		_bounds.assign(bounds)
		_depths=depths.duplicate()
		invalidate()
		hits=0
		misses=0

	func invalidate() -> void:
		_valid=false
		_points.clear()
		_visible.clear()
		_batch=[]

	func query(points: PackedVector2Array,visible: PackedByteArray) -> Array:
		if _valid and points==_points and visible==_visible:
			hits+=1
			return _batch
		misses+=1
		_batch=BulletSimulation.scenery_candidate_batch(points,_bounds,_depths,visible)
		_points=points.duplicate()
		_visible=visible.duplicate()
		_valid=_batch.size()==_bounds.size() and visible.size()==_bounds.size() and _depths.size()==_bounds.size()
		return _batch

# Shared immutable descriptor for axis-aligned authored sprites.
class SpriteDescriptor:
	var depth: float
	var bounds: Rect2
	var candidates: Rect2
	var image: Image
	var source: Rect2i
	func _init(d: float,b: Rect2,pixels: Image,region: Rect2i) -> void:
		depth=d
		bounds=b
		candidates=b.grow(24.0)
		image=pixels
		source=region
static func descriptor_occludes(d: SpriteDescriptor,point: Vector2) -> bool:
	return occludes(point,d.depth,d.bounds,d.image,d.source)

static func descriptor_target_alpha(d: SpriteDescriptor,actors: Variant) -> float:
	var points: PackedVector2Array=actors.query(d.candidates,d.depth) if actors is FramePoints else actors
	for point in points:
		if d.candidates.has_point(point) and descriptor_occludes(d,point):
			return OCCLUDED_ALPHA
	return NORMAL_ALPHA

static func frame_points(points: PackedVector2Array,enabled:=true) -> Variant:
	return FramePoints.new(points) if enabled and points.size()>=8 else points

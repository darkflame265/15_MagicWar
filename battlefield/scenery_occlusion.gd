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

static func target_alpha(actors: PackedVector2Array, depth: float, bounds: Rect2, image: Image, source: Rect2i,
		world_to_local := Transform2D.IDENTITY, samples: Array = SAMPLE_OFFSETS,
		layer := PackedVector2Array()) -> float:
	# World-space broad phase includes the head/body sample offsets.
	var candidates := (world_to_local.affine_inverse() * bounds).grow(24.0)
	for point in actors:
		if candidates.has_point(point) and occludes(point, depth, bounds, image, source, world_to_local, samples, layer):
			return OCCLUDED_ALPHA
	return NORMAL_ALPHA

static func fade(current: float, target: float, delta: float) -> float:
	return move_toward(current, target, delta * FADE_SPEED)

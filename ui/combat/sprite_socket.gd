class_name SpriteSocket
extends RefCounted

# A socket is authored in source-cell pixels. Use the same rectangle, facing
# and scale as the sprite draw, so art and attachment cannot drift apart.
static func world(point: Vector2, pixel: Vector2, cell: Vector2, body: Rect2, facing := Vector2.RIGHT, vertical_scale := 1.0) -> Vector2:
	var local := body.position + pixel / cell * body.size
	return point + local * Vector2(-1.0 if facing.x < 0.0 else 1.0,vertical_scale)

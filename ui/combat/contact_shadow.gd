extends RefCounted

# One falloff for standalone contact patches and the interior of team quads.
const INK := Color("#160f10")
const SIZE := 64
const TROOP_ALPHA := 0.36
const TROOP_SCALE := Vector2(0.81,0.66)
static var texture := _make_texture()

static func coverage(distance_squared: float) -> float:
	var edge := maxf(0.0,1.0-distance_squared)
	return edge*edge

static func _make_texture() -> ImageTexture:
	var image := Image.create_empty(SIZE,SIZE,false,Image.FORMAT_RGBA8)
	for y in SIZE:
		for x in SIZE:
			var p := (Vector2(x,y)+Vector2.ONE*0.5)*(2.0/SIZE)-Vector2.ONE
			image.set_pixel(x,y,Color(INK,coverage(p.length_squared())))
	return ImageTexture.create_from_image(image)

static func draw(canvas: CanvasItem, foot: Vector2, radius: Vector2, opacity: float, atlas: Dictionary = {}) -> void:
	if opacity <= 0.0:
		return
	var source: Texture2D = atlas.get(texture,texture)
	canvas.draw_texture_rect(source,Rect2(foot-radius,radius*2.0),false,Color(1,1,1,opacity))

static func civilian(canvas: CanvasItem, point: Vector2, atlas: Dictionary = {}) -> void:
	draw(canvas,point+Vector2(0,11),Vector2(13,5),TROOP_ALPHA,atlas)

extends RefCounted

# One shared falloff texture. Sizes are radii in the caller's coordinate system.
static var _falloff: GradientTexture2D

static func pool(canvas: CanvasItem, point: Vector2, radii: Vector2, color: Color) -> void:
	if color.a <= 0.001:return
	if _falloff == null:
		var gradient := Gradient.new()
		gradient.offsets = PackedFloat32Array([0.0,0.22,0.54,1.0])
		gradient.colors = PackedColorArray([Color.WHITE,Color(Color.WHITE,0.66),Color(Color.WHITE,0.19),Color(Color.WHITE,0)])
		_falloff = GradientTexture2D.new()
		_falloff.width = 128
		_falloff.height = 128
		_falloff.fill = GradientTexture2D.FILL_RADIAL
		_falloff.fill_from = Vector2(0.5,0.5)
		_falloff.fill_to = Vector2(1,0.5)
		_falloff.gradient = gradient
	canvas.draw_texture_rect(_falloff,Rect2(point-radii,radii*2.0),false,color)

static func star(canvas: CanvasItem, point: Vector2, radius: float, color: Color) -> void:
	var x := Vector2.RIGHT*radius
	var y := Vector2.DOWN*radius
	canvas.draw_colored_polygon(PackedVector2Array([point-y,point+x*0.42,point+y,point-x*0.42]),color)

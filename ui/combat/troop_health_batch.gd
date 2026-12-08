extends RefCounted
var _quad := QuadMesh.new()
var _pool: Array[MultiMesh] = []
var _cursor := 0
var _rects: Array[Rect2] = []
var _colors: Array[Color] = []
var _native := LegionSpriteBuffer.new()
var _axes := PackedVector4Array()
var _origins := PackedVector2Array()
var _packed_colors := PackedColorArray()

func _init() -> void:
	_quad.size = Vector2.ONE

func begin_frame() -> void:
	_cursor = 0
	_rects.clear()
	_colors.clear()

func add(canvas: CanvasItem, soldier: CombatTarget, center: Vector2, size: Vector2, ink: Color, clock: float) -> void:
	if not CombatHealthView.is_visible(soldier,clock):
		return
	if clock < soldier.danger_until:
		flush(canvas)
		CombatHealthView.draw(canvas,soldier,center,size,ink,clock)
		return
	var ratio := clampf(soldier.hp/soldier.max_hp,0.0,1.0)
	if ratio <= 0.25:
		ink = CombatHealthView.CRITICAL_INK
	elif ratio <= 0.5:
		ink = CombatHealthView.WOUNDED_INK
	var box := Rect2(center-size*0.5,size)
	_rects.append(box.grow(1.0))
	_colors.append(Color("#101722"))
	_rects.append(box)
	_colors.append(Color("#344355"))
	_rects.append(Rect2(box.position,Vector2(size.x*ratio,size.y)))
	_colors.append(ink)

func flush(canvas: CanvasItem) -> void:
	if _rects.is_empty():
		return
	if _cursor == _pool.size():
		var created := MultiMesh.new()
		created.transform_format = MultiMesh.TRANSFORM_2D
		created.use_colors = true
		created.mesh = _quad
		_pool.append(created)
	var mesh := _pool[_cursor]
	_cursor += 1
	if mesh.instance_count < _rects.size():
		mesh.instance_count = maxi(32,maxi(_rects.size(),mesh.instance_count*2))
	_axes.resize(_rects.size())
	_origins.resize(_rects.size())
	_packed_colors.resize(_rects.size())
	for i in _rects.size():
		var box := _rects[i]
		_axes[i] = Vector4(box.size.x,0.0,0.0,box.size.y)
		_origins[i] = box.get_center()
		_packed_colors[i] = _colors[i]
	mesh.buffer = _native.pack_live(_axes,_origins,_packed_colors,mesh.instance_count)
	mesh.visible_instance_count = _rects.size()
	canvas.draw_multimesh(mesh, null)
	_rects.clear()
	_colors.clear()

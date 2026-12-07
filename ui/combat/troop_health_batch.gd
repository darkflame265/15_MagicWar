extends RefCounted
var _quad := QuadMesh.new()
var _pool: Array[MultiMesh] = []
var _cursor := 0
var _rects: Array[Rect2] = []
var _colors: Array[Color] = []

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
		mesh.instance_count = maxi(32,_rects.size())
	mesh.visible_instance_count = _rects.size()
	for i in _rects.size():
		var box := _rects[i]
		mesh.set_instance_transform_2d(i,Transform2D(0.0,box.size,0.0,box.get_center()))
		mesh.set_instance_color(i,_colors[i])
	canvas.draw_multimesh(mesh, null)
	_rects.clear()
	_colors.clear()

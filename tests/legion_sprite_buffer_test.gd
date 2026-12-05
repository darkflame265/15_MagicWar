extends SceneTree

func _initialize() -> void:
	var builder := LegionSpriteBuffer.new()
	var points := PackedVector2Array([Vector2(80, 120), Vector2(50, 25)])
	var basis := PackedVector4Array()
	var cells := PackedVector4Array()
	basis.resize(8)
	basis.fill(Vector4(1, 0, 0, 1))
	basis[1] = Vector4(-1, 0, 0, 1)
	for index in 16:
		cells.append(Vector4(index * 128, 256, 128, 128))
	var body := Rect2(-20, -24, 40, 40)
	var result := builder.build(points, basis, cells, body, 1)
	var expected := PackedFloat32Array([
		40, 0, 0, 80, 0, 40, 0, 116, 0, 256, 128, 128,
		-40, 0, 0, 50, 0, 40, 0, 21, 384, 256, 128, 128
	])
	if result != expected:
		push_error("Legion sprite buffer did not preserve sprite origins, mirroring, or frame cells.")
		quit(1)
		return
	if not builder.build(points, PackedVector4Array(), cells, body, 1).is_empty():
		push_error("Legion sprite buffer accepted incomplete direction data.")
		quit(1)
		return
	print("PASS sprite buffer preserves translated/mirrored instances and atlas frame selection")
	quit()

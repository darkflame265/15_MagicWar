extends SceneTree

const Arena = preload("res://battlefield/arena.gd")

func _initialize() -> void:
	var field := Rect2(100, 200, 1000, 600)
	var viewport := Vector2(400, 300)
	var zoom := Vector2.ONE
	assert(Arena.bounded_camera_center(Vector2(100, 200), field, viewport, zoom).is_equal_approx(Vector2(300, 350)))
	assert(Arena.bounded_camera_center(Vector2(1100, 800), field, viewport, zoom).is_equal_approx(Vector2(900, 650)))
	assert(Arena.bounded_camera_center(Vector2(600, 500), field, viewport, zoom).is_equal_approx(Vector2(600, 500)))
	assert(Arena.bounded_camera_center(Vector2(1100, 500), field, viewport, Vector2(2, 2)).is_equal_approx(Vector2(1000, 500)))
	assert(Arena.bounded_camera_center(Vector2(100, 200), field, Vector2(1200, 300), zoom).is_equal_approx(Vector2(600, 350)))
	assert(Arena.bounded_camera_center(Vector2(1100, 800), field, Vector2(1200, 900), zoom).is_equal_approx(field.get_center()))
	print("BLINK CAMERA BOUNDS PASS")
	quit()

extends SceneTree

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var Arena = load("res://battlefield/arena.gd")
	var field := Rect2(100, 200, 1000, 600)
	var viewport := Vector2(400, 300)
	var zoom := Vector2.ONE
	assert(Arena.bounded_camera_center(Vector2(100, 200), field, viewport, zoom).is_equal_approx(Vector2(300, 350)))
	assert(Arena.bounded_camera_center(Vector2(1100, 800), field, viewport, zoom).is_equal_approx(Vector2(900, 650)))
	assert(Arena.bounded_camera_center(Vector2(600, 500), field, viewport, zoom).is_equal_approx(Vector2(600, 500)))
	assert(Arena.bounded_camera_center(Vector2(1100, 500), field, viewport, Vector2(2, 2)).is_equal_approx(Vector2(1000, 500)))
	assert(Arena.bounded_camera_center(Vector2(100, 200), field, Vector2(1200, 300), zoom).is_equal_approx(Vector2(600, 350)))
	assert(Arena.bounded_camera_center(Vector2(1100, 800), field, Vector2(1200, 900), zoom).is_equal_approx(field.get_center()))
	for size in [Vector2(1920,1080),Vector2(2560,1080),Vector2(1280,1024),Vector2(1080,1920)]:
		for bounds in [field,Rect2(0,0,1280,720),Rect2(0,0,1600,960),Rect2(0,0,2400,1350)]:
			var minimum: float=Arena.minimum_camera_zoom(bounds,size)
			for factor in [1.0,1.3,1.75]:
				var z: Vector2=Vector2.ONE*minimum*factor
				var half: Vector2=size/z/2.0
				for target in [bounds.position,bounds.end,Vector2(bounds.position.x,bounds.end.y),Vector2(bounds.end.x,bounds.position.y),bounds.get_center()]:
					var center: Vector2=Arena.bounded_camera_center(target,bounds,size,z)
					assert(bounds.grow(.002).encloses(Rect2(center-half,half*2)))
	var cover:=FormationCover.new(BarrierSystem.new(),false,false,false,true)
	var empty:=PackedVector3Array()
	var edge:=BattleSpells.blink_landing(Vector2(field.position.x-8.0,field.get_center().y),empty,field,cover)
	assert(edge.is_finite() and field.grow(-CombatTarget.DEFAULT_HIT_RADIUS).has_point(edge))
	assert(not BattleSpells.blink_landing(Vector2(field.position.x-13.0,field.get_center().y),empty,field,cover).is_finite())
	assert(not BattleSpells.blink_landing(Vector2.INF,empty,field,cover).is_finite())
	assert(BattleSpells.blink_landing(field.get_center(),empty,field,cover)==field.get_center())
	print("BLINK CAMERA BOUNDS PASS")
	quit()

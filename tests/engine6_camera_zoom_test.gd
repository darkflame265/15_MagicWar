extends "res://tests/engine6_campaign_practice_parity_test.gd"

func inside(a,label: String) -> void:
	var view: Rect2=a._view_bounds()
	var field: Rect2=a.battle.field
	check(field.grow(.02).encloses(view),label+" visible world inside map "+str(view)+" / "+str(field))

func wheel(a,direction: int,factor:=1.0) -> void:
	var event:=InputEventMouseButton.new()
	event.button_index=direction as MouseButton
	event.pressed=true
	event.factor=factor
	event.position=a.get_viewport_rect().size*.5
	a._input(event)

func camera_step(a,delta: float) -> void:
	a._process(delta)

func exercise_zoom(a,loc:int,practice:bool) -> void:
	setup_mode(a,loc,practice)
	var label: String="%s/%s" % [loc,practice]
	var base:float=a._zoom_default
	var min_zoom:float=a._minimum_camera_zoom()
	check(is_equal_approx(a.camera.zoom.x,base) and base>=min_zoom,label+" safe initial zoom")
	inside(a,label+" initial")
	wheel(a,MOUSE_BUTTON_WHEEL_UP)
	check(a._zoom_target>base,label+" actual wheel input")
	camera_step(a,.06)
	check(a.camera.zoom.x>base and a.camera.zoom.x<=a._zoom_target,label+" smooth zoom")
	inside(a,label+" during tween")
	wheel(a,MOUSE_BUTTON_WHEEL_UP,100.0)
	camera_step(a,.12)
	check(is_equal_approx(a.camera.zoom.x,base*1.75),label+" max")
	inside(a,label+" max")
	var field:Rect2=a.battle.field
	var pos:Vector2=a.bodies[0]
	a._retarget_blink_camera(pos,field.end)
	inside(a,label+" blink edge")
	check(is_equal_approx(a.camera.zoom.x,base*1.75),label+" blink keeps zoom")
	wheel(a,MOUSE_BUTTON_WHEEL_DOWN,100.0)
	camera_step(a,.04)
	inside(a,label+" zoom out tween")
	camera_step(a,.12)
	check(is_equal_approx(a.camera.zoom.x,min_zoom),label+" min")
	inside(a,label+" min")
	for point in [field.position,field.end,Vector2(field.position.x,field.end.y),Vector2(field.end.x,field.position.y)]:
		a.camera.position=a._bounded_camera_center(point)
		a.camera.force_update_scroll()
		inside(a,label+" corner")
	wheel(a,MOUSE_BUTTON_WHEEL_UP,4.0)
	camera_step(a,.12)
	var requested:float=a._zoom_target
	a._resize_forest_camera()
	check(is_equal_approx(a._zoom_target,requested),label+" resize keeps requested zoom")
	inside(a,label+" resize handler")
	var home:=InputEventKey.new()
	home.physical_keycode=KEY_HOME
	home.pressed=true
	a._input(home)
	camera_step(a,.12)
	check(is_equal_approx(a.camera.zoom.x,base),label+" Home resets map default")
	inside(a,label+" home")
	if loc==LOC.LORD_HALL or loc==LOC.LORD_DUEL:
		wheel(a,MOUSE_BUTTON_WHEEL_UP,3.0)
		camera_step(a,.12)
		a.player_hp=0.0
		a._physics_process(1.0/60.0)
		var restart:=InputEventKey.new()
		restart.physical_keycode=KEY_R
		restart.pressed=true
		a._input(restart)
		check(a.player_hp>0.0 and a._entry_preparing() and is_equal_approx(a.camera.zoom.x,a._zoom_default),label+" R retry resets camera")
		inside(a,label+" retry")

func run() -> void:
	var a=load("res://tests/engine6_scripted_input_arena.tscn").instantiate()
	root.add_child(a)
	a.set_process(false)
	a.set_physics_process(false)
	a._campaign_unlocks=BattleUnlocks.new()
	a._campaign_unlocks.saves_enabled=false
	for loc in Route.ORDER:
		for practice in [false,true]:
			exercise_zoom(a,loc,practice)
	a.free()
	await process_frame
	print("CAMERA_ZOOM checks=",checks," failures=",failures)
	quit(int(failures>0))

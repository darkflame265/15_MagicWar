extends SceneTree
const Motion=preload("res://ui/combat/player_motion_frames.gd")
var checks:=0
var failures:=0
func _initialize()->void:run.call_deferred()
func check(ok:bool,label:String)->void:
	checks+=1
	if not ok:
		failures+=1
		printerr("FAIL ",label)
func check_player_pose() -> void:
	var pose := PlayerPose.new()
	for sector in 8:
		var direction := Vector2.from_angle(sector * PI / 4.0)
		pose.settle(direction)
		pose.advance(0.016, direction * 380, Vector2.ZERO, false, 0.0, direction)
		check(pose._glide_frame(0.0,false) == 0, "launch follows movement")
		for tick in 5:
			var dt := 0.121 if tick == 0 else 0.11
			pose.advance(dt, direction * 380, Vector2.ZERO, false, 1.0, direction)
			var frame := pose._glide_frame(1.0, false)
			check(frame == [0,1,2,1,0][tick], "loop or original direction")
			if frame >= 0:
				var sprite: Texture2D = PlayerPose.GLIDES[sector]
				check(sprite.get_size() == Vector2(576,192), "shared pivot and cell")
				check(pose.render_key(1.0,0.0,Vector2.ZERO,false,1.0).back() == frame, "cached frame")
		check(pose._glide_frame(1.0,true) == -1, "held attack overrides glide")
		pose.advance(0.016, Vector2.ZERO, Vector2.ZERO, false, 1.1, Vector2.ZERO, false)
		check(pose._flight_speed == 0.0 and pose._glide_frame(1.1,false) == -1, "brake")
		pose.advance(0.016, -direction * 380, Vector2.ZERO, false, 1.2, -direction)
		check(pose._glide_frame(1.2,false) == 0 and pose._frames.clip == &"move_start", "reverse during brake")
	pose.reset()
	for tick in 15:
		pose.advance(0.016, Vector2.RIGHT * 380, Vector2.ZERO, false, 2.0, Vector2.RIGHT)
	pose.advance(0.016, Vector2.RIGHT * 380, Vector2.ZERO, false, 2.1, Vector2.RIGHT, false)
	check(pose._glide_frame(2.1,false) == -1, "no travel at wall")
	pose.advance(0.016, Vector2.RIGHT * 380, Vector2.ZERO, false, 2.2, Vector2.RIGHT, true, true)
	check(pose._frames.frame == -1 and pose._flight_speed == 0.0, "shield suspends motion")
	pose.advance(0.016, Vector2.RIGHT * 380, Vector2.ZERO, false, 2.3)
	check(pose._glide_frame(2.3,false) == 0, "resume after guard")
	pose.resurrect(2.3)
	check(pose._glide_frame(2.3,false) == -1, "same tick ritual")
	pose.settle()
	check(pose._frames.frame == -1 and pose._flight_speed == 0.0, "teleport clears momentum")

func check_draw_commands() -> void:
	var canvas := Node2D.new()
	root.add_child(canvas)
	var pose := PlayerPose.new()
	var rendered := [0]
	canvas.draw.connect(func():
		for sector in 8:
			var direction := Vector2.from_angle(sector * PI / 4.0)
			pose.settle(direction)
			for tick in 48:
				var movement := direction if tick < 32 else Vector2.ZERO
				pose.advance(1.0 / 60.0, movement * 380, Vector2.ZERO, false, tick / 60.0, movement)
				pose.draw(canvas, Vector2.ZERO, tick / 60.0, 0.0, Vector2.ZERO, false)
				rendered[0] += 1
	, CONNECT_ONE_SHOT)
	canvas.queue_redraw()
	await process_frame
	await process_frame
	check(rendered[0] == 8 * 48, "canvas accepts all movement draw commands")
	canvas.free()

func check_flight() -> void:
	var p := PlayerPose.new()
	var east := Vector2.RIGHT * 380
	p.advance(.016,east,Vector2.ZERO,false,0.0)
	check(p._glide_frame(0.0,false) == 0, "instant launch")
	p.advance(.24,east,Vector2.ZERO,false,.24)
	check(p._glide_frame(.24,false) == 1, "handoff to cloth")
	p.advance(.016,Vector2(260,260),Vector2.ZERO,false,.256)
	check(p._glide_frame(.256,false) == 1, "adjacent turn keeps phase")
	p.advance(.016,east,Vector2.ZERO,false,.272)
	p.advance(.016,east * .8,Vector2.ZERO,false,.288,Vector2.ZERO)
	check(p._glide_frame(.288,false) == 0, "coast facing forward")
	p.advance(.07,east * .4,Vector2.ZERO,false,.358,Vector2.ZERO)
	check(p._glide_frame(.358,false) == -1, "upright at low speed")
	p.cast(Vector2.RIGHT * 100,.359)
	check(not p._movement_visible(.359,false), "cast interrupts braking in same tick")
	p.settle()
	p.advance(.016,east,Vector2.ZERO,false,1.0,Vector2.RIGHT,false)
	check(p._glide_frame(1.0,false) == -1, "cannot launch into wall")
	p.settle()
	p.advance(.016,east * .1,Vector2.ZERO,false,1.1)
	p.advance(.016,Vector2.ZERO,Vector2.ZERO,false,1.116)
	check(p._glide_frame(1.116,false) == -1, "tap stays upright")
	p.advance(.16,east,Vector2.ZERO,true,1.276)
	check(p._glide_frame(1.276,false) == -1, "dash takes precedence")

func check_crest_release() -> void:
	for sector in 8:
		var pose := PlayerPose.new()
		var velocity := Vector2.from_angle(sector * PI / 4.0) * 380.0
		pose.advance(.016,velocity,Vector2.ZERO,false,0.0)
		pose.advance(.35,velocity,Vector2.ZERO,false,.35)
		check(pose._glide_frame(.35,false) == 2, "high hem")
		pose.advance(.016,velocity * .92,Vector2.ZERO,false,.366,Vector2.ZERO)
		check(pose._glide_frame(.366,false) == 1, "mid hem on release")
		pose.advance(.067,velocity * .58,Vector2.ZERO,false,.433,Vector2.ZERO)
		check(pose._glide_frame(.433,false) == 0, "low hem on release")
		pose.advance(.017,Vector2.ZERO,Vector2.ZERO,false,.45,Vector2.ZERO,false)
		check(pose._glide_frame(.45,false) == -1, "upright without counter-lean")

func check_velocity_ramp() -> void:
	var arena_script = load("res://battlefield/arena.gd")
	const DT := 1.0 / 60.0
	for instant in [false, true]:
		var pose := PlayerPose.new()
		var velocity := Vector2.ZERO
		var transitions := []
		for tick in 60:
			var intent := Vector2.RIGHT if tick < 36 else Vector2.ZERO
			var accel: float = arena_script.FLIGHT_ACCELERATION if tick < 36 else arena_script.FLIGHT_BRAKING
			var target: Vector2 = intent * arena_script.FLIGHT_SPEED
			velocity = target if instant else velocity.move_toward(target, accel * DT)
			pose.advance(DT, velocity, Vector2.ZERO, false, tick * DT, intent, not velocity.is_zero_approx())
			var flying := pose._glide_frame(tick * DT,false) >= 0
			if transitions.is_empty() or transitions.back() != flying:
				transitions.append(flying)
		check(transitions == ([true,false] if instant else [false,true,false]), "launch and settle once at campaign speed, instant=" + str(instant))

func run()->void:
	check_crest_release()
	check_velocity_ramp()
	check_flight()
	check_player_pose()
	await check_draw_commands()
	var m=Motion.new()
	m.reset()
	check(m.selection()==[&"",2,-1],"fallback on reset")
	m.advance(0.016,Vector2.ZERO,Vector2.RIGHT,0)
	check(m.selection()==[&"move_start",0,0],"input tick starts anticipation without velocity")
	m.advance(.049,Vector2.RIGHT*50,Vector2.RIGHT,0)
	check(m.frame==0,"50ms first keyframe")
	m.advance(.002,Vector2.RIGHT*80,Vector2.RIGHT,0)
	check(m.frame==1,"second authored frame")
	m.advance(.07,Vector2.RIGHT*200,Vector2.RIGHT,0)
	check(m.clip==&"glide" and m.frame==0,"glide follows start")
	m.advance(.11,Vector2.RIGHT*380,Vector2.RIGHT,0)
	check(m.frame==1,"glide loop frame")
	m.advance(.22,Vector2.RIGHT*380,Vector2.RIGHT,0)
	check(m.frame==1,"cape returns through middle pose")
	m.advance(.11,Vector2.RIGHT*380,Vector2.RIGHT,0)
	check(m.frame==0,"glide wraps")
	m.advance(.016,Vector2.RIGHT*300,Vector2.LEFT,4)
	check(m.selection()==[&"turn",4,0],"direction transition uses actual facing")
	m.advance(.016,Vector2.LEFT*180,Vector2.ZERO,4)
	check(m.clip==&"move_stop" and m.frame==0,"release interrupts turn immediately")
	m.advance(.066,Vector2.LEFT*100,Vector2.ZERO,4)
	check(m.frame==1,"brake follow-through")
	m.advance(.091,Vector2.ZERO,Vector2.ZERO,4)
	check(m.frame==2,"settling")
	m.advance(.106,Vector2.ZERO,Vector2.ZERO,4)
	check(m.frame==-1,"return to original idle")
	m.advance(.016,Vector2.ZERO,Vector2.LEFT,4)
	m.advance(.016,Vector2.ZERO,Vector2.ZERO,4)
	check(m.clip==&"move_stop","short tap can interrupt start")
	m.advance(.016,Vector2.UP,Vector2.UP,6)
	check(m.clip==&"move_start" and m.sector==6,"new input interrupts stop")
	m.advance(.016,Vector2.UP,Vector2.UP,6,true)
	check(m.frame==-1,"actual higher priority action keeps old renderer")
	m.advance(.016,Vector2.UP*200,Vector2.UP,6,false)
	check(m.clip==&"glide","resume moving after action")
	m.advance(.016,Vector2.ZERO,Vector2.UP,6)
	check(m.clip==&"move_stop","blocked movement settles")
	m.advance(.27,Vector2.ZERO,Vector2.UP,6)
	check(m.frame==-1,"held blocked input not endless glide")
	m.advance(.27,Vector2.ZERO,Vector2.UP,6)
	check(m.frame==-1,"held blocked input not repeated start")
	m.advance(.016,Vector2.UP*40,Vector2.UP,6)
	check(m.clip==&"move_start","unblocked movement starts")
	m.advance(.016,Vector2.ZERO,Vector2.UP,6)
	check(m.clip==&"move_stop","movement stops against obstruction")
	m.advance(.016,Vector2.UP*40,Vector2.UP,6)
	check(m.clip==&"move_start","unblocked motion interrupts brake immediately")
	for dir in range(8):
		m.reset(dir)
		m.advance(.016,Vector2.RIGHT,Vector2.RIGHT,dir)
		check(m.selection()==[&"move_start",dir,0],"all eight directions")
	print("PLAYER_MOTION_FRAMES checks=",checks," failures=",failures)
	quit(int(failures>0))

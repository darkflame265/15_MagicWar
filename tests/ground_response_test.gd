extends SceneTree

const Ground = preload("res://battlefield/ground_response.gd")
const VIEW := Rect2(0,0,1280,720)
const STEP := 1.0/60.0
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> void:
	if not ok:
		push_error(message)
		failures += 1

func run() -> void:
	var fx := Ground.new()
	root.add_child(fx)
	fx.reset(true,null)
	check(Ground.SHEET.get_size() == Vector2(2048,128), "atlas layout")
	var p := Vector2(195,420)
	fx.advance(STEP,p,p,false,VIEW)
	check(fx._motes.is_empty() and fx._birds[0] == -INF, "quiet start")
	fx.advance(STEP,p,p+Vector2(4,0),false,VIEW)
	check(fx._motes.size() == 1 and fx._motes[0].cell == Ground.DUST, "dirt movement")
	fx.advance(STEP,Vector2(230,405),Vector2(246,405),true,VIEW)
	check(fx._motes.size() > 5 and fx._leaves.has(Vector2.INF), "dash disturbs leaf patch")
	check(fx._motes[1].travel.y * fx._motes[2].travel.y < 0, "wake on both sides")
	check(fx._birds[0] < fx._birds[2] and fx._birds[3] == -INF, "staggered local flock")
	check(fx._hares[0] > 0 and fx._hares[1] == -INF, "local hare")
	for i in 30:
		fx.advance(STEP,p,p,false,VIEW)
	await process_frame
	await process_frame
	fx.reset(true,null)
	fx.advance(STEP,p,Vector2(1050,420),false,VIEW)
	check(fx._motes.is_empty() and not fx._leaves.has(Vector2.INF), "no blink trail")
	fx.reset(false,VillageEntrance.new())
	check(fx._leaves.is_empty() and fx._birds[0] == -INF, "forest teardown")
	fx.advance(STEP,Vector2(100,100),Vector2(104,100),false,VIEW)
	check(fx._motes.size() == 1 and fx._motes[0].cell == 14, "grass movement")
	fx.reset(false,LordGate.new(true,true))
	check(fx.surface(p) == Ground.Surface.PAVING, "hall paving")
	for i in 120:
		fx.advance(STEP,p,p+Vector2(17,0),true,VIEW)
	check(fx._motes.size() == Ground.LIMIT and fx._pool.is_empty(), "bounded pool")
	for i in 60:
		fx.advance(STEP,p,p,false,VIEW)
	check(fx._motes.is_empty() and fx._pool.size() == Ground.LIMIT, "pool restored")
	fx.reset(false,null)
	check(not fx.visible, "inactive outside campaign")
	fx.free()
	print("GROUND_RESPONSE failures=", failures)
	quit(int(failures != 0))

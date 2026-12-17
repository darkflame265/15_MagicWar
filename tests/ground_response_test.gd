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
	check(Ground._stride(0.10)==0.0 and Ground._stride(0.90)==1.0,"feet stay planted at takeoff and landing")
	check(Ground._jump_frame(0.0)==8 and Ground._jump_frame(1.0)==8,"land in crouch")
	check(Ground._lift(0.0)==0.0 and Ground._lift(1.0)==0.0 and is_equal_approx(Ground._lift(0.5),1.0),"grounded arc")
	fx._idle_time[0] = 3.15
	fx._advance_hare_idle(0,0.0)
	var approach: Vector2 = Ground.HARES[0]
	fx.advance(STEP,approach,approach,false,VIEW)
	check(fx._hares[0] > fx._clock,"finish airborne hop before fleeing")
	for i in 13:
		fx.advance(STEP,approach,approach,false,VIEW)
	check(fx._hare_points[0].is_equal_approx(approach+Vector2(-22,-6)),"escape starts where the hop landed")
	fx.reset(true,null)
	check(Ground.SHEET.get_size() == Vector2(2048,128), "atlas layout")
	check(Ground.IDLE.get_size() == Vector2(1536,128), "idle and pile atlas")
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
	fx.advance(STEP,Vector2(246,405),Vector2(262,405),true,VIEW)
	check(fx._leaves.size() == 30+60, "dash releases 60 leaves")
	for i in 30:
		fx.advance(STEP,p,p,false,VIEW)
	await process_frame
	await process_frame
	check(fx._depth[0] == 3 and fx._depth[1] == 0, "local dash scatters full pile")
	for i in 70:
		fx.advance(STEP,p,p,false,VIEW)
	var landed := fx._leaves[30]
	check(landed.is_finite() and landed.distance_to(Ground.PILES[0]) > 20, "pile leaf landed")
	if landed.is_finite():
		fx.advance(STEP,landed-Vector2(1,13),landed-Vector2(0,13),false,VIEW)
		check(not fx._leaves[30].is_finite(), "settled leaf can lift again")
	fx.reset(true,null)
	var edge := Vector2(291,394)
	fx.advance(STEP,edge,edge+Vector2.RIGHT,false,VIEW)
	fx.advance(STEP,edge+Vector2.RIGHT,edge,false,VIEW)
	check(fx._depth[0] == 1 and fx._leaves.size() == 30+20, "one layer per walking pass")
	check(fx._alert[0] and fx._hares[0] == -INF, "alert before escape")
	var hopped := false
	for i in 140:
		fx.advance(STEP,p,p,false,VIEW)
		hopped = hopped or fx._bird_points[4] != Ground.BIRDS[4]
	check(fx._alert[0] == 0 and hopped, "ambient hops and resumed idle")
	for i in 320:
		fx.advance(0.1,p,p,false,VIEW)
	check(not fx._leaves.has(Vector2.INF) and fx._leaves.size() == 30+20+Ground.WIND_LIMIT, "bounded wind leaves land")
	var total := 0
	for bucket in fx._resting.values():
		total += bucket.size()
	check(total == fx._leaves.size(), "one grid entry per resting leaf")
	fx.reset(true,null)
	check(fx._depth[0] == 0 and fx._leaves.size() == 30, "restore forest on re-entry")
	fx.advance(STEP,p,Vector2(1050,420),false,VIEW)
	check(fx._motes.is_empty() and not fx._leaves.has(Vector2.INF), "no blink trail")
	for center in Ground.PILES:
		var foot: Vector2 = center-Vector2(0,13)
		fx.advance(STEP,foot-Vector2(16,0),foot,true,VIEW)
	check(fx._leaves.size() == 30+60*Ground.PILES.size(), "successive piles release all layers")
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

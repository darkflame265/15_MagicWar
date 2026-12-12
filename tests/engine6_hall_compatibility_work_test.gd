extends SceneTree
const Deployment=preload("res://battlefield/legion_deployment.gd")
const Ledger=preload("res://systems/operation_ledger.gd")
var checks:=0
var failures:=0

func _initialize() -> void:run.call_deferred()
func check(ok: bool,label: String) -> void:
	checks+=1
	if not ok:
		failures+=1
		printerr("FAIL ",label)

func test_mouth_candidates() -> void:
	var d:=Deployment.new()
	var occupied: Array[BattalionBattle.Soldier]=[]
	for i in 77:
		var u:=BattalionBattle.Soldier.new()
		u.team=0
		u.field_role=BattalionBattle.Role.SHIELD
		u.hp=100.0
		u.active=true
		u.hit_radius=16.0
		u.position=Vector2(900+i*25,800)
		u.previous=u.position
		occupied.append(u)
	# Two densely occupied mouths, 22 possible near-mouth points.
	for base in [Vector2(220,340),Vector2(220,620)]:
		for k in range(-5,6):
			d.live_clearance_points.append(base+Vector2(8,k*12))
	for i in 8:
		var u:=occupied[i]
		u.position=Vector2(228,340 if i<4 else 620)+Vector2(0,36*(i%4)-54)
		u.previous=u.position
	var reference:=Ledger.new()
	var candidate:=Ledger.new()
	reference.initialize(["mouth.bounds","mouth.distance"])
	candidate.initialize(["mouth.bounds","mouth.distance"])
	var a:=d._script_portal_candidates(occupied,Vector2(600,600),18.0,10.0,false,reference)
	var b:=d._script_portal_candidates(occupied,Vector2(600,600),18.0,10.0,true,candidate)
	check(not a.is_empty() and a==b,"blocked mouths exact ordered candidate parity")
	var old_count: int=reference.snapshot()["mouth.distance"]
	var new_count: int=candidate.snapshot()["mouth.distance"]
	var bounds_count: int=candidate.snapshot()["mouth.bounds"]
	check(old_count==1694 and new_count==176 and bounds_count==77,"fixed roster actual predicate counts")
	print("HALL_MOUTH_WORK reference=",old_count," candidate=",new_count," bounds=",bounds_count)
	# Random fixed-seed layouts, including enemy or busy blocker, player
	# obstruction, differing radius and exact-near-boundary placements.
	var rng:=RandomNumberGenerator.new()
	rng.seed=20261212
	for k in 64:
		for i in 12:
			var u:=occupied[i]
			u.position=Vector2(rng.randf_range(175,290),rng.randf_range(265,695))
			u.previous=u.position
			u.team=int(i%5==0)
			u.hit_radius=16.0 if i%3 else 28.0
			u.stun_until=12.0 if i%7==0 else 0.0
		var player:=Vector2(rng.randf_range(175,700),rng.randf_range(265,695))
		check(d._script_portal_candidates(occupied,player,18.0,10.0,false)==d._script_portal_candidates(occupied,player,18.0,10.0,true),"ordered parity "+str(k))
	# Empty and tangent bounds, including the inclusive broadphase edge.
	d.live_clearance_points=PackedVector2Array([Vector2(100,100)])
	occupied.resize(1)
	occupied[0].team=0
	occupied[0].stun_until=0.0
	occupied[0].hit_radius=16.0
	for x in [65.999,66.0,66.001,134.0,133.999,134.001]:
		occupied[0].position=Vector2(x,100)
		occupied[0].previous=occupied[0].position
		check(d._script_portal_candidates(occupied,Vector2(800,800),18.0,10.0,false)==d._script_portal_candidates(occupied,Vector2(800,800),18.0,10.0,true),"tangent parity")
	d.live_clearance_points.clear()
	check(d._script_portal_candidates(occupied,Vector2.ZERO,18.0,10.0,false)==d._script_portal_candidates(occupied,Vector2.ZERO,18.0,10.0,true),"empty mouths")

func frame_signature(frame) -> Array:
	var rows: Array=[]
	for layer in frame.slices:
		rows.append([layer.soldiers.duplicate(),layer.points.duplicate(),layer.aim_squads.duplicate(),layer.healers.duplicate(),layer.healer_points.duplicate(),layer.rise_markers.duplicate(),layer.visible_risers])
	return rows

func test_hall_frame() -> void:
	var a=load("res://battlefield/arena.tscn").instantiate()
	root.add_child(a)
	a.set_process(false)
	a.set_physics_process(false)
	a.unlocks.saves_enabled=false
	a._development_maps._campaign_ai.select(5)
	a._development_maps._campaign_record.button_pressed=false
	a._start_development_map(DevelopmentMapMenu.Location.LORD_HALL)
	a.set_process(false)
	a.set_physics_process(false)
	a.player_target.max_hp=10000.0
	a.player_hp=10000.0
	check(a.village.scenery.is_empty(),"authored hall has no occlusion consumers")
	var map: BattleStage=a._entry_map()
	a.bodies[0]=Vector2(map.entry_safe_zone.end.x+32.0,map.entry_safe_zone.get_center().y)
	for i in 180:a._physics_process(1.0/60.0)
	var old_total:=0
	var depths: Array[float]=[]
	for f in [0.0,0.25,0.5,0.75,1.0]:
		var player: Vector2=a.old_player.lerp(a.bodies[0],f)
		var reference=a._collect_troop_draw_slices(f,depths,player)
		var expected:=frame_signature(reference)
		old_total+=reference.occluders.size()
		var candidate=a._collect_troop_draw_slices(f,depths,Vector2.INF)
		check(candidate.occluders.is_empty() and frame_signature(candidate)==expected,"body/pose/depth dispatch unchanged")
	check(old_total>0,"real actor occluders avoided")
	print("HALL_OCCLUDERS frames=5 reference_points=",old_total," candidate_points=0")
	a.free()

func run() -> void:
	test_mouth_candidates()
	test_hall_frame()
	print("HALL_COMPAT_WORK checks=",checks," failures=",failures)
	quit(int(failures>0))

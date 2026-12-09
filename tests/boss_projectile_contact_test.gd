extends SceneTree
## Regression for real campaign collision data including stable body IDs.
var checks := 0
var failures := 0
var sim := BulletSimulation.new()
const BOUNDS := Rect2(0,0,1200,1000)
const START := Vector2(100,500)
const SPEED := Vector2(1000,0)
const POWER := 5.0
var bodies := PackedVector2Array([Vector2(800,500),Vector2(300,500),Vector2(450,500),Vector2(600,500),Vector2(150,500)])
var teams := PackedVector4Array([Vector4.ZERO,Vector4.ZERO,Vector4.ZERO,Vector4.ZERO,Vector4(1,0,0,0)])
var radii := PackedFloat32Array([3,14,14,14,14])
var ids := PackedInt64Array([0,1001,1002,1003,1004])

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL ",label)

func hit(delta: float, edges := PackedVector4Array(), walls := PackedVector4Array(), shield := PackedVector4Array(), dash := 0.0, use_ids := true) -> PackedFloat32Array:
	return sim.advance(delta,bodies,edges,walls,4.0,BOUNDS,teams,true,radii,shield,{}, {},ids if use_ids else PackedInt64Array(),PackedInt32Array(),dash)

func shot(kind: int, speed := SPEED) -> void:
	sim.clear()
	sim.spawn(START,speed,1,POWER,3.0,kind)

func one_hit(result: PackedFloat32Array, index: int, damage: float) -> bool:
	for i in bodies.size():
		if result[i] != (damage if i == index else 0.0):
			return false
	return true

func run() -> void:
	for kind in range(BulletField.BOSS_RAIN,BulletField.BOSS_WALL+1):
		shot(kind)
		var result := hit(0.25)
		check(one_hit(result,1,POWER) and sim.get_count()==0,"first ally consumes shot "+str(kind))
		check(sim.get_impacts().size()==6 and int(sim.get_impacts()[5])==1,"single impact on first ally "+str(kind))
		check(one_hit(hit(0.8),-1,0.0) and sim.get_count()==0,"no later damage "+str(kind))
		shot(kind,Vector2(4000,0))
		check(one_hit(hit(0.2),1,POWER) and sim.get_count()==0,"swept high speed multi-body "+str(kind))
		shot(kind)
		check(one_hit(hit(0.8,PackedVector4Array(),PackedVector4Array(),PackedVector4Array(),0.0,false),1,POWER) and sim.get_count()==0,"same without IDs "+str(kind))
		# IDs and array order must not decide which geometric contact wins.
		bodies[1] = Vector2(600,500)
		bodies[3] = Vector2(300,500)
		shot(kind)
		check(one_hit(hit(0.8),3,POWER) and sim.get_count()==0,"nearest regardless of body order "+str(kind))
		bodies[1] = Vector2(300,500)
		bodies[3] = Vector2(600,500)
		teams[1] = Vector4(0,-1,0,0.82)
		shot(kind)
		check(one_hit(hit(0.8),1,1.0) and sim.get_count()==0,"front shield reduces and consumes "+str(kind))
		teams[1] = Vector4(0,1,0,0.82)
		shot(kind)
		check(one_hit(hit(0.8),1,POWER) and sim.get_count()==0,"rear shield consumes full damage "+str(kind))
		teams[1] = Vector4.ZERO
		# Neutral and background terrain remain transparent to boss shots.
		var edge := PackedVector4Array([Vector4(220,400,220,600)])
		for terrain_team in [-1,-2]:
			shot(kind)
			result = hit(0.8,edge,PackedVector4Array([Vector4(terrain_team,100,0,1)]))
			check(one_hit(result,1,POWER) and result[5]==100 and sim.get_count()==0,"terrain ignored "+str(kind)+"/"+str(terrain_team))
		shot(kind)
		result = hit(0.8,edge,PackedVector4Array([Vector4(0,100,0,1)]))
		check(one_hit(result,-1,0.0) and result[5]==95 and sim.get_count()==0,"ward before soldier "+str(kind))
		shot(kind)
		result = hit(0.8,PackedVector4Array([Vector4(375,400,375,600)]),PackedVector4Array([Vector4(0,100,0,1)]))
		check(one_hit(result,1,POWER) and result[5]==100 and sim.get_count()==0,"ward behind soldier untouched "+str(kind))
		shot(kind)
		result = hit(0.8,edge,PackedVector4Array([Vector4(0,0,0,1)]))
		check(one_hit(result,1,POWER) and sim.get_count()==0,"broken ward does not stop "+str(kind))
		# A personal shield behind the first ally must not consume mana.
		var shield := PackedVector4Array([Vector4(800,500,800,500),Vector4(96,20,0,0)])
		shot(kind)
		result = hit(0.8,PackedVector4Array(),PackedVector4Array(),shield)
		check(one_hit(result,1,POWER) and result[-2]==20 and sim.get_count()==0,"shield behind ally "+str(kind))
		bodies[0] = Vector2(230,500)
		shield = PackedVector4Array([Vector4(230,500,230,500),Vector4(96,20,0,0)])
		shot(kind)
		result = hit(0.8,PackedVector4Array(),PackedVector4Array(),shield)
		check(one_hit(result,-1,0.0) and result[-2]==17 and sim.get_count()==0,"personal shield first "+str(kind))
		shot(kind)
		check(one_hit(hit(0.8),0,POWER) and sim.get_count()==0,"player first "+str(kind))
		shot(kind)
		check(one_hit(hit(0.8,PackedVector4Array(),PackedVector4Array(),PackedVector4Array(),0.8),1,POWER) and sim.get_count()==0,"dash passes player but not ally "+str(kind))
		bodies[0] = Vector2(800,500)
	# Non-boss hostile and player-owned bullets keep their old behavior.
	shot(0)
	check(one_hit(hit(0.8),1,POWER) and sim.get_count()==0,"ordinary enemy shot unchanged")
	shot(0)
	var ordinary := hit(0.8,PackedVector4Array([Vector4(220,400,220,600)]),PackedVector4Array([Vector4(-2,100,0,1)]))
	check(one_hit(ordinary,-1,0.0) and ordinary[5]==95 and sim.get_count()==0,"ordinary enemy hits terrain")
	sim.clear()
	sim.spawn(START,SPEED,0,POWER,3.0,0,0,false,0,true)
	check(one_hit(hit(0.8),4,POWER) and sim.get_count()==0 and sim.get_player_damage()[4]==POWER,"player-owned bullet unchanged")
	# Actual BulletField updates both simulation and display instance counts.
	var field := BulletField.new()
	root.add_child(field)
	var barriers := BarrierSystem.new()
	field.spawn(START,SPEED,1,POWER,3.0,BulletField.BOSS_ORB)
	field.advance(0.25,barriers,bodies,false,teams,BOUNDS,BOUNDS,radii,null,bodies[0],Callable(),ids)
	check(field.count==0 and field._mesh.visible_instance_count==0 and one_hit(field.damage_by_body,1,POWER),"field removes visible projectile on soldier hit")
	field.free()
	print("BOSS_PROJECTILE_CONTACT checks=",checks," failures=",failures)
	quit(int(failures>0))

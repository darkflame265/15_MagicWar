extends SceneTree
const Occlusion=preload("res://battlefield/scenery_occlusion.gd")
var checks:=0
var failures:=0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool,label: String) -> void:
	checks+=1
	if not ok:
		failures+=1
		printerr("FAIL ",label)

func verify(cache: Occlusion.CandidateBatchCache,points: PackedVector2Array,mask: PackedByteArray,bounds: Array[Rect2],depths: PackedFloat64Array,expected_hit: bool) -> void:
	var before:=cache.hits
	var batch:=cache.query(points,mask)
	check(batch==BulletSimulation.scenery_candidate_batch(points,bounds,depths,mask),"exact ordered candidates")
	check(cache.hits-before==int(expected_hit),"exact cache invalidation")

func run() -> void:
	var cache:=Occlusion.CandidateBatchCache.new()
	var bounds: Array[Rect2]=[Rect2(0,0,100,100),Rect2(-100,-100,200,200),Rect2(30,20,50,100)]
	var depths:=PackedFloat64Array([50,100,45])
	var mask:=PackedByteArray([1,1,1])
	var points:=PackedVector2Array([Vector2(0,0),Vector2(100,0),Vector2(50,50),Vector2(40,44),Vector2(40,45),Vector2(-5,-6),Vector2(40,44)])
	cache.configure(bounds,depths)
	verify(cache,points,mask,bounds,depths,false)
	verify(cache,points,mask,bounds,depths,true)
	points.reverse()
	verify(cache,points,mask,bounds,depths,false)
	points[0]+=Vector2(0.125,0)
	verify(cache,points,mask,bounds,depths,false)
	mask[0]=0
	verify(cache,points,mask,bounds,depths,false)
	verify(cache,points,mask,bounds,depths,true)
	var rng:=RandomNumberGenerator.new()
	rng.seed=20261211
	for step in 64:
		points.clear()
		for i in 12:
			points.append(Vector2(rng.randi_range(-120,120),rng.randi_range(-120,120)))
		for i in mask.size():mask[i]=rng.randi_range(0,1)
		verify(cache,points,mask,bounds,depths,false)
		verify(cache,points,mask,bounds,depths,true)
	# Empty candidates, malformed mask, reset and same-size new layout.
	points.clear()
	mask.fill(1)
	verify(cache,points,mask,bounds,depths,false)
	verify(cache,points,mask,bounds,depths,true)
	var bad:=PackedByteArray([1])
	verify(cache,points,bad,bounds,depths,false)
	verify(cache,points,bad,bounds,depths,false)
	cache.invalidate()
	verify(cache,points,mask,bounds,depths,false)
	bounds[0]=Rect2(10,10,20,20)
	depths[0]=15
	cache.configure(bounds,depths)
	points.append(Vector2(12,12))
	verify(cache,points,mask,bounds,depths,false)
	verify(cache,points,mask,bounds,depths,true)
	cache.configure([],PackedFloat64Array())
	check(cache.query(PackedVector2Array(),PackedByteArray()).is_empty(),"empty stage")
	var script:=load("res://ui/combat/village_depth_layer.gd") as Script
	check(script!=null and script.can_instantiate(),"village layer integration compiles")
	print("CANDIDATE_CACHE checks=",checks," failures=",failures)
	quit(int(failures>0))

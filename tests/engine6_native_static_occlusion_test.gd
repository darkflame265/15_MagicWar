extends SceneTree
const O=preload("res://battlefield/scenery_occlusion.gd")
var checks:=0
var failures:=0
func _initialize() -> void:run.call_deferred()
func check(ok: bool,label: String) -> void:
	checks+=1
	if not ok:
		failures+=1
		if failures<=8:printerr("FAIL ",label)
func run() -> void:
	var rng:=RandomNumberGenerator.new()
	rng.seed=99192
	# Non-square source regions, transparent and threshold-adjacent pixels,
	# varying world coordinates, empty masks, strict depth and endpoint tests.
	var img:=Image.create(41,39,false,Image.FORMAT_RGBAF)
	for y in 39:
		for x in 41:
			img.set_pixel(x,y,Color(1,1,1,[0.0,0.5499,0.55,0.5501,1.0][(x*7+y*3)%5]))
	var bounds: Array[Rect2]=[]
	var depths:=PackedFloat64Array()
	var descriptors: Array=[]
	var original: Array=[]
	for i in 14:
		var box:=Rect2(Vector2(i*17-90,i*13-80),Vector2(38.25+i,49.5-i))
		var depth:=box.end.y
		var source:=Rect2i(3+i%3,2+i%5,25,26)
		var d=O.SpriteDescriptor.new(depth,box,img,source)
		bounds.append(d.candidates)
		depths.append(depth)
		descriptors.append([box,img,source] if i%3!=0 else [])
		original.append(d)
	for iteration in 360:
		var points:=PackedVector2Array()
		var player:=Vector2(rng.randf_range(-130,180),rng.randf_range(-120,160))
		var visible:=PackedByteArray()
		for i in bounds.size():
			visible.append(int((i+iteration)%4!=0))
			var box: Rect2=original[i].bounds
			if iteration%3==0:
				points.append(Vector2(box.position.x,depths[i]))
				points.append(box.position+Vector2(0,12))
				points.append(box.end+Vector2(0,8))
		for i in iteration%35:
			points.append(Vector2(rng.randf_range(-130,180),rng.randf_range(-120,160)))
		if iteration%7==0:points.clear()
		if iteration%5==0:player=original[iteration%14].bounds.position+Vector2(10,18)
		var rows:=BulletSimulation.scenery_resolve_batch(points,bounds,depths,visible,descriptors,player)
		check(rows.size()==bounds.size(),"batch shape")
		for i in rows.size():
			if descriptors[i].is_empty():
				var expected:=BulletSimulation.scenery_candidates(points,bounds[i],depths[i]) if visible[i]!=0 else PackedVector2Array()
				check(rows[i]==expected,"dynamic ordered candidates")
			else:
				var target:=int(visible[i]!=0 and O.descriptor_target_alpha(original[i],points)==O.OCCLUDED_ALPHA)
				var force:=int(visible[i]!=0 and bounds[i].has_point(player) and O.descriptor_occludes(original[i],player))
				check(rows[i]==Vector2i(target,force),"static exact target and outline")
	print("NATIVE_STATIC_OCCLUSION checks=",checks," failures=",failures)
	quit(int(failures>0))

extends SceneTree
const OCC=preload("res://battlefield/scenery_occlusion.gd")
const LOC=DevelopmentMapMenu.Location
var checks:=0
var failures:=0
var rows: Array=[]
func _initialize() -> void:
	run.call_deferred()
func check(ok: bool,label: String) -> void:
	checks+=1
	if not ok:
		failures+=1
		if failures<10:printerr("FAIL ",label)
func bag(points: PackedVector2Array) -> Dictionary:
	var result: Dictionary={}
	for p in points:result[p]=int(result.get(p,0))+1
	return result
func query_cases() -> void:
	var rng:=RandomNumberGenerator.new()
	rng.seed=20261211
	var mask:=Image.create_empty(64,64,false,Image.FORMAT_RGBA8)
	mask.fill(Color.TRANSPARENT)
	mask.fill_rect(Rect2i(4,4,29,50),Color.WHITE)
	for count in [0,1,7,8,41,95,96,500,5000]:
		var points:=PackedVector2Array()
		for i in count:
			var p:=Vector2(rng.randf_range(-1200,1800),rng.randf_range(-1200,1800))
			if i%11==0:p=Vector2(-128,128)
			if i%13==0:p=Vector2(0,0)
			points.append(p)
		var indexed=OCC.FramePoints.new(points)
		for i in 100:
			var rect:=Rect2(Vector2(rng.randf_range(-1300,1600),rng.randf_range(-1300,1600)),Vector2(rng.randf_range(0,400),rng.randf_range(0,400)))
			if i%10==0:rect=Rect2(-128,0,128,128)
			if i%11==0:rect=Rect2(-128,-128,256,256)
			if i==99:rect=Rect2(-9000,-9000,18000,18000)
			var depth: float=128.0 if i%3==0 else rng.randf_range(-1200,1800)
			var expected:=PackedVector2Array()
			for p in points:
				if p.y<depth and rect.has_point(p):expected.append(p)
			check(BulletSimulation.scenery_candidates(points,rect,depth)==expected,"native ordered broad phase")
			check(bag(indexed.query(rect,depth))==bag(expected),"indexed candidate multiplicity")
			var t:=Transform2D(.4,Vector2(-1.1,1.3),0.0,rect.position).affine_inverse()
			var b:=Rect2(-20,-30,100,140)
			check(OCC.target_alpha(points,depth,b,mask,Rect2i(0,0,64,64),t)==OCC.target_alpha(indexed,depth,b,mask,Rect2i(0,0,64,64),t),"transformed alpha")
func run() -> void:
	query_cases()
	var a=load("res://battlefield/arena.tscn").instantiate()
	root.add_child(a)
	a.set_process(false)
	a.set_physics_process(false)
	a.unlocks.saves_enabled=false
	var rng:=RandomNumberGenerator.new()
	rng.seed=4325
	var role=BattalionBattle.Role
	check(role.SHIELD==0 and role.RANGED==1 and role.MAGE==2 and role.CLERIC==3 and role.KNIGHT==4 and role.RETIRED_SLOT_5==5 and role.SKELETON==6 and role.GIANT_SKELETON==7 and role.TRAVELER==8,"numeric role ABI")
	var legacy:=BattalionBattle.new()
	legacy.setup(false)
	check(legacy.counts.y==61,"legacy roster total retained")
	var before:=legacy.squads.size()
	legacy._add_squad(1,role.RETIRED_SLOT_5,Vector2(100,100),Vector2.ZERO,1)
	check(legacy.squads.size()==before and not legacy.RECRUITED_ROLES.has(role.RETIRED_SLOT_5),"retired role cannot spawn or recruit")
	for squad in legacy.squads:check(squad.role!=role.RETIRED_SLOT_5,"legacy roster excludes retired role")
	legacy=null
	for team in [0,1]:
		var host:=IndependentBattleHost.new()
		check(not host.setup(PackedInt64Array([1]),PackedVector2Array([Vector2(250,300)]),PackedVector2Array([Vector2.RIGHT]),PackedFloat64Array([team,5,0,0,0,19,14,19,1,1]),Rect2(0,0,900,700),false,false,true,true),"native retired slot rejected")
		host.shutdown()
	for location in [LOC.FOREST_PATH,LOC.VILLAGE_ENTRANCE,LOC.VILLAGE_A,LOC.LORD_GATE,LOC.LORD_COURTYARD,LOC.LORD_HALL,LOC.LORD_DUEL]:
		a._development_maps._campaign_ai.select(5)
		a._development_maps._campaign_record.button_pressed=false
		a._start_development_map(location)
		a.set_process(false)
		a.set_physics_process(false)
		var count:=0
		for squad in a.battle.squads:
			check(squad.role!=role.RETIRED_SLOT_5,"normal map roster")
		if location==LOC.VILLAGE_ENTRANCE:
			check(a.village.archers.size()==2,"entrance archers count")
			for archer in a.village.archers:check(archer.field_role==role.RANGED,"entrance archer role unchanged")
		var field: Rect2=a.battle.field
		for sample in 30:
			var points:=PackedVector2Array()
			for i in (41 if sample%2==0 else 200):
				points.append(field.position+Vector2(rng.randf(),rng.randf())*field.size)
			var indexed=OCC.frame_points(points)
			if location==LOC.FOREST_PATH:
				for sprite in [a._forest_roots[1],a._chopping_tree,a._trade_cart,a._wake_grave,a._forest_roots[2],a._forest_roots[0]]:
					var depth: float=sprite.position.y
					check(a._forest_prop_target_alpha(sprite,points,depth)==a._forest_prop_target_alpha(sprite,indexed,depth),"forest shared alpha")
					count+=1
			else:
				for item in a.village.scenery:
					check(a.village.desired_prop_alpha(item,points)==a.village.desired_prop_alpha(item,indexed),"authored map shared alpha")
					count+=1
		rows.append({"location":location,"alpha_cases":count})
		print("SHARED_SCENERY_MAP ",location," cases=",count)
		await process_frame
	a.free()
	await process_frame
	var f:=FileAccess.open("user://engine6_shared_scenery_test.json",FileAccess.WRITE)
	if f!=null:
		f.store_string(JSON.stringify({"rows":rows,"checks":checks,"failures":failures},"  "))
		f.close()
	print("SHARED_SCENERY_TEST checks=",checks," failures=",failures)
	quit(int(failures>0))

extends SceneTree
const LOC:=DevelopmentMapMenu.Location
var a
var checks:=0
var failures:=0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool,label: String) -> void:
	checks+=1
	if not ok:
		failures+=1
		printerr("FAIL ",label)

func compare_people(v: VillageA,depths: Array[float],fraction: float) -> void:
	var slices:=v.people_draw_slices(fraction,depths)
	check(slices.size()==depths.size()+1,"slice count")
	var back: float=-INF
	for i in slices.size():
		var front: float=depths[i] if i<depths.size() else INF
		var expected: Array=[]
		for person in v.civilians:
			if person.body.hp<=0.0:
				continue
			var point: Vector2=person.body.previous.lerp(person.body.position,fraction)
			if ForestPath.in_depth_slice(point,back,front):
				expected.append([person,point])
		check(slices[i]==expected,"exact original per-depth order "+str(i)+" "+str(fraction))
		back=front

func run() -> void:
	a=load("res://battlefield/arena.tscn").instantiate()
	root.add_child(a)
	a.set_process(false)
	a.set_physics_process(false)
	a.unlocks.saves_enabled=false
	if a._development_maps==null:
		printerr("FAIL use --dev-maps")
		a.free()
		quit(2)
		return
	a._development_maps._campaign_ai.select(5)
	a._development_maps._campaign_record.button_pressed=false
	for loc in [LOC.VILLAGE_ENTRANCE,LOC.VILLAGE_A,LOC.LORD_GATE,LOC.LORD_COURTYARD,LOC.LORD_HALL,LOC.LORD_DUEL]:
		a._start_development_map(loc)
		a.set_process(false)
		a.set_physics_process(false)
		var v: VillageA=a.village
		var depths: Array[float]=[]
		for item in v.scenery:
			var depth: float=item[0].y
			if depths.is_empty() or depth>depths.back():
				depths.append(depth)
			var original:=v.scenery_footprint(item)
			var first:=v.render_footprint(item)
			var second:=v.render_footprint(item)
			check(first[0]==original and first==second,"cached authored geometry")
			var bounds: Rect2=first[1]
			for point in original:
				check(bounds.grow(.001).has_point(point),"conservative footprint bounds")
			if original.size()>=3:
				for point in [bounds.position-Vector2(92,0),bounds.end+Vector2(0,92),bounds.get_center(),bounds.position]:
					if not bounds.grow(91.0).has_point(point):
						check(FormationCover.footprint_distance(point,original)>90.0,"skip only beyond outline fade")
		for fraction in [0.0,0.5,1.0]:
			compare_people(v,depths,fraction)
		if not depths.is_empty() and not v.civilians.is_empty():
			var unit: BattalionBattle.Soldier=v.civilians[0].body
			var old_previous:=unit.previous
			var old_position:=unit.position
			var old_hp:=unit.hp
			unit.previous=Vector2(100,depths[0]-ForestPath.FOOT_OFFSET)
			unit.position=unit.previous
			compare_people(v,depths,.5)
			unit.hp=0.0
			compare_people(v,depths,.5)
			unit.previous=old_previous
			unit.position=old_position
			unit.hp=old_hp
		a._stop_engine6()
	a.free()
	await process_frame
	print("VILLAGE_RENDER_PARTITION checks=",checks," failures=",failures)
	quit(int(failures>0))

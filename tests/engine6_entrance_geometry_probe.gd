extends SceneTree
func _initialize() -> void:
	run.call_deferred()
func run() -> void:
	var a=load("res://battlefield/arena.tscn").instantiate()
	root.add_child(a)
	a.set_process(false)
	a.set_physics_process(false)
	a.unlocks.saves_enabled=false
	a._development_maps._campaign_ai.select(5)
	a._development_maps._campaign_record.button_pressed=false
	a._start_development_map(DevelopmentMapMenu.Location.VILLAGE_ENTRANCE)
	var cover: FormationCover=a.battle.cover
	var target:=Vector2(1121.8,604.6749)
	var start:=Vector2(780.1312,292.1526)
	var field: Rect2=a.battle.field.grow(-25)
	var checks:=0
	var failures:=0
	for clearance in [18.0,24.0]:
		var axis:=target.direction_to(start)
		var goals:=PackedVector2Array()
		for distance in [180.0,260.0,330.0,420.0,100.0,80.0,60.0]:
			for offset in [0.0,.35,-.35,.7,-.7,1.05,-1.05,1.57,-1.57,2.1,-2.1,PI]:
				var goal: Vector2=target+axis.rotated(offset)*distance
				if cover._valid_route_point(goal,field,clearance,Vector2.INF) and cover.clear_travel(goal,target,4.0):goals.append(goal)
		var path:=cover.route_to(start,goals,clearance,field)
		print("BOT_CLEARANCE ",clearance," start_adjustment=",cover.outside_ruins(start,start,clearance)-start," goals=",goals.size()," path=",path)
		checks+=1
		if clearance==18.0 and (path.is_empty() or not cover.outside_ruins(start,start,clearance).is_equal_approx(start)):failures+=1
		if clearance==24.0 and (not path.is_empty() or cover.outside_ruins(start,start,clearance).is_equal_approx(start)):failures+=1
	for i in cover.solid_footprints.size():
		var polygon: PackedVector2Array=cover.solid_footprints[i]
		var gap:=FormationCover.footprint_distance(target,polygon)
		if gap<80: print("TARGET_GEOMETRY ",i," gap=",gap," poly=",polygon)
	for d in [45.0,60.0,80.0,100.0,120.0,150.0,180.0,260.0,330.0]:
		var goals:=PackedVector2Array()
		var good:=0
		var routes:=0
		for k in 72:
			var point: Vector2=target+Vector2.from_angle(k*TAU/72.0)*d
			if not cover._valid_route_point(point,field,18.0,Vector2.INF):continue
			good+=1
			if not cover.clear_travel(point,target,4.0):continue
			goals.append(point)
			if not cover.route_to(start,PackedVector2Array([point]),18.0,field).is_empty():routes+=1
		print("VANTAGE distance=",d," valid=",good," line=",goals.size()," reachable=",routes," sample=",goals[0] if not goals.is_empty() else Vector2.INF)
	a.free()
	await process_frame
	print("ENTRANCE_GEOMETRY checks=",checks," failures=",failures)
	quit(int(failures>0))

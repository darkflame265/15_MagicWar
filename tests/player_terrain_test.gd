extends SceneTree

func _initialize() -> void:
	var sim := BulletSimulation.new()
	var bodies := PackedVector2Array([Vector2(30,300),Vector2(300,100)])
	var segments := PackedVector4Array([Vector4(150,0,150,200)])
	var bounds := Rect2(0,0,400,400)
	var ok := true
	for team_code in [-2,-1,1]:
		for owned in [true,false]:
			sim.clear()
			sim.spawn(Vector2(50,100),Vector2(300,0),0,2.0,2.0,0,0,false,0,owned)
			var result: PackedFloat32Array = sim.advance(1.0,bodies,segments,PackedVector4Array([Vector4(team_code,100,0,1)]),4.0,bounds,PackedVector4Array(),false,PackedFloat32Array([10,10]))
			ok = ok and (result[1]>0.0)==(team_code==-2 and owned)
	var barriers := BarrierSystem.new()
	var cover := FormationCover.new(barriers, true, false, false, true)
	cover.barriers = barriers
	cover.add_footprint(PackedVector2Array([Vector2(100,100),Vector2(200,100),Vector2(200,200),Vector2(100,200)]),true)
	ok = ok and barriers.walls[0].background_terrain
	var caster := Vector2(250,150)
	var origin := ArcaneVolley.safe_origin(Vector2(150,150),caster,bounds,cover)
	ok = ok and cover.outside_ruins(origin,caster,18.0).is_equal_approx(origin)
	ok = ok and origin != Vector2(150,150)
	# Wall-adjacent, corner and confined-space positions.
	var wall_caster := Vector2(214,150)
	var resolved := ArcaneVolley.safe_origin(Vector2(140,150),wall_caster,bounds,cover,140.0)
	ok = ok and resolved.is_finite() and resolved.distance_to(wall_caster) >= 63.99
	ok = ok and cover.clear_travel(wall_caster,resolved,0.5)
	ok = ok and cover.outside_ruins(resolved,wall_caster,30.0).is_equal_approx(resolved)
	var corner := Vector2(14,14)
	resolved = ArcaneVolley.safe_origin(Vector2(-50,-50),corner,bounds,null,140.0)
	ok = ok and resolved.is_finite() and resolved.distance_to(corner) >= 63.99
	ok = ok and bounds.grow(-30.0).has_point(resolved)
	var gate_system := BarrierSystem.new()
	var gate_cover := FormationCover.new(gate_system,true,false,false,true)
	gate_cover.ruins.append(gate_system.add_ruin(Vector2(200,0),Vector2(200,400)))
	resolved = ArcaneVolley.safe_origin(Vector2(120,150),wall_caster,bounds,gate_cover,140.0)
	ok = ok and resolved.is_finite() and resolved.x > 200.0
	ok = ok and not ArcaneVolley.safe_origin(Vector2(5,5),Vector2(15,15),Rect2(0,0,30,30),null).is_finite()
	print("PASS player terrain and portal fallback" if ok else "FAIL player terrain and portal fallback")
	quit(0 if ok else 1)

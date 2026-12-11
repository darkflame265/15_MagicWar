extends SceneTree
var checks:=0
var failures:=0
var rows: Array=[]
func _initialize() -> void:run.call_deferred()
func check(ok: bool,label: String) -> void:
	checks+=1
	if not ok:
		failures+=1
		if failures<10:printerr("FAIL ",label)

func run() -> void:
	if DisplayServer.get_name()!="headless":quit(2);return
	BarrierCastFx._cache_hexagons()
	var rng:=RandomNumberGenerator.new()
	rng.seed=9157
	for enhanced in [false,true]:
		for scenario in 120:
			var ripples: Array[Vector3]=[]
			for i in scenario%13:
				var age: float=[-0.1,0.0,0.099,0.1,0.14,0.18,0.22,0.5,0.999,1.0,1.1][(scenario+i)%11]
				if scenario==12:age=0.6
				var n:=Vector2.from_angle(rng.randf_range(-PI,PI))
				ripples.append(Vector3(n.x,n.y,100-age*PlayerShield.RIPPLE_LIFE))
			var center:=Vector2(rng.randf_range(-1000,1000),rng.randf_range(-1000,1000))
			var radius:=rng.randf_range(20,200)
			var ink:=Color(rng.randf(),rng.randf(),rng.randf())
			var ref: Array=BulletSimulation.trace_shield_impacts(ripples,center,radius,100,PlayerShield.RIPPLE_LIFE,ink,enhanced,BarrierCastFx._hexagon,BarrierCastFx._hex_edge,BarrierCastFx.SHIELD_RIPPLE_CELLS)
			var mesh: Array=BulletSimulation.trace_shield_impact_meshes(ripples,center,radius,100,PlayerShield.RIPPLE_LIFE,ink,enhanced,BarrierCastFx._hexagon,BarrierCastFx._hex_edge,BarrierCastFx.SHIELD_RIPPLE_CELLS)
			var expected: Array=[]
			var current:=Transform2D.IDENTITY
			var transforms:=0
			var cells:=0
			var arcs:=0
			for cmd in ref:
				match cmd[0]:
					"transform":
						current=cmd[1]
						if transforms==0:expected.append(["reset",Transform2D.IDENTITY])
						transforms+=1
					"polygon":
						expected.append(["fill",current,cmd[2]])
						cells+=1
					"polyline":
						expected.append(["rim",current,cmd[2]])
					"arc":
						expected.append(cmd)
						arcs+=1
			check(expected==mesh,"exact ordered mesh command parity "+str(scenario))
			check(mesh.size()==2*cells+arcs+int(transforms>0),"mesh submission count")
			check(current==Transform2D.IDENTITY,"reference reset")
			rows.append({"enhanced":enhanced,"scenario":scenario,"cells":cells,"arcs":arcs,"old_commands":ref.size(),"mesh_commands":mesh.size(),"old_transforms":transforms,"mesh_transforms":int(transforms>0)})
	check(rows.any(func(r):return r.cells==60),"dense 60 cell coverage")
	var file:=FileAccess.open("user://engine6_shield_mesh_commands.json",FileAccess.WRITE)
	if file==null:check(false,"evidence file")
	else:
		file.store_string(JSON.stringify({"checks":checks,"failures":failures,"rows":rows},"  "))
		file.close()
	print("SHIELD_MESH_COMMANDS checks=",checks," failures=",failures," cases=",rows.size())
	quit(int(failures>0))

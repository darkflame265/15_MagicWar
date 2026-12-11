extends SceneTree
var checks:=0
var failures:=0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool,label: String) -> void:
	checks+=1
	if not ok:
		failures+=1
		printerr("FAIL ",label)

func run() -> void:
	BarrierCastFx._cache_impact_geometry()
	check(BarrierCastFx._impact_hexagons.size()==5 and BarrierCastFx._impact_edges.size()==5,"five immutable cells")
	var max_error:=0.0
	for origin in [Vector2.ZERO,Vector2(500,300),Vector2(2400,1440),Vector2(-320,-800)]:
		for i in 24:
			var angle:=float(i)*TAU/24.0
			var shared:=Transform2D(angle,origin)
			for c in BarrierCastFx.SHIELD_RIPPLE_CELLS.size():
				var separate:=Transform2D(angle,origin+BarrierCastFx.SHIELD_RIPPLE_CELLS[c].rotated(angle))
				var poly: PackedVector2Array=BarrierCastFx._impact_hexagons[c]
				var edge: PackedVector2Array=BarrierCastFx._impact_edges[c]
				check(poly.size()==6 and edge.size()==7 and edge[0]==edge[-1],"closed cell outline")
				for j in poly.size():
					var error: float=(shared*poly[j]).distance_to(separate*BarrierCastFx._hexagon[j])
					max_error=maxf(max_error,error)
					check(error<=0.001,"transformed polygon within float tolerance")
					check(edge[j]==poly[j],"outline order unchanged")
	# Cache is immutable and bounded across repeated calls.
	var original:=BarrierCastFx._impact_hexagons.duplicate()
	BarrierCastFx._cache_impact_geometry()
	check(BarrierCastFx._impact_hexagons==original,"geometry reuse")
	check(not BarrierCastFx.use_shared_impact_transform,"candidate disabled by default")
	print("SHIELD_GEOMETRY checks=",checks," failures=",failures," max_error=",max_error)
	quit(int(failures>0))

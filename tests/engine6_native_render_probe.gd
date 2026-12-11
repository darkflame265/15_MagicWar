extends RefCounted
const Recorder=preload("res://systems/render_command_recorder.gd")
# Canonical polygon reference commands, not the enabled mesh submission count.
# Both native paths share the emitter; mesh submission has its own trace fixture.
static func capture(s: PlayerShield,center: Vector2,now: float) -> Dictionary:
	BarrierCastFx._cache_hexagons()
	var raw: Array=BulletSimulation.trace_shield_impacts(s._ripples,center,s.radius,now,PlayerShield.RIPPLE_LIFE,s.ink,s.enhanced,BarrierCastFx._hexagon,BarrierCastFx._hex_edge,BarrierCastFx.SHIELD_RIPPLE_CELLS)
	var sink:=Recorder.new()
	for cmd in raw:
		match cmd[0]:
			"transform":
				sink.transform=cmd[1]
				sink.ledger.add("render.transforms")
				if sink.transform==Transform2D.IDENTITY:sink.ledger.add("render.transform_resets")
			"polygon":sink.draw_colored_polygon(cmd[1],cmd[2])
			"polyline":sink.draw_polyline(cmd[1],cmd[2],cmd[3],cmd[4])
			"arc":sink.draw_arc(cmd[1],cmd[2],cmd[3],cmd[4],cmd[5],cmd[6],cmd[7],cmd[8])
			_:assert(false,"unrecognized native command")
	return {"raw":raw,"primitives":sink.primitives,"counts":sink.ledger.snapshot(),"reset":sink.transform==Transform2D.IDENTITY}

static func color_error(a: Color,b: Color) -> float:
	return maxf(maxf(absf(a.r-b.r),absf(a.g-b.g)),maxf(absf(a.b-b.b),absf(a.a-b.a)))

static func parity(a: Array,b: Array) -> Dictionary:
	var coord:=0.0
	var scalar:=0.0
	if a.size()!=b.size():return {"ok":false,"coordinate_error":0.0,"scalar_error":0.0}
	for i in a.size():
		var x: Array=a[i]
		var y: Array=b[i]
		if x[0]!=y[0] or x.size()!=y.size():return {"ok":false,"coordinate_error":coord,"scalar_error":scalar}
		if x[0]=="arc":
			if x[5]!=y[5] or x[8]!=y[8]:return {"ok":false,"coordinate_error":coord,"scalar_error":scalar}
			coord=maxf(coord,x[1].distance_to(y[1]))
			for j in [2,3,4,7]:scalar=maxf(scalar,absf(x[j]-y[j]))
			scalar=maxf(scalar,color_error(x[6],y[6]))
			var tx: Transform2D=x[9]
			var ty: Transform2D=y[9]
			coord=maxf(coord,tx.origin.distance_to(ty.origin))
			scalar=maxf(scalar,maxf(tx.x.distance_to(ty.x),tx.y.distance_to(ty.y)))
		else:
			if x[1].size()!=y[1].size():return {"ok":false,"coordinate_error":coord,"scalar_error":scalar}
			for j in x[1].size():coord=maxf(coord,x[1][j].distance_to(y[1][j]))
			scalar=maxf(scalar,color_error(x[2],y[2]))
			if x[0]=="polyline":
				if x[4]!=y[4]:return {"ok":false,"coordinate_error":coord,"scalar_error":scalar}
				scalar=maxf(scalar,absf(x[3]-y[3]))
				scalar=maxf(scalar,maxf(x[5].distance_to(y[5]),x[6].distance_to(y[6])))
	return {"ok":coord<=0.001 and scalar<=0.000002,"coordinate_error":coord,"scalar_error":scalar}

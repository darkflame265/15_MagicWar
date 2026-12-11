extends RefCounted
## Fixture-only duck-typed sink for logical drawing commands.
## No CanvasItem, RenderingServer, GPU, time, or geometry tessellation.
const Ledger=preload("res://systems/operation_ledger.gd")
const METRICS=["render.transforms","render.transform_resets","render.polygons","render.polygon_points","render.polylines","render.polyline_points","render.polyline_segments","render.arcs","render.arc_samples","render.aa_polylines","render.aa_arcs"]
var ledger:=Ledger.new()
var raw: Array=[]
var primitives: Array=[]
var transform:=Transform2D.IDENTITY

func _init() -> void:
	ledger.initialize(METRICS)

func draw_set_transform(position: Vector2, rotation: float=0.0, scale: Vector2=Vector2.ONE) -> void:
	transform=Transform2D(rotation,scale,0.0,position)
	ledger.add("render.transforms")
	if transform==Transform2D.IDENTITY:ledger.add("render.transform_resets")
	raw.append(["transform",position,rotation,scale])

func world_points(points: PackedVector2Array) -> PackedVector2Array:
	var result:=PackedVector2Array()
	result.resize(points.size())
	for i in points.size():result[i]=transform*points[i]
	return result

func draw_colored_polygon(points: PackedVector2Array, color: Color) -> void:
	ledger.add("render.polygons")
	ledger.add("render.polygon_points",points.size())
	raw.append(["polygon",points.duplicate(),color])
	primitives.append(["polygon",world_points(points),color])

func draw_polyline(points: PackedVector2Array,color: Color,width: float=-1.0,aa: bool=false) -> void:
	ledger.add("render.polylines")
	ledger.add("render.polyline_points",points.size())
	ledger.add("render.polyline_segments",maxi(0,points.size()-1))
	if aa:ledger.add("render.aa_polylines")
	raw.append(["polyline",points.duplicate(),color,width,aa])
	# Preserve transform basis, since width/AA semantics can depend on it.
	primitives.append(["polyline",world_points(points),color,width,aa,transform.x,transform.y])

func draw_arc(center: Vector2,radius: float,start: float,finish: float,count: int,color: Color,width: float=-1.0,aa: bool=false) -> void:
	ledger.add("render.arcs")
	ledger.add("render.arc_samples",count)
	if aa:ledger.add("render.aa_arcs")
	raw.append(["arc",center,radius,start,finish,count,color,width,aa])
	# No approximation of Godot arc tessellation: retain authored arguments.
	primitives.append(["arc",center,radius,start,finish,count,color,width,aa,transform])

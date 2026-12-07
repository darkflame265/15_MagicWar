extends RefCounted

var _meshes: Dictionary[Vector2i, ArrayMesh] = {}
var _pool: Array[MultiMesh] = []
var _cursor := 0
var _groups := {}
var _bounds: Array[Rect2] = []

func begin_frame() -> void:
	_cursor = 0
	_groups.clear()
	_bounds.clear()

func eligible(soldier: BattalionBattle.Soldier, clock: float, now: float) -> bool:
	return soldier.field_role == BattalionBattle.Role.SKELETON and soldier.skeleton != null and soldier.active and soldier.hp > 0.0 \
		and now-soldier.hit_at >= 0.12 and clock >= soldier.stun_until and not soldier.pursuit_assigned \
		and clock-soldier.cleric_heal_at >= 0.48 and not soldier.support.shielded(clock) \
		and clock >= soldier.support.absorb_flash_until and clock >= soldier.support.heal_until \
		and clock >= soldier.support.power_until and not soldier.support.aura_power \
		and clock >= soldier.slowed_until

func add(canvas: CanvasItem, soldier: BattalionBattle.Soldier, point: Vector2, clock: float) -> void:
	var frame := SkeletonPose.live_frame(soldier,point,clock,0.0)
	var pose: Transform2D = frame[0]
	var region: Rect2 = frame[1]
	var body := SkeletonPose.BODY
	var bounds := pose * body
	# Different texture cells can be grouped only when their visual bounds do not overlap.
	for previous in _bounds:
		if previous.intersects(bounds,true):
			flush(canvas)
			break
	_bounds.append(bounds)
	var key := Vector2i(region.position)
	if not _groups.has(key):
		_groups[key] = []
	var transform := pose * Transform2D(0.0,body.size,0.0,body.get_center())
	_groups[key].append(transform)

func _quad(key: Vector2i) -> ArrayMesh:
	if _meshes.has(key):
		return _meshes[key]
	var atlas_size := Vector2(SkeletonPose.ATLAS.get_size())
	var uv0 := (Vector2(key)+Vector2(0.5,0.5))/atlas_size
	var uv1 := (Vector2(key)+SkeletonPose.CELL-Vector2(0.5,0.5))/atlas_size
	var data := []
	data.resize(Mesh.ARRAY_MAX)
	data[Mesh.ARRAY_VERTEX] = PackedVector2Array([Vector2(-0.5,-0.5),Vector2(0.5,-0.5),Vector2(0.5,0.5),Vector2(-0.5,0.5)])
	data[Mesh.ARRAY_TEX_UV] = PackedVector2Array([uv0,Vector2(uv1.x,uv0.y),uv1,Vector2(uv0.x,uv1.y)])
	data[Mesh.ARRAY_INDEX] = PackedInt32Array([0,1,2,0,2,3])
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,data,[],{},Mesh.ARRAY_FLAG_USE_2D_VERTICES)
	_meshes[key] = mesh
	return mesh

func flush(canvas: CanvasItem) -> void:
	for key: Vector2i in _groups:
		var group: Array = _groups[key]
		if group.size() == 1:
			# Single instances do not benefit from MultiMesh allocation.
			canvas.draw_mesh(_quad(key),SkeletonPose.ATLAS,group[0])
			continue
		if _cursor == _pool.size():
			var created := MultiMesh.new()
			created.transform_format = MultiMesh.TRANSFORM_2D
			_pool.append(created)
		var mesh := _pool[_cursor]
		_cursor += 1
		mesh.mesh = _quad(key)
		if mesh.instance_count < group.size():
			mesh.instance_count = maxi(8,group.size())
		mesh.visible_instance_count = group.size()
		for i in group.size():
			mesh.set_instance_transform_2d(i,group[i])
		canvas.draw_multimesh(mesh,SkeletonPose.ATLAS)
	_groups.clear()
	_bounds.clear()

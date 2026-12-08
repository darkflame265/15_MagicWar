extends RefCounted

var _meshes := {}
var _pool: Array[MultiMesh] = []
var _atlas_pool: Array[MultiMesh] = []
var _atlas_cursor := 0
var _cursor := 0
var _groups := {}
var _bounds: Array[Rect2] = []
var _native := LegionSpriteBuffer.new()
var _axes := PackedVector4Array()
var _origins := PackedVector2Array()
var _colors := PackedColorArray()
var _regions := PackedVector4Array()
var _atlas_mesh: ArrayMesh
var use_atlas_shader := true
var use_ordered_triangles := false
var use_retained_instances := false
var use_shared_atlas := false
const SHARED_ATLAS := preload("res://ui/combat/troop_render_atlas.gd")
var _shared_texture: Texture2D
var _shared_regions: Dictionary[int, Rect2] = {}

func prepare_shared_atlas(enabled: bool) -> void:
	use_shared_atlas = false
	if not enabled:
		return
	if _shared_texture == null and ResourceLoader.exists(SHARED_ATLAS.PATH):
		var texture := ResourceLoader.load(SHARED_ATLAS.PATH) as Texture2D
		if texture != null and Vector2i(texture.get_size()) == SHARED_ATLAS.SIZE:
			_shared_texture = texture
	use_shared_atlas = _shared_texture != null

func _shared_region(atlas: Texture2D) -> Rect2:
	var id := atlas.get_instance_id()
	if not _shared_regions.has(id):
		var bounds: Rect2i = SHARED_ATLAS.REGIONS.get(atlas.resource_path,Rect2i())
		_shared_regions[id] = Rect2(bounds) if bounds.size == Vector2i(atlas.get_size()) else Rect2()
	return _shared_regions[id]
var _run_atlas: Texture2D
var _run_poses: Array[Transform2D] = []
var _run_bodies: Array[Rect2] = []
var _run_cells: Array[Rect2] = []
var _run_colors := PackedColorArray()
var _run_axes := PackedVector4Array()
var _run_origins := PackedVector2Array()
var _run_regions := PackedVector4Array()
var _run_motion := PackedVector4Array()
var _run_starts := PackedVector2Array()
var _run_interpolated := false
var _retained_slots: Array[MultiMesh] = []
var _retained_inputs: Array[Array] = []
var _retained_cursor := 0
var instance_uploads := 0
var instance_reuses := 0

const ATLAS_SHADER := preload("res://ui/combat/troop_atlas.gdshader")
var _material: ShaderMaterial
var _material_inset := false

func prepare_material(canvas: CanvasItem) -> void:
	if not use_atlas_shader:
		if canvas.material == _material:
			canvas.material = null
		return
	if _material == null:
		_material = ShaderMaterial.new()
		_material.shader = ATLAS_SHADER
	if _material_inset != use_retained_instances:
		_material_inset = use_retained_instances
		_material.set_shader_parameter("inset_raw_cells",_material_inset)
	if canvas.material == null:
		canvas.material = _material

func shader_active(canvas: CanvasItem) -> bool:
	return use_atlas_shader and _material != null and canvas.material == _material

func set_interpolation_fraction(fraction: float) -> void:
	if use_retained_instances and _material != null:
		_material.set_shader_parameter("troop_fraction", fraction)

func _instance_quad() -> ArrayMesh:
	if _atlas_mesh != null:
		return _atlas_mesh
	var data := []
	data.resize(Mesh.ARRAY_MAX)
	data[Mesh.ARRAY_VERTEX] = PackedVector2Array([Vector2(-0.5,-0.5),Vector2(0.5,-0.5),Vector2(0.5,0.5),Vector2(-0.5,0.5)])
	data[Mesh.ARRAY_TEX_UV] = PackedVector2Array([Vector2(8,0),Vector2(9,0),Vector2(9,1),Vector2(8,1)])
	data[Mesh.ARRAY_INDEX] = PackedInt32Array([0,1,2,0,2,3])
	_atlas_mesh = ArrayMesh.new()
	_atlas_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,data,[],{},Mesh.ARRAY_FLAG_USE_2D_VERTICES)
	return _atlas_mesh

var submitted := 0
var batches := 0

func begin_frame() -> void:
	_run_atlas = null
	_run_poses.clear()
	_run_bodies.clear()
	_run_cells.clear()
	_run_colors.clear()
	_run_axes.clear()
	_run_origins.clear()
	_run_regions.clear()
	_run_motion.clear()
	_run_starts.clear()
	_run_interpolated = false
	_cursor = 0
	_atlas_cursor = 0
	_retained_cursor = 0
	instance_uploads = 0
	instance_reuses = 0
	_groups.clear()
	_bounds.clear()
	submitted = 0
	batches = 0

func eligible(soldier: BattalionBattle.Soldier, clock: float, now: float) -> bool:
	return soldier.active and soldier.hp > 0.0 \
		and now-soldier.hit_at >= 0.12 and clock >= soldier.stun_until and not soldier.pursuit_assigned \
		and clock-soldier.cleric_heal_at >= 0.48 and not soldier.support.shielded(clock) \
		and clock >= soldier.support.absorb_flash_until and clock >= soldier.support.heal_until \
		and clock >= soldier.support.power_until and not soldier.support.aura_power \
		and clock >= soldier.slowed_until

func add_sprite(canvas: CanvasItem, atlas: Texture2D, body: Rect2, region: Rect2, pose: Transform2D, ink := Color.WHITE, ordered_overlap := false, tick_origin := Vector2.INF, travel := Vector2.ZERO) -> void:
	if use_ordered_triangles:
		if ink.r > 1.0 or ink.g > 1.0 or ink.b > 1.0:
			_flush_run(canvas)
			canvas.draw_set_transform_matrix(pose)
			canvas.draw_texture_rect_region(atlas,body,region,ink)
			canvas.draw_set_transform_matrix(Transform2D.IDENTITY)
			return
		if use_shared_atlas:
			var mapped := _shared_region(atlas)
			if mapped.has_area() and region.has_area() and Rect2(Vector2.ZERO,mapped.size).encloses(region):
				region.position += mapped.position
				atlas = _shared_texture
		var interpolate := use_retained_instances and atlas == _shared_texture and region.size == Vector2(128,128) and tick_origin.is_finite() and shader_active(canvas)
		if _run_atlas != null and (_run_atlas != atlas or _run_interpolated != interpolate):
			_flush_run(canvas)
		_run_atlas = atlas
		_run_interpolated = interpolate
		_run_poses.append(pose)
		_run_bodies.append(body)
		_run_cells.append(region)
		_run_colors.append(ink)
		var transform := pose * Transform2D(0.0,body.size,0.0,body.get_center())
		_run_axes.append(Vector4(transform.x.x,transform.x.y,transform.y.x,transform.y.y))
		_run_origins.append(transform.origin)
		_run_regions.append(Vector4(region.position.x,region.position.y,region.size.x,region.size.y))
		if interpolate:
			var local_travel := transform.affine_inverse().basis_xform(travel)
			_run_starts.append(tick_origin + pose.basis_xform(body.get_center()))
			_run_motion.append(Vector4(region.position.x,region.position.y,local_travel.x,local_travel.y))
		submitted += 1
		return
	var bounds := pose * body
	for previous in _bounds:
		if previous.intersects(bounds,true) and not ordered_overlap:
			flush(canvas)
			break
	_bounds.append(bounds)
	# Integer atlas coordinates are exact. Mesh UVs are selected on the GPU.
	var key := str(atlas.get_instance_id()) if shader_active(canvas) else str(atlas.get_instance_id())+":"+str(region)
	if not _groups.has(key):
		_groups[key] = [atlas,region,[],[],[],[],[]]
	var transform := pose * Transform2D(0.0,body.size,0.0,body.get_center())
	_groups[key][2].append(transform)
	_groups[key][3].append(ink)
	_groups[key][4].append(pose)
	_groups[key][5].append(body)
	_groups[key][6].append(region)
	submitted += 1

func _quad(key: String, atlas: Texture2D, region: Rect2) -> ArrayMesh:
	if _meshes.has(key):
		return _meshes[key]
	var atlas_size := Vector2(atlas.get_size())
	var uv0 := (region.position+Vector2(0.5,0.5))/atlas_size
	var uv1 := (region.end-Vector2(0.5,0.5))/atlas_size
	var data := []
	data.resize(Mesh.ARRAY_MAX)
	data[Mesh.ARRAY_VERTEX] = PackedVector2Array([Vector2(-0.5,-0.5),Vector2(0.5,-0.5),Vector2(0.5,0.5),Vector2(-0.5,0.5)])
	data[Mesh.ARRAY_TEX_UV] = PackedVector2Array([uv0,Vector2(uv1.x,uv0.y),uv1,Vector2(uv0.x,uv1.y)])
	data[Mesh.ARRAY_INDEX] = PackedInt32Array([0,1,2,0,2,3])
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,data,[],{},Mesh.ARRAY_FLAG_USE_2D_VERTICES)
	_meshes[key] = mesh
	return mesh

func _flush_run(canvas: CanvasItem) -> void:
	var n := _run_poses.size()
	if n == 0:
		return
	# Small runs are faster with normal Godot draw commands.
	if n < 4:
		for i in n:
			canvas.draw_set_transform_matrix(_run_poses[i])
			canvas.draw_texture_rect_region(_run_atlas,_run_bodies[i],_run_cells[i],_run_colors[i])
		canvas.draw_set_transform_matrix(Transform2D.IDENTITY)
	elif _run_interpolated:
		_draw_retained_run(canvas,n)
	else:
		var packed: Dictionary = _native.pack_triangles(_run_axes,_run_origins,_run_colors,_run_regions,Vector2(_run_atlas.get_size()))
		canvas.draw_set_transform_matrix(Transform2D.IDENTITY)
		if not packed.is_empty():
			RenderingServer.canvas_item_add_triangle_array(canvas.get_canvas_item(),packed["indices"],packed["points"],packed["colors"],packed["uvs"],PackedInt32Array(),PackedFloat32Array(),_run_atlas.get_rid())
			batches += 1
		else:
			for i in n:
				canvas.draw_set_transform_matrix(_run_poses[i])
				canvas.draw_texture_rect_region(_run_atlas,_run_bodies[i],_run_cells[i],_run_colors[i])
			canvas.draw_set_transform_matrix(Transform2D.IDENTITY)
	_run_atlas = null
	_run_poses.clear()
	_run_bodies.clear()
	_run_cells.clear()
	_run_colors.clear()
	_run_axes.clear()
	_run_origins.clear()
	_run_regions.clear()
	_run_motion.clear()
	_run_starts.clear()
	_run_interpolated = false

func _draw_retained_run(canvas: CanvasItem, count: int) -> void:
	var slot := _retained_cursor
	_retained_cursor += 1
	if slot == _retained_slots.size():
		var created := MultiMesh.new()
		created.transform_format = MultiMesh.TRANSFORM_2D
		created.use_colors = true
		created.use_custom_data = true
		created.mesh = _instance_quad()
		_retained_slots.append(created)
		_retained_inputs.append([])
	var mesh := _retained_slots[slot]
	if mesh.instance_count < count:
		mesh.instance_count = maxi(8,maxi(count,mesh.instance_count * 2))
		_retained_inputs[slot] = []
	var inputs := [_run_axes,_run_starts,_run_colors,_run_motion]
	if _retained_inputs[slot] != inputs:
		mesh.buffer = _native.pack_atlas(_run_axes,_run_starts,_run_colors,_run_motion,mesh.instance_count)
		_retained_inputs[slot] = inputs
		instance_uploads += 1
	else:
		instance_reuses += 1
	mesh.visible_instance_count = count
	canvas.draw_set_transform_matrix(Transform2D.IDENTITY)
	canvas.draw_multimesh(mesh,_run_atlas)
	batches += 1

func flush(canvas: CanvasItem) -> void:
	if use_ordered_triangles:
		_flush_run(canvas)
		return
	for key: String in _groups:
		var entry: Array = _groups[key]
		var atlas: Texture2D = entry[0]
		var region: Rect2 = entry[1]
		var group: Array = entry[2]
		if group.size() == 1:
			canvas.draw_set_transform_matrix(entry[4][0])
			canvas.draw_texture_rect_region(atlas,entry[5][0],region,entry[3][0])
			canvas.draw_set_transform_matrix(Transform2D.IDENTITY)
			continue
		var custom := shader_active(canvas)
		var pool := _atlas_pool if custom else _pool
		var cursor := _atlas_cursor if custom else _cursor
		if cursor == pool.size():
			var created := MultiMesh.new()
			created.transform_format = MultiMesh.TRANSFORM_2D
			created.use_colors = true
			created.use_custom_data = custom
			pool.append(created)
		var mesh := pool[cursor]
		if custom:
			_atlas_cursor += 1
			mesh.mesh = _instance_quad()
		else:
			_cursor += 1
			mesh.mesh = _quad(key,atlas,region)
		if mesh.instance_count < group.size():
			mesh.instance_count = maxi(8,maxi(group.size(),mesh.instance_count*2))
		_axes.resize(group.size())
		_origins.resize(group.size())
		_colors.resize(group.size())
		_regions.resize(group.size())
		for i in group.size():
			var transform: Transform2D = group[i]
			_axes[i] = Vector4(transform.x.x,transform.x.y,transform.y.x,transform.y.y)
			_origins[i] = transform.origin
			_colors[i] = entry[3][i]
			var cell: Rect2 = entry[6][i]
			_regions[i] = Vector4(cell.position.x+0.5,cell.position.y+0.5,cell.size.x-1.0,cell.size.y-1.0)
		if custom:
			mesh.buffer = _native.pack_atlas(_axes,_origins,_colors,_regions,mesh.instance_count)
		else:
			mesh.buffer = _native.pack_live(_axes,_origins,_colors,mesh.instance_count)
		mesh.visible_instance_count = group.size()
		canvas.draw_multimesh(mesh,atlas)
		batches += 1
	_groups.clear()
	_bounds.clear()

extends Node2D
## Pooled warning instances; one mesh per ring, static transforms uploaded only on a new ring.
const WARNING_SHADER = preload("res://battlefield/encounters/convergence_warning.gdshader")
const QUAD_SIZE := Vector2(42.0,18.0)
const TIP_OFFSET := 12.0
const INITIAL_RING_SLOTS := 2
static var _mask: Texture2D
var _slots: Array[MultiMeshInstance2D] = []
var _serials: Array[int] = []
var _owner_id := 0

static func marker_transform(center: Vector2, axis: Vector2, radius: float) -> Transform2D:
	return Transform2D(axis.angle(), center+axis*(radius-TIP_OFFSET))

static func _make_mask() -> Texture2D:
	var image := Image.create_empty(84,36,false,Image.FORMAT_RGBA8)
	for y in image.get_height():
		for x in image.get_width():
			var point := (Vector2(x+0.5,y+0.5)/Vector2(84,36)-Vector2(0.5,0.5))*QUAD_SIZE
			var distance := point.distance_to(Vector2(TIP_OFFSET,0.0))
			var outer := clampf(7.5-distance,0.0,1.0)
			var core := clampf(3.5-distance,0.0,1.0)
			var line_distance := point.distance_to(Vector2(clampf(point.x,-20.0,-1.0),0.0))
			var line := clampf(1.25-line_distance,0.0,1.0)
			image.set_pixel(x,y,Color(outer,core,line,1.0))
	return ImageTexture.create_from_image(image)

func _new_slot() -> void:
	if _mask == null:
		_mask = _make_mask()
	var instance := MultiMeshInstance2D.new()
	instance.name = "RingWarning%d" % _slots.size()
	instance.texture = _mask
	instance.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	instance.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var material := ShaderMaterial.new()
	material.shader = WARNING_SHADER
	instance.material = material
	var mesh := MultiMesh.new()
	mesh.transform_format = MultiMesh.TRANSFORM_2D
	var quad := QuadMesh.new()
	quad.size = QUAD_SIZE
	mesh.mesh = quad
	mesh.instance_count = 256
	mesh.visible_instance_count = 0
	instance.multimesh = mesh
	instance.visible = false
	add_child(instance)
	_slots.append(instance)
	_serials.append(-1)

func prepare() -> void:
	while _slots.size() < INITIAL_RING_SLOTS:
		_new_slot()

func sync(owner_id: int, rings: Array[Dictionary], now: float, awakened := false) -> void:
	if owner_id != _owner_id:
		prepare()
		_owner_id = owner_id
		for i in _serials.size():
			_serials[i] = -1
	# Match existing slots by serial before taking an unused slot, so removing one
	# ring does not force the surviving ring's static transforms to be uploaded again.
	var used: Array[int] = []
	for ring in rings:
		var serial := int(ring.serial)
		var index := _serials.find(serial)
		if index < 0:
			for i in _serials.size():
				if i not in used and not _contains_serial(rings,_serials[i]):
					index = i
					break
			if index < 0:
				_new_slot()
				index = _slots.size()-1
			_upload(index,ring)
			_serials[index] = serial
		used.append(index)
		var instance := _slots[index]
		instance.visible = now>=float(ring.start) and now<float(ring.fire)
		if instance.visible:
			var progress := clampf((now-float(ring.start))/maxf(float(ring.fire)-float(ring.start),0.001),0.0,1.0)
			var material := instance.material as ShaderMaterial
			material.set_shader_parameter("progress",progress)
			material.set_shader_parameter("awakened",awakened)
	for i in _slots.size():
		if i not in used:
			_slots[i].visible = false
			_serials[i] = -1

static func _contains_serial(rings: Array[Dictionary], serial: int) -> bool:
	for ring in rings:
		if int(ring.serial)==serial:
			return true
	return false

func _upload(index: int, ring: Dictionary) -> void:
	var mesh := _slots[index].multimesh
	var axes: PackedVector2Array = ring.axes
	var center: Vector2 = ring.center
	var radius := float(ring.radius)
	if axes.size()>mesh.instance_count:
		mesh.instance_count = maxi(axes.size(),mesh.instance_count*2)
	for i in axes.size():
		mesh.set_instance_transform_2d(i,marker_transform(center,axes[i],radius))
	var extent := radius+QUAD_SIZE.x
	mesh.custom_aabb = AABB(Vector3(center.x-extent,center.y-extent,-1.0),Vector3(extent*2.0,extent*2.0,2.0))
	mesh.visible_instance_count = axes.size()

func clear() -> void:
	_owner_id = 0
	for i in _slots.size():
		_slots[i].visible = false
		_serials[i] = -1

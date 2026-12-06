extends Node2D
const SHADER = preload("res://battlefield/encounters/blade_warning.gdshader")
const READY_ART = preload("res://art/units/bosses/effects/blade_ready.webp")
const RELEASE_ART = preload("res://art/units/bosses/effects/blade_release.webp")
const CAPACITY := 64
const READY_SIZE := Vector2(53.0,53.0)
const LINE_LENGTH := 122.0
const LINE_OFFSET := 28.0
var _ready_mesh: MultiMeshInstance2D
var _line_mesh: MultiMeshInstance2D
var _release_mesh: MultiMeshInstance2D

func _ready() -> void:
	_line_mesh = _batch("BladeAimLines",null,Vector2(LINE_LENGTH,3.0),1)
	_ready_mesh = _batch("SummonedBlades",READY_ART,READY_SIZE,0)
	_release_mesh = _batch("BladeReleaseFX",RELEASE_ART,Vector2(86,70),2)
	clear()

func _batch(label: String, texture: Texture2D, dimensions: Vector2, mode: int) -> MultiMeshInstance2D:
	var instance := MultiMeshInstance2D.new()
	instance.name = label
	instance.texture = texture
	instance.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	instance.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var material := ShaderMaterial.new()
	material.shader = SHADER
	material.set_shader_parameter("mode",mode)
	instance.material = material
	var mesh := MultiMesh.new()
	mesh.transform_format = MultiMesh.TRANSFORM_2D
	mesh.use_custom_data = true
	var quad := QuadMesh.new()
	quad.size = dimensions
	mesh.mesh = quad
	mesh.instance_count = CAPACITY
	mesh.visible_instance_count = 0
	mesh.custom_aabb = AABB(Vector3(-300,-300,-1),Vector3(4000,3200,2))
	instance.multimesh = mesh
	add_child(instance)
	return instance

func sync(queue: Array[Dictionary], releases: Array[Dictionary], now: float, awakened: bool) -> void:
	if queue.is_empty() and releases.is_empty():
		clear()
		return
	var count := mini(queue.size(),CAPACITY)
	for i in count:
		var blade: Dictionary = queue[i]
		var origin: Vector2 = blade.origin
		var direction: Vector2 = blade.direction
		var locked: float = 1.0 if blade.locked else 0.0
		var appear := clampf((now-float(blade.start))/0.08,0.0,1.0)
		var rotation := direction.angle()
		_ready_mesh.multimesh.set_instance_transform_2d(i,Transform2D(rotation,origin))
		_ready_mesh.multimesh.set_instance_custom_data(i,Color(locked,appear,0,1))
		_line_mesh.multimesh.set_instance_transform_2d(i,Transform2D(rotation,origin+direction*(LINE_OFFSET+LINE_LENGTH*0.5)))
		_line_mesh.multimesh.set_instance_custom_data(i,Color(locked,appear,0,1))
	_ready_mesh.multimesh.visible_instance_count = count
	_line_mesh.multimesh.visible_instance_count = count
	var release_count := mini(releases.size(),CAPACITY)
	for i in release_count:
		var effect: Dictionary = releases[i]
		var direction: Vector2 = effect.direction
		var origin: Vector2 = effect.origin
		var opacity := clampf(1.0-(now-float(effect.start))/0.22,0.0,1.0)
		_release_mesh.multimesh.set_instance_transform_2d(i,Transform2D(direction.angle(),origin))
		_release_mesh.multimesh.set_instance_custom_data(i,Color(0,opacity,0,1))
	_release_mesh.multimesh.visible_instance_count = release_count
	for instance in [_ready_mesh,_line_mesh,_release_mesh]:
		var material := instance.material as ShaderMaterial
		material.set_shader_parameter("awakened",awakened)

func clear() -> void:
	if _ready_mesh==null:
		return
	_ready_mesh.multimesh.visible_instance_count = 0
	_line_mesh.multimesh.visible_instance_count = 0
	_release_mesh.multimesh.visible_instance_count = 0

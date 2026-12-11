extends Node2D
const AuraShader := preload("res://battlefield/encounters/lord_awakening_aura.gdshader")
const VignetteShader := preload("res://battlefield/encounters/lord_awakening_vignette.gdshader")
const EmberShader := preload("res://battlefield/encounters/lord_awakening_embers.gdshader")
const EMBER_COUNT := 32
const Sound = preload("res://battlefield/encounters/lord_mage_audio.gd")
const Mage = preload("res://battlefield/encounters/lord_mage.gd")
const FX = preload("res://battlefield/encounters/lord_mage_awaken_fx.gd")
var _ground: Sprite2D
var _aura: Sprite2D
var _embers: MultiMeshInstance2D
var _ember_field := Rect2()
var _vignette: ColorRect
var _audio: Sound
var _owner_id := 0
var reuse_uniforms:=true
var _vignette_key: Array=[]
var _uniform_key: Array=[]
var uniform_updates:=0
var vignette_updates:=0

func _ready() -> void:
	var image := Image.create_empty(1,1,false,Image.FORMAT_RGBA8)
	image.fill(Color.WHITE)
	var texture := ImageTexture.create_from_image(image)
	_ground = _make_sprite("AwakeningGround",texture,Vector2(640,640),0.0)
	_aura = _make_sprite("AwakeningAura",texture,Vector2(280,340),1.0)
	_embers = MultiMeshInstance2D.new()
	_embers.name = "ArenaEmbers"
	_embers.z_index = -1
	var mesh := MultiMesh.new()
	mesh.transform_format = MultiMesh.TRANSFORM_2D
	mesh.use_custom_data = true
	var quad := QuadMesh.new()
	quad.size = Vector2(7,9)
	mesh.mesh = quad
	mesh.instance_count = EMBER_COUNT
	_embers.multimesh = mesh
	_embers.texture = texture
	var ember_material := ShaderMaterial.new()
	ember_material.shader = EmberShader
	_embers.material = ember_material
	add_child(_embers)
	var screen := CanvasLayer.new()
	screen.layer = 1
	add_child(screen)
	_vignette = ColorRect.new()
	_vignette.name = "AwakeningVignette"
	_vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vignette.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var material := ShaderMaterial.new()
	material.shader = VignetteShader
	_vignette.material = material
	screen.add_child(_vignette)
	_vignette.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_audio = Sound.new()
	add_child(_audio)
	clear()

func _make_sprite(label: String, texture: Texture2D, dimensions: Vector2, mode: float) -> Sprite2D:
	var sprite := Sprite2D.new()
	sprite.name = label
	sprite.texture = texture
	sprite.scale = dimensions
	sprite.z_index = -1
	var material := ShaderMaterial.new()
	material.shader = AuraShader
	material.set_shader_parameter("layer_mode",mode)
	sprite.material = material
	add_child(sprite)
	return sprite

func _place_embers(field: Rect2) -> void:
	if _ember_field==field:
		return
	_ember_field = field
	var rng := RandomNumberGenerator.new()
	rng.seed = 6056
	for i in EMBER_COUNT:
		var pos := field.position+Vector2(rng.randf_range(0.03,0.97),rng.randf_range(0.18,0.92))*field.size
		_embers.multimesh.set_instance_transform_2d(i,Transform2D(0.0,pos))
		_embers.multimesh.set_instance_custom_data(i,Color(rng.randf(),rng.randf(),rng.randf(),1.0))
	var box := field.grow(120.0)
	_embers.multimesh.custom_aabb = AABB(Vector3(box.position.x,box.position.y,-1.0),Vector3(box.size.x,box.size.y,2.0))

func sync(boss: Mage, point: Vector2, now: float, delta: float) -> void:
	if boss == null or not boss.active or boss.hp<=0.0:
		clear()
		return
	var owner := boss.get_instance_id()
	if owner!=_owner_id:
		clear()
		_owner_id = owner
	var age: float = now-float(boss.awaken_at) if boss.awaken_at>-INF else -1.0
	var strength := FX.phase_strength(boss.phase,boss.awakening,age)
	_ground.visible = strength>0.0
	_aura.visible = strength>0.0
	_vignette.visible = strength>0.0
	_embers.visible = strength>0.0 and boss.arena_field.has_area()
	_ground.position = point
	_aura.position = point-Vector2(0,65)
	var cast: float = boss.cast_progress(now) if boss.aiming else (0.8 if boss.wave>0 else 0.0)
	var key: Array=[now,age,strength,cast,boss.arena_field]
	if not reuse_uniforms or key!=_uniform_key:
		_uniform_key=key
		uniform_updates+=1
		if _embers.visible:
			_place_embers(boss.arena_field)
			var ember_material := _embers.material as ShaderMaterial
			ember_material.set_shader_parameter("clock",now)
			ember_material.set_shader_parameter("strength",strength)
		for sprite in [_ground,_aura]:
			if sprite.visible:
				var mat := sprite.material as ShaderMaterial
				mat.set_shader_parameter("clock",now)
				mat.set_shader_parameter("age",age)
				mat.set_shader_parameter("power",strength)
				mat.set_shader_parameter("casting",cast)
		if _vignette.visible:
			var screen_material := _vignette.material as ShaderMaterial
			var pulse:=FX.flash_strength(age)
			var screen_key: Array=[strength,pulse]
			if not reuse_uniforms or screen_key!=_vignette_key:
				_vignette_key=screen_key
				vignette_updates+=1
				screen_material.set_shader_parameter("strength",strength)
				screen_material.set_shader_parameter("pulse",pulse)
	_audio.sync(owner,boss.phase,boss.awakening,age,delta)

func clear() -> void:
	var was_active := _owner_id!=0
	_owner_id = 0
	_uniform_key.clear()
	_vignette_key.clear()
	if _ground != null and (was_active or _ground.visible or _vignette.visible):
		_ground.hide()
		_aura.hide()
		_embers.hide()
		_vignette.hide()
		_audio.clear()

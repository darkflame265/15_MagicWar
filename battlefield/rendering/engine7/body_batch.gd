extends MultiMeshInstance2D
## Experimental resident renderer. No _process, no per-frame roster walk.
## One texture upload per accepted physics tick; one scalar per frame.
const Packet=preload("res://battlefield/rendering/engine7/state_packet.gd")
const BODY_SHADER=preload("res://battlefield/rendering/engine7/body.gdshader")
var _packet: Packet
var _tick := -1
var _state_texture: ImageTexture
var _shader_material: ShaderMaterial
var _count := 0
var upload_count := 0
var upload_bytes := 0
var fraction_updates := 0

# Only an isolated diagnostic may create this node. Refuse headless and
# unsupported packets; never hide or replace the production renderer.
func configure(packet: Packet, field: Rect2, atlas: Texture2D) -> bool:
	if DisplayServer.get_name()=="headless" or RenderingServer.get_current_rendering_method()!="gl_compatibility" or not packet.plain_shields_supported() or not field.has_area() or not field.is_finite() or atlas==null or _shader_material!=null:
		return false
	_packet=packet
	_count=packet.ids.size()
	# Fixed quad and identity instance transforms; positions fetched by ID.
	var quad:=QuadMesh.new()
	quad.size=Vector2(54,54)
	var mesh:=MultiMesh.new()
	mesh.transform_format=MultiMesh.TRANSFORM_2D
	mesh.mesh=quad
	mesh.instance_count=_count
	for i in _count:
		mesh.set_instance_transform_2d(i,Transform2D.IDENTITY)
	var bounds:=field.grow(160.0)
	mesh.custom_aabb=AABB(Vector3(bounds.position.x,bounds.position.y,-1),Vector3(bounds.size.x,bounds.size.y,2))
	multimesh=mesh
	texture=atlas
	_shader_material=ShaderMaterial.new()
	_shader_material.shader=BODY_SHADER
	material=_shader_material
	visible=false
	if not publish_tick():
		return false
	visible=true
	return true

func publish_tick() -> bool:
	if _packet==null or _shader_material==null:
		return false
	if _packet.tick==_tick:
		return true
	if _packet.tick<_tick or _packet.ids.size()!=_count or not _packet.plain_shields_supported():
		visible=false
		return false
	var payload:=_packet.bytes()
	if payload.size()!=_count*Packet.ROW_BYTES:
		visible=false
		return false
	var image:=Image.create_from_data(Packet.ROW_TEXELS,_count,false,Image.FORMAT_RGBAF,payload)
	if image==null or image.is_empty():
		visible=false
		return false
	if _state_texture==null:
		_state_texture=ImageTexture.create_from_image(image)
		if _state_texture==null:
			visible=false
			return false
		_shader_material.set_shader_parameter("state_rows",_state_texture)
	else:
		_state_texture.update(image)
	_shader_material.set_shader_parameter("tick_clock",_packet.clock)
	_tick=_packet.tick
	upload_count+=1
	upload_bytes+=payload.size()
	return true

func present_fraction(fraction: float) -> bool:
	if _shader_material==null or not is_finite(fraction) or _tick<0 or _packet.tick!=_tick or not visible:
		return false
	_shader_material.set_shader_parameter("fraction",clampf(fraction,0.0,1.0))
	fraction_updates+=1
	return true

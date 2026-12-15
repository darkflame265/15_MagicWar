extends MultiMeshInstance2D
## Experimental resident renderer. No _process, no per-frame roster walk.
## One texture upload per accepted physics tick; one scalar per frame.
const Packet=preload("res://battlefield/rendering/engine7/state_packet.gd")
const DRAW_TEXELS:=4
const DRAW_BYTES:=DRAW_TEXELS*16
const BODY_SHADER=preload("res://battlefield/rendering/engine7/body.gdshader")
var _packet: Packet
var _tick := -1
var _state_texture: ImageTexture
var _shader_material: ShaderMaterial
var _count := 0
var _upload_valid := false
var _depth_order := false
var upload_count := 0
var upload_bytes := 0
var fraction_updates := 0

# Only an isolated diagnostic may create this node. Refuse headless and
# unsupported packets; never hide or replace the production renderer.
# Engine 6 has two distinct approved orders: batched roster order and
# individual RID foot-depth order. Choose explicitly per reference route.
func configure(packet: Packet, field: Rect2, atlas: Texture2D, depth_order := false) -> bool:
	if DisplayServer.get_name()=="headless" or RenderingServer.get_current_rendering_method()!="gl_compatibility" or not packet.plain_shields_supported() or not field.has_area() or not field.is_finite() or atlas==null or _shader_material!=null:
		return false
	_packet=packet
	_depth_order=depth_order
	_count=packet.ids.size()
	# Fixed quad and identity instance transforms; positions fetched by ID.
	var quad:=ArrayMesh.new()
	var arrays:=[]
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX]=PackedVector2Array([Vector2(-27,-27),Vector2(27,-27),Vector2(27,27),Vector2(-27,27)])
	arrays[Mesh.ARRAY_TEX_UV]=PackedVector2Array([Vector2(0,0),Vector2(1,0),Vector2(1,1),Vector2(0,1)])
	arrays[Mesh.ARRAY_INDEX]=PackedInt32Array([0,1,2,0,2,3])
	quad.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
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
	if _packet.source_schema==Packet.NATIVE_SCHEMA and not _packet.native_valid:
		_upload_valid=false
		visible=false
		return false
	if _packet.tick==_tick:
		return _upload_valid
	_upload_valid=false
	if _packet.tick<_tick or _packet.ids.size()!=_count or not _packet.plain_shields_supported():
		visible=false
		return false
	var ordered:=_packet.rows
	if _depth_order:
		ordered=depth_sorted_rows(_packet.rows)
	var payload:=prepare_body_rows(ordered,_packet.clock,texture.get_size(),_depth_order).to_byte_array()
	if payload.size()!=_count*DRAW_BYTES:
		visible=false
		return false
	var image:=Image.create_from_data(DRAW_TEXELS,_count,false,Image.FORMAT_RGBAF,payload)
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
	_upload_valid=true
	upload_count+=1
	upload_bytes+=payload.size()
	return true

func present_fraction(fraction: float) -> bool:
	if _packet!=null and (_packet.tick!=_tick or (_packet.source_schema==Packet.NATIVE_SCHEMA and not _packet.native_valid)):
		_upload_valid=false
		visible=false
		return false
	if _shader_material==null or not is_finite(fraction) or _tick<0 or _packet.tick!=_tick or not visible or not _upload_valid:
		return false
	_shader_material.set_shader_parameter("fraction",clampf(fraction,0.0,1.0))
	fraction_updates+=1
	return true

# Conservative tick-only order for the plain shield diagnostic. Native RID
# key is int(clamp(interpolated_y+12,-30000,30000))*32768+slot.
# No claim of general crossing support: if a fixed order cannot be
# certified for the entire interpolation interval, reject this tick.
# The original packet remains in authoritative roster order.
static func depth_sorted_rows(source: PackedFloat32Array) -> PackedFloat32Array:
	if source.is_empty() or source.size()%Packet.ROW_FLOATS!=0 or source.size()>Packet.MAX_ROWS*Packet.ROW_FLOATS:
		return PackedFloat32Array()
	var count:=int(source.size()/Packet.ROW_FLOATS)
	var starts:=PackedInt64Array()
	var lows:=PackedInt64Array()
	var highs:=PackedInt64Array()
	var order:Array[int]=[]
	for i in count:
		var y0:=source[i*Packet.ROW_FLOATS+1]
		var y1:=source[i*Packet.ROW_FLOATS+3]
		if not is_finite(y0) or not is_finite(y1) or absf(y0)>30000.0 or absf(y1)>30000.0:
			return PackedFloat32Array()
		var first:=int(clampf(Vector2(0,y0+12.0).y,-30000.0,30000.0))
		# Account conservatively for float32 interpolation rounding.
		var margin:=0.02 if y0!=y1 else 0.0
		var lo:=first if margin==0.0 else int(clampf(minf(y0,y1)+12.0-margin,-30000.0,30000.0))
		var hi:=first if margin==0.0 else int(clampf(maxf(y0,y1)+12.0+margin,-30000.0,30000.0))
		starts.append(first*32768+i)
		lows.append(lo*32768+i)
		highs.append(hi*32768+i)
		order.append(i)
	order.sort_custom(func(a: int,b: int)->bool:return starts[a]<starts[b])
	for i in range(1,count):
		var a:=order[i-1]
		var b:=order[i]
		if highs[a]>lows[b]:
			# Exactly identical trajectories always have the same native
			# interpolated depth; stable roster slot breaks their tie.
			if a>b or source[a*Packet.ROW_FLOATS+1]!=source[b*Packet.ROW_FLOATS+1] or source[a*Packet.ROW_FLOATS+3]!=source[b*Packet.ROW_FLOATS+3]:
				return PackedFloat32Array()
	var result:=PackedFloat32Array()
	result.resize(source.size())
	for i in count:
		var offset:=order[i]*Packet.ROW_FLOATS
		for j in Packet.ROW_FLOATS:
			result[i*Packet.ROW_FLOATS+j]=source[offset+j]
	return result

# Experimental tick-only semantic pose preparation; move to the native
# authoritative kernel after exact parity is established.
static func prepare_body_rows(source: PackedFloat32Array, clock:float, atlas_size:Vector2, individual:bool)->PackedFloat32Array:
	var out:=PackedFloat32Array()
	var n:=int(source.size()/Packet.ROW_FLOATS)
	out.resize(n*16)
	for i in n:
		var k:=i*16
		var o:=i*16
		for j in 4:
			out[o+j]=source[k+j]
		var front:=Vector2(source[k+6],source[k+7])
		var velocity:=Vector2(source[k+4],source[k+5])
		var moving:bool=(int(source[k+10]) & 4)==0 and velocity.length_squared()>256.0
		var phase:=sin(clock*18.0+source[k+13]*1.7+source[k+14])
		if velocity.dot(front)<0.0:
			phase=-phase
		var row:=int(source[k+12])*4
		if moving:
			row+=1 if phase>.35 else (2 if phase<-.35 else 0)
		var stride:=absf(phase)*1.1 if moving else 0.0
		var angle:=front.angle()
		var sector:=posmod(int(round(angle*4.0/PI)),8)
		var diff:=fmod(angle-sector*PI/4.0,TAU)
		if diff>PI:diff-=TAU
		elif diff<-PI:diff+=TAU
		var mirror:float=-1.0 if sector>=3 and sector<=5 else 1.0
		var basis:=Transform2D(diff*.4,Vector2(mirror,1),0.0,Vector2.ZERO)
		var columns:=[2,1,0,1,2,3,4,3]
		var inset:=Vector2.ZERO if individual else Vector2(.5,.5)
		var pos:=Vector2(columns[sector]*128,row*128)
		var lo:=(pos+inset)/atlas_size
		var hi:=(pos+Vector2(128,128)-inset)/atlas_size
		out[o+4]=basis.x.x
		out[o+5]=basis.x.y
		out[o+6]=basis.y.x
		out[o+7]=basis.y.y
		out[o+8]=lo.x
		out[o+9]=lo.y
		out[o+10]=hi.x
		out[o+11]=hi.y
		out[o+12]=stride
	return out

extends Node2D
## Experimental native prepared-body renderer. Two resident layers, twelve
## original atlases. No per-render-frame row traversal, texture upload or
## CPU pose calculation. Do not wire to the production campaign yet.
const SHADER=preload("res://battlefield/rendering/engine7/mixed_body.gdshader")
const STRIDE:=28
const TEXELS:=7
const MAX_ROWS:=5000
const ORDER_WIDTH:=256
const MAX_ORDER_TEXELS:=136072
var _host: IndependentBattleHost
var _atlas_sizes:=PackedVector2Array()
var _atlases:Array[Texture2D]=[]
var _individual:=false
var _field:=Rect2()
var _epoch:=-1
var _tick:=-1
var _capacity:=0
var _valid:=false
var _view_valid:Array[bool]=[false,false]
var _last_view:Array[Rect2]=[Rect2(),Rect2()]
var _fraction_valid:Array[bool]=[false,false]
var _last_fraction:Array[float]=[0.0,0.0]
var _layers:Array[MultiMeshInstance2D]=[]
var _textures:Array[ImageTexture]=[]
var _heights:Array[int]=[0,0]
var _cull_textures:Array[ImageTexture]=[null,null]
var _cull_heights:Array[int]=[0,0]
var _order_textures:Array[ImageTexture]=[]
var _order_heights:Array[int]=[0,0]
var _materials:Array[ShaderMaterial]=[]
var _mesh:ArrayMesh
var _row_counts:Array[int]=[0,0]
var _has_order:Array[bool]=[false,false]
var upload_count:=0
var upload_bytes:=0
var texture_allocations:=0
var fraction_updates:=0
var native_error:=""
var live_ids:=PackedInt64Array()
var grave_ids:=PackedInt64Array()
var live_order:=PackedFloat32Array()
var grave_order:=PackedFloat32Array()

func configure(host:IndependentBattleHost,field:Rect2,atlases:Array[Texture2D],individual:=false)->bool:
	if _host!=null or host==null or DisplayServer.get_name()=="headless" or RenderingServer.get_current_rendering_method()!="gl_compatibility" or not field.is_finite() or not field.has_area() or atlases.size()!=12 or not host.has_method("engine7_draw_packet") or not host.has_method("engine7_draw_statistics") or not host.has_method("engine7_snapshot_matches"):
		return false
	for atlas in atlases:
		if atlas==null or atlas.get_width()<=0 or atlas.get_height()<=0:
			return false
		_atlas_sizes.append(atlas.get_size())
	_atlases=atlases.duplicate()
	_host=host
	_individual=individual
	_field=field
	_mesh=ArrayMesh.new()
	var arrays:=[]
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX]=PackedVector2Array([Vector2(-1,-1),Vector2(1,-1),Vector2(1,1),Vector2(-1,1)])
	arrays[Mesh.ARRAY_TEX_UV]=PackedVector2Array([Vector2(0,0),Vector2(1,0),Vector2(1,1),Vector2(0,1)])
	arrays[Mesh.ARRAY_INDEX]=PackedInt32Array([0,1,2,0,2,3])
	_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	visible=false
	return publish_tick()

func _invalidate(reason:String)->bool:
	_valid=false
	native_error=reason
	visible=false
	return false

func _create_layers()->void:
	for index in 2:
		var layer:=MultiMeshInstance2D.new()
		layer.z_as_relative=false
		layer.z_index=1 if index==0 else -40
		layer.visible=false
		var mm:=MultiMesh.new()
		mm.transform_format=MultiMesh.TRANSFORM_2D
		mm.mesh=_mesh
		mm.instance_count=_capacity
		for i in _capacity:
			mm.set_instance_transform_2d(i,Transform2D.IDENTITY)
		mm.visible_instance_count=0
		var bounds:=_field.grow(180.0)
		mm.custom_aabb=AABB(Vector3(bounds.position.x,bounds.position.y,-1),Vector3(bounds.size.x,bounds.size.y,2))
		layer.multimesh=mm
		var material:=ShaderMaterial.new()
		material.shader=SHADER
		for i in _atlases.size():
			material.set_shader_parameter("atlas_%s"%i,_atlases[i])
		layer.material=material
		add_child(layer)
		_layers.append(layer)
		_materials.append(material)
		_textures.append(null)
		_order_textures.append(null)

func _upload(index:int,source:PackedFloat32Array,count:int)->bool:
	var layer:=_layers[index]
	if _row_counts[index]!=count:
		layer.multimesh.visible_instance_count=count
		layer.visible=count>0
	_row_counts[index]=count
	if count==0:
		return true
	# Grow only when needed, never shrink between ticks. No per-row GDScript
	# work: native rows are copied/padded once, not expanded into geometry.
	var target:=_heights[index]
	if target<count:
		target=1
		while target<count:target*=2
		target=mini(target,_capacity)
	var bytes:=source.to_byte_array()
	if target>count:
		bytes.resize(target*STRIDE*4)
	var image:=Image.create_from_data(TEXELS,target,false,Image.FORMAT_RGBAF,bytes)
	if image==null or image.is_empty():
		return false
	if _textures[index]==null or _heights[index]!=target:
		_textures[index]=ImageTexture.create_from_image(image)
		if _textures[index]==null:
			return false
		_materials[index].set_shader_parameter("state_rows",_textures[index])
		_heights[index]=target
		texture_allocations+=1
	else:
		_textures[index].update(image)
	upload_count+=1
	upload_bytes+=bytes.size()
	return true

func _upload_cull(index:int,source:PackedFloat32Array,count:int)->bool:
	if source.size()!=count*8:return false
	if count==0:return true
	var height:=_heights[index]
	var bytes:=source.to_byte_array()
	bytes.resize(height*32)
	var image:=Image.create_from_data(2,height,false,Image.FORMAT_RGBAF,bytes)
	if image==null or image.is_empty():return false
	if _cull_textures[index]==null or height!=_cull_heights[index]:
		_cull_textures[index]=ImageTexture.create_from_image(image)
		if _cull_textures[index]==null:return false
		_materials[index].set_shader_parameter("cull_rows",_cull_textures[index])
		_cull_heights[index]=height
		texture_allocations+=1
	else:_cull_textures[index].update(image)
	upload_count+=1
	upload_bytes+=bytes.size()
	return true

func _upload_order(index:int,source:PackedFloat32Array,count:int)->bool:
	var material:=_materials[index]
	var has_order:=not source.is_empty()
	if _has_order[index]!=has_order:
		material.set_shader_parameter(&"has_order",has_order)
		_has_order[index]=has_order
	if source.is_empty():
		return true
	if source.size()%4!=0 or source.size()/4>MAX_ORDER_TEXELS or count<=0 or source.size()<count*8:
		return false
	var height:=_order_heights[index]
	var needed:=ceili(float(source.size())/(ORDER_WIDTH*4))
	if height<needed:
		height=1
		while height<needed:height*=2
	var bytes:=source.to_byte_array()
	bytes.resize(ORDER_WIDTH*height*16)
	var image:=Image.create_from_data(ORDER_WIDTH,height,false,Image.FORMAT_RGBAF,bytes)
	if image==null or image.is_empty():
		return false
	if _order_textures[index]==null or height!=_order_heights[index]:
		_order_textures[index]=ImageTexture.create_from_image(image)
		if _order_textures[index]==null:return false
		material.set_shader_parameter("order_rows",_order_textures[index])
		_order_heights[index]=height
		texture_allocations+=1
	else:
		_order_textures[index].update(image)
	upload_count+=1
	upload_bytes+=bytes.size()
	return true

func publish_tick()->bool:
	if _host==null:
		return _invalidate("host")
	if _valid and _host.call("engine7_snapshot_matches",_epoch,_tick):return true
	var status:Dictionary=_host.call("engine7_draw_statistics")
	var epoch:int=status.get("displayed_epoch",-1)
	var tick:int=status.get("displayed_tick",-1)
	if epoch<=0 or tick<0 or (_epoch>=0 and (epoch!=_epoch or tick<_tick)):
		return _invalidate("epoch or tick")
	if _valid and tick==_tick:
		return true
	var data:Dictionary=_host.call("engine7_draw_packet",_atlas_sizes,_individual)
	if data.get("schema")!=2 or data.get("epoch")!=epoch or data.get("tick")!=tick or data.get("clock")!=status.get("displayed_clock") or data.get("individual")!=_individual:
		var diagnostic:Dictionary=_host.call("engine7_draw_statistics")
		return _invalidate(str(diagnostic.get("error","draw packet")))
	if not data.get("live") is PackedFloat32Array or not data.get("graves") is PackedFloat32Array or not data.get("live_order") is PackedFloat32Array or not data.get("grave_order") is PackedFloat32Array or not data.get("live_ids") is PackedInt64Array or not data.get("grave_ids") is PackedInt64Array:
		return _invalidate("draw types")
	var n:int=data.live_ids.size()
	var g:int=data.grave_ids.size()
	var capacity:int=data.get("capacity",-1)
	if capacity<=0 or capacity>MAX_ROWS or n+g>capacity or n+g+int(data.get("external",-1))+int(data.get("hidden",-1))!=capacity or data.live.size()!=n*STRIDE or data.graves.size()!=g*STRIDE or data.get("payload_bytes")!=((n+g)*STRIDE+data.live_order.size()+data.grave_order.size())*4 or (_capacity>0 and capacity!=_capacity):
		return _invalidate("draw length")
	if _layers.is_empty():
		_capacity=capacity
		_create_layers()
	if not data.get("live_cull") is PackedFloat32Array or not data.get("grave_cull") is PackedFloat32Array or data.get("cull_bytes")!=(n+g)*32:
		return _invalidate("cull packet")
	if not _upload(0,data.live,n) or not _upload(1,data.graves,g) or not _upload_cull(0,data.live_cull,n) or not _upload_cull(1,data.grave_cull,g) or not _upload_order(0,data.live_order,n) or not _upload_order(1,data.grave_order,g):
		return _invalidate("upload")
	live_ids=data.live_ids
	grave_ids=data.grave_ids
	live_order=data.live_order
	grave_order=data.grave_order
	_epoch=epoch
	_tick=tick
	_valid=true
	native_error=""
	visible=true
	return true

func present_fraction(fraction:float,view:Rect2=Rect2())->bool:
	if not _valid or not visible or not is_finite(fraction) or not view.is_finite():
		return false
	# Constant-size capability check, no packet copy or roster scan.
	if not _host.call("engine7_snapshot_matches",_epoch,_tick):
		return _invalidate("unpublished snapshot")
	var f:=clampf(fraction,0.0,1.0)
	for i in 2:
		if _row_counts[i]>0:
			if not _fraction_valid[i] or _last_fraction[i]!=f:
				_materials[i].set_shader_parameter(&"fraction",f)
				_last_fraction[i]=f
				_fraction_valid[i]=true
			if not _view_valid[i] or _last_view[i]!=view:
				_materials[i].set_shader_parameter(&"cull_view",view.has_area())
				var body:=view.grow(160.0)
				var effect:=view.grow(460.0)
				_materials[i].set_shader_parameter(&"body_bounds",Vector4(body.position.x,body.position.y,body.end.x,body.end.y))
				_materials[i].set_shader_parameter(&"effect_bounds",Vector4(effect.position.x,effect.position.y,effect.end.x,effect.end.y))
				_last_view[i]=view
				_view_valid[i]=true
	fraction_updates+=1
	return true

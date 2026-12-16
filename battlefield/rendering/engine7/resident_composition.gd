extends Node2D
## Opt-in composition gate, not the production renderer.
## Reference is a dedicated native-only Node2D. External/player/HUD
## nodes must remain outside both roots. No simulation is performed here.
const Body=preload("res://battlefield/rendering/engine7/mixed_body_batch.gd")
var _host:IndependentBattleHost
var _reference:Node2D
var _body:Body
var _assets:Array[RID]=[]
var _field:Rect2
var _size:Vector2
var _individual:=false
var _epoch:=-1
var accepted_frames:=0
var fallback_frames:=0
var error:=""
var active:=false
var profile_enabled:=false
var profile_usec:Dictionary={"body_tick":0,"body_frame":0,"layers_tick":0,"layers_frame":0,"ticks":0,"frames":0}
var _last_fraction:=1.0
var _last_view:=Rect2()

func configure(host:IndependentBattleHost,reference:Node2D,field:Rect2,atlases:Array[Texture2D],assets:Array[RID],atlas_size:Vector2,individual:=false)->bool:
	if _host!=null or host==null or not is_instance_valid(reference) or reference==self or assets.size()!=3 or not host.has_method("engine7_present_layers") or not atlas_size.is_finite() or atlas_size.x<=0 or atlas_size.y<=0:return false
	_host=host
	_reference=reference
	_field=field
	_assets=assets.duplicate()
	_size=atlas_size
	_individual=individual
	hide()
	_body=Body.new()
	add_child(_body)
	if not _body.configure(host,field,atlases,individual):
		error=_body.native_error
		return false
	_epoch=int(host.call("engine7_draw_statistics").displayed_epoch)
	return true

func fallback(fraction:float,view:Rect2,reason:String)->bool:
	hide()
	active=false
	error=reason
	fallback_frames+=1
	if _host!=null:
		_host.call("engine7_hide_layers")
		if is_instance_valid(_reference):
			_reference.show()
			var safe_fraction:=clampf(fraction,0,1) if is_finite(fraction) else _last_fraction
			var safe_view:=view if view.is_finite() else _last_view
			_host.present(safe_fraction,true,safe_view,not _individual)
	return false

func present(fraction:float,view:Rect2)->bool:
	if _host==null or not is_instance_valid(_body) or not is_instance_valid(_reference):return false
	if not is_finite(fraction) or not view.is_finite():return fallback(fraction,view,"frame")
	# All publication and admission calls are synchronous on the main
	# thread. Keep the accepted root visible; hide atomically on rejection
	# before the next draw, rather than invalidating its entire canvas tree
	# every frame. Body publication enforces epoch and tick ownership.
	var start:=Time.get_ticks_usec() if profile_enabled else 0
	var prior:=_body._tick
	if not _body.publish_tick() or _body._epoch!=_epoch or not _body.present_fraction(fraction,view):return fallback(fraction,view,_body.native_error)
	var mid:=Time.get_ticks_usec() if profile_enabled else 0
	var reason:String=_host.call("engine7_present_layers",get_canvas_item(),_size,_assets,_field,fraction,view)
	if profile_enabled:
		var new_tick:=prior!=_body._tick
		profile_usec["body_tick" if new_tick else "body_frame"]+=mid-start
		profile_usec["layers_tick" if new_tick else "layers_frame"]+=Time.get_ticks_usec()-mid
		profile_usec["ticks" if new_tick else "frames"]+=1
	if not reason.is_empty():return fallback(fraction,view,reason)
	if _reference.visible:_reference.hide()
	if not visible:show()
	active=true
	error=""
	accepted_frames+=1
	_last_fraction=clampf(fraction,0,1)
	_last_view=view
	return true

func release(restore_reference:=true)->void:
	var was_active:=active
	hide()
	active=false
	if _host!=null:
		_host.call("engine7_release_layers")
		if restore_reference and was_active and is_instance_valid(_reference):_host.present(_last_fraction,true,_last_view,not _individual)
	if is_instance_valid(_body):_body.free()
	_body=null
	_host=null
	if restore_reference and is_instance_valid(_reference):_reference.show()
	_reference=null

func _exit_tree()->void:
	# Explicit release is preferred before removing the root. Never free a
	# child while Godot is already unwinding this subtree.
	if _host!=null:_host.call("engine7_release_layers")
	_host=null
	active=false
	if is_instance_valid(_reference):_reference.show()

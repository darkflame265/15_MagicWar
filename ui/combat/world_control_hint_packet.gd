extends Node2D
# World signs use the physics clock, not the display frame clock. Retain
# identical canvas commands until the authored input actually changes.
var _callback:=Callable()
var _font:Font
var _view:=Rect2()
var _mask:=0
var _clock:float=-INF
var rebuilds:=0

func _init()->void:
	name="WorldControlHints"
	physics_interpolation_mode=Node.PHYSICS_INTERPOLATION_MODE_OFF
	hide()

func clear_packet()->void:
	if visible:hide()
	_callback=Callable()
	_mask=0
	_clock=-INF

func sync(callback:Callable,font:Font,view:Rect2,mask:int,clock:float)->void:
	if mask==0 or not callback.is_valid():
		clear_packet()
		return
	var changed:=callback!=_callback or font!=_font or mask!=_mask or clock!=_clock
	if changed:
		_callback=callback
		_font=font
		_view=view
		_mask=mask
		_clock=clock
		queue_redraw()
	if not visible:show()

func _draw()->void:
	if _mask!=0 and _callback.is_valid():
		_callback.call(self,_font,_view,_clock)
		rebuilds+=1

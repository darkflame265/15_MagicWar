extends SceneTree
const StrokeBatch=preload("res://ui/combat/aa_stroke_batch.gd")
var canvas: Node2D
var vp: SubViewport
var exit_zone:=StageExitZone.new()
var mode:=0
var boss=preload("res://battlefield/encounters/lord_mage.gd").new(Vector2(400,350),0.0)
var boss_fixture:=false
var state:=0
var zoom_value:=1.0
var offset:=Vector2.ZERO
var checks:=0
var failures:=0
func _initialize():run.call_deferred()
func draw_fixture():
	if boss_fixture:
		boss.use_sigil_stroke_batch=mode==1
		boss._sigil(canvas,Vector2(400,350),93.7,.42,Color(.9,.7,.4,.8))
		return
	exit_zone.use_stroke_batch=mode==1
	var region:=Rect2(360,70,130,500)
	exit_zone.draw_forward(canvas,ThemeDB.fallback_font,region,"NEXT",1.37,.37 if state==3 else 0.0,false,Vector2(330,330),1.0,state,.45 if state==1 else 1.0,Rect2(),StageExitZone.Destination.BATTLE)
func run():
	if DisplayServer.get_name()=="headless":quit(2);return
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_NO_FOCUS,true)
	Engine.max_fps=120
	vp=SubViewport.new()
	vp.size=Vector2i(900,700)
	vp.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	canvas=Node2D.new()
	vp.add_child(canvas)
	canvas.draw.connect(draw_fixture)
	for fixture in [[0,1.0,Vector2.ZERO],[1,1.0,Vector2(.37,.83)],[2,.75,Vector2(3.4,2.1)],[3,1.25,Vector2(2.3,-15.2)],[0,.64,Vector2(.25,.5)],[4,1.0,Vector2.ZERO],[4,.75,Vector2(.37,.83)],[4,1.25,Vector2(3.4,2.1)]]:
		boss_fixture=fixture[0]==4
		state=fixture[0]
		canvas.scale=Vector2.ONE*float(fixture[1])
		canvas.position=fixture[2]
		var ref: PackedByteArray
		var calls: Array=[]
		for i in 2:
			mode=i
			canvas.queue_redraw()
			for j in 4:await RenderingServer.frame_post_draw
			var pixels:=vp.get_texture().get_image().get_data()
			calls.append(RenderingServer.viewport_get_render_info(vp.get_viewport_rid(),RenderingServer.VIEWPORT_RENDER_INFO_TYPE_CANVAS,RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME))
			if i==0:ref=pixels
			else:
				var changed:=0
				var max_delta:=0
				for j in ref.size():
					var d:=absi(int(ref[j])-int(pixels[j]))
					if d>0:changed+=1
					max_delta=maxi(max_delta,d)
				print("STROKE_PAIR ",fixture," calls=",calls," changed=",changed," max=",max_delta)
				checks+=2
				if ref!=pixels:failures+=1
				if calls[1]>=calls[0]:failures+=1
	vp.free()
	print("STROKE_TEST checks=",checks," failures=",failures)
	quit(int(failures>0))

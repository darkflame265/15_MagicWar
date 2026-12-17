extends SceneTree
const PACKET=preload("res://ui/combat/world_control_hint_packet.gd")
const CORRIDOR=preload("res://battlefield/reaper_corridor.gd")
var checks:=0
var failures:=0
var viewport:SubViewport
var reference:Node2D
var candidate:Node2D
var packet:Node2D
var callback:=Callable()
var view:=Rect2()
var clock:=0.0
var font:Font
func _initialize()->void:run.call_deferred()
func check(ok:bool,label:String)->void:
	checks+=1
	if not ok:failures+=1;printerr("FAIL ",label)
func pixels()->PackedByteArray:
	await process_frame
	await RenderingServer.frame_post_draw
	return viewport.get_texture().get_image().get_data()
func background(canvas:Node2D)->void:
	canvas.draw_rect(Rect2(-100,-100,2600,1100),Color("#354956"))
func foreground(canvas:Node2D)->void:
	canvas.draw_rect(Rect2(0,280,2240,12),Color(0.1,0.8,0.6,0.35))
func draw_reference()->void:
	background(reference)
	if callback.is_valid():callback.call(reference,font,view,clock)
func sample(owner:Object,draw_method:String,area:Rect2,time:float,zoom:float,label:String)->void:
	callback=Callable(owner,draw_method)
	view=area
	clock=time
	for node in [reference,candidate]:
		node.scale=Vector2.ONE*zoom
		node.position=-view.position*zoom
	reference.show();candidate.hide();reference.queue_redraw()
	var a:=await pixels()
	var aa:=await pixels()
	check(a==aa,label+" reference stable")
	reference.hide();candidate.show()
	var mask:int=owner.control_hint_mask(view)
	packet.sync(callback,font,view,mask,clock)
	var b:=await pixels()
	check(a==b,label+" exact pixels")
	check(packet.visible==(mask!=0),label+" visible mask")
	var count:int=packet.rebuilds
	for i in 3:
		packet.sync(callback,font,view,mask,clock)
		var same:=await pixels()
		check(b==same,label+" repeat stable")
	check(packet.rebuilds==count,label+" no repeated draw")
	print("HINT_PACKET ",label," mask=",mask," exact=",a==b," rebuilds=",count)
func run()->void:
	if DisplayServer.get_name()=="headless":quit(2);return
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_NO_FOCUS,true)
	Engine.max_fps=60
	viewport=SubViewport.new();viewport.size=Vector2i(640,400);viewport.world_2d=World2D.new();viewport.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	font=ThemeDB.fallback_font
	reference=Node2D.new();viewport.add_child(reference);reference.draw.connect(draw_reference)
	candidate=Node2D.new();viewport.add_child(candidate);candidate.draw.connect(background.bind(candidate))
	packet=PACKET.new();candidate.add_child(packet)
	for node in [reference,candidate]:
		var overlay:=Node2D.new();node.add_child(overlay);overlay.draw.connect(foreground.bind(overlay))
	var village:=VillageEntrance.new()
	var corridor=CORRIDOR.new()
	await sample(village,"draw_control_hints",Rect2(100,140,640,400),0.0,1.0,"village both")
	await sample(village,"draw_control_hints",Rect2(100,140,640,400),1.35,1.0,"village pulse")
	await sample(village,"draw_control_hints",Rect2(110,140,150,400),1.35,1.2,"village mask edge")
	await sample(village,"draw_control_hints",Rect2(800,140,640,400),1.35,1.0,"village culled")
	await sample(corridor,"draw_hint",Rect2(0,120,640,400),0.25,1.0,"corridor movement")
	await sample(corridor,"draw_hint",Rect2(1350,140,640,400),2.55,1.0,"corridor attack")
	await sample(corridor,"draw_hint",Rect2(1350,140,640,400),2.55,.8,"corridor zoom")
	packet.clear_packet();check(not packet.visible,"stage clear hides packet")
	viewport.free()
	print("CONTROL_HINT_PACKET checks=",checks," failures=",failures)
	quit(int(failures>0))

extends SceneTree
const Zone=preload("res://battlefield/stage_exit_zone.gd")
var checks:=0
var failures:=0
var state:=Zone.new()
var drawn:=0
var canvas:=Node2D.new()
var regions:Array[Rect2]=[Zone.compact_region(Rect2(1490,290,110,500)),Zone.compact_region(Rect2(100,100,100,100))]
var center:=Vector2(1380,720)
const RADIUS:=Zone.EXCHANGE_RADIUS
func _initialize():run.call_deferred()
func check(ok:bool,label:String):
	checks+=1
	if not ok:
		failures+=1
		printerr("FAIL ",label)
func _draw_fixture():
	state.draw_forward(canvas,ThemeDB.fallback_font,regions[0],"Boss",1.0,.5,true,regions[0].get_center(),.8)
	state.draw_forward(canvas,ThemeDB.fallback_font,regions[1],"Next",1.0,0.0,false,Vector2(900,900))
	state.draw_portal(canvas,ThemeDB.fallback_font,center,RADIUS,1.0,.5,.8,center)
	for phase in [Zone.Phase.CLOSED_IDLE,Zone.Phase.OPENING,Zone.Phase.OPEN_IDLE,Zone.Phase.ENTER_REACT]:
		state.draw_forward(canvas,ThemeDB.fallback_font,regions[0],"Boss",1.0,.5,true,regions[0].get_center(),1.0,phase,.5)
		state.draw_forward(canvas,ThemeDB.fallback_font,regions[1],"Next",1.0,.5,false,regions[1].get_center(),1.0,phase,.5)
	drawn+=1
func texture_check(texture:Texture2D,path:String,expected:Vector2i):
	check(Vector2i(texture.get_width(),texture.get_height())==expected,"imported texture dimensions "+path)
	var source:=Image.new()
	var decode:=source.load_webp_from_buffer(FileAccess.get_file_as_bytes(path))
	check(decode==OK and not source.is_empty(),"source texture decodes "+path)
	if decode!=OK or source.is_empty():return
	check(source.detect_alpha()!=Image.ALPHA_NONE,"transparent alpha "+path)
	for p in [Vector2i.ZERO,Vector2i(expected.x-1,0),Vector2i(0,expected.y-1),expected-Vector2i.ONE]:
		check(source.get_pixelv(p).a<.05,"transparent corner "+path)
	var max_alpha:=0.0
	var transparent:=0
	for y in range(0,expected.y,4):
		for x in range(0,expected.x,4):
			var a:=source.get_pixel(x,y).a
			max_alpha=maxf(max_alpha,a)
			transparent+=int(a<.05)
	check(max_alpha>.85 and transparent>int(expected.x*expected.y/16*.08),"opaque artwork and transparent surrounding "+path)
func run():
	var fcenter:=regions[0].get_center()
	var second:=regions[1].get_center()
	check(state.advance(.15,fcenter,regions)==-1,"short forward dwell")
	check(state.advance(.15,Vector2(800,500),regions)==-1 and state.active_index==-1,"outside resets")
	check(state.advance(.15,fcenter,regions)==-1,"fresh forward dwell")
	check(state.advance(.10,fcenter,regions)==0,"forward transition")
	check(state.advance(.15,fcenter,regions)==-1,"new forward dwell")
	check(state.advance(.15,second,regions)==-1,"switch resets")
	check(state.advance(.11,second,regions)==1,"second forward transition")
	check(state.advance(1.0,fcenter,[])==-1,"no zones")
	check(Zone.east(Rect2(0,0,1600,960),480,200,110)==Rect2(1490,380,110,200),"east authoring unchanged")
	check(Zone.index_at(center,regions)==-1,"disabled portal")
	check(Zone.index_at(center+Vector2(RADIUS,0),regions,center,RADIUS)==2,"ellipse horizontal boundary included")
	check(Zone.index_at(center+Vector2(RADIUS+.01,0),regions,center,RADIUS)==-1,"ellipse horizontal exterior excluded")
	check(Zone.index_at(center+Vector2(0,RADIUS*Zone.PORTAL_ASPECT-.1),regions,center,RADIUS)==2,"ellipse vertical interior")
	check(Zone.index_at(center+Vector2(0,RADIUS*Zone.PORTAL_ASPECT+.1),regions,center,RADIUS)==-1,"ellipse vertical exterior")
	check(Zone.index_at(center+Vector2(60,60),regions,center,RADIUS)==-1,"no square corners")
	check(Zone.index_at(fcenter,regions,fcenter,RADIUS)==0,"forward overlap priority")
	check(state.advance(.15,center,regions,center,RADIUS)==-1 and state.active_index==2,"short ellipse dwell")
	check(state.advance(.15,fcenter,regions,center,RADIUS)==-1 and state.active_index==0,"exchange to forward reset")
	check(state.advance(.15,center,regions,center,RADIUS)==-1,"forward to exchange reset")
	check(state.advance(.11,center,regions,center,RADIUS)==2,"exchange transition")
	check(state.active_index==-1 and state.elapsed==0,"transition resets")
	check(state.advance(.15,center,regions,center,RADIUS)==-1,"new portal dwell")
	check(state.advance(.15,center,regions)==-1 and state.active_index==-1,"portal disappearing resets")
	check(regions[0].size==Vector2(110,500),"tall forward passage")
	check(Zone.index_at(fcenter+Vector2(0,249),regions)==0 and Zone.index_at(fcenter+Vector2(0,251),regions)==-1,"forward vertical bounds")
	check(Zone.index_at(regions[0].position+Vector2.ONE,regions)==0,"rectangle interior included")
	check(Zone.index_at(Vector2(1545,820),regions,center,RADIUS)==-1,"outside restored bounded passage")
	# Sample both axes including inside/outside corners and right/bottom edges.
	for y in [-251,-250,-249,-125,0,125,249,250,251]:
		for x in [-56,-55,-54,-27,0,27,54,55,56]:
			var expected:=0 if x>=-55 and x<55 and y>=-250 and y<250 else -1
			check(Zone.index_at(fcenter+Vector2(x,y),regions)==expected,"rectangular passage sample")
	var f:=state.forward_geometry(regions[0])
	var g:=state.portal_geometry(center,RADIUS)
	check(f.arrows.size()==22 and g.outer.size()==65,"bounded arrows and portal rim")
	for arrow in f.arrows:
		check(arrow.size()==3,"simple chevron")
		for p in arrow:check(regions[0].has_point(p),"chevron inside actual passage")
	for p in g.outer:
		check(absf(((p-center)/Vector2(RADIUS,RADIUS*Zone.PORTAL_ASPECT)).length()-1)<.001,"exchange rim matches ellipse")
	var art:Rect2=g.bounds
	var forward:Rect2=f.bounds
	var seal:Rect2=g.seal_bounds
	check(forward==regions[0],"forward visual equals passage")
	check((art.position+art.size*Vector2(.5,.91)).is_equal_approx(center),"door base anchored")
	check((seal.position+seal.size*Vector2(.5,.55)).is_equal_approx(center),"seal base anchored")
	check(is_equal_approx(art.size.y/art.size.x,146.0/96.0),"door source aspect")
	check(is_equal_approx(seal.size.y/seal.size.x,50.0/96.0),"seal source aspect")
	check(is_equal_approx(RADIUS,56.0*1.2),"door radius increased exactly 20 percent")
	check(is_equal_approx(art.size.x,56.0*2*Zone.PORTAL_ART_SCALE*1.2),"door width increased exactly 20 percent")
	check(is_equal_approx(art.size.y,56.0*2*Zone.PORTAL_ART_SCALE*146.0/96.0*1.2),"door height increased exactly 20 percent")
	check(art.size.x<143 and art.size.y<217,"bounded enlarged door")
	check(f.edges.size()==3,"three clear boundary strokes")
	for edge in f.edges:
		for p in edge:check(regions[0].has_point(p),"border inside actual passage")
	check(not f.has("crest") and not state.has_method("_crest"),"no destination emblem geometry or renderer")
	check(f.arrows[0][0].y<regions[0].position.y+44,"previous emblem space filled by directional arrows")
	check(f.arrows[-1][0].y>regions[0].end.y-55,"direction arrows cover bottom")
	check(Zone.forward_style(Zone.Phase.CLOSED_IDLE,0,0).x==0 and Zone.forward_style(Zone.Phase.CLOSED_IDLE,0,0).y<.4,"closed remains muted")
	check(is_equal_approx(Zone.forward_style(Zone.Phase.OPEN_IDLE,1,0).x,.20) and Zone.forward_style(Zone.Phase.OPEN_IDLE,1,0).y==1.0,"clear fill and full opacity")
	check(is_equal_approx(Zone.forward_style(Zone.Phase.ENTER_REACT,1,1).x,.32),"entry strengthens fill")
	check(Zone.destination_ink(Zone.Destination.BATTLE)!=Zone.destination_ink(Zone.Destination.BOSS),"distinct boss tint")
	check(Zone.Destination.size()==2,"only actual battle and boss destinations")
	check(Zone.destination_ink(Zone.Destination.BATTLE)==Color("#79e5b5"),"normal mint")
	check(Zone.destination_ink(Zone.Destination.BOSS)==Color("#ff6666"),"boss red")
	check(Zone.PORTAL_INK==Color("#d8b9fa"),"exchange purple unchanged")
	for phase in [Zone.Phase.CLOSED_IDLE,Zone.Phase.OPENING]:
		for kind in Zone.Destination.values():
			check(Zone.label_opacity(phase,Vector2.ZERO,Vector2.ZERO)==0.0,"no locked text")
	check(Zone.compact_region(Rect2(1090,465,130,125)).size==Vector2(130,125),"narrow forest terrain remains bounded")
	check(Zone.compact_region(Rect2(100,100,75,88)).size==Vector2(75,88),"narrow authored gate remains bounded")
	check(art.encloses(g.inner),"vortex confined to door")
	check(not art.intersects(forward) and not seal.intersects(forward),"passage and door do not overlap")
	check(g.label_center.y<art.position.y and f.label_center.y<forward.position.y,"labels above assets")
	texture_check(Zone.DOOR,"res://art/environment/shared/exchange_door.webp",Vector2i(96,146))
	texture_check(Zone.SEAL,"res://art/environment/shared/exchange_seal.webp",Vector2i(96,50))
	var before:=state.visual_builds
	check(state.forward_geometry(regions[0])==f and state.portal_geometry(center,RADIUS)==g and state.visual_builds==before,"cache reuse")
	root.add_child(canvas)
	canvas.draw.connect(_draw_fixture)
	canvas.queue_redraw()
	await process_frame
	await process_frame
	check(drawn>0,"headless drawing commands execute")
	var build_count:=state.visual_builds
	canvas.queue_redraw()
	await process_frame
	await process_frame
	check(drawn>=2 and state.visual_builds==build_count,"draw reuses cached geometry")
	for i in 20:
		state.forward_geometry(Zone.compact_region(Rect2(i*100,0,110,200)))
		state.portal_geometry(Vector2(i*100,100),RADIUS)
	check(state._forward_cache.size()<=8 and state._portal_cache.size()<=4 and state._label_cache.size()<=16,"caches bounded")
	canvas.free()
	await process_frame
	print("STAGE_EXIT_ZONE checks=",checks," failures=",failures)
	quit(int(failures>0))

extends SceneTree
# Render-only exact command comparison; no campaign or physics state.
class Fixture extends Node2D:
	var shield:=PlayerShield.new()
	var center:=Vector2(540.25,320.75)
	var clock:=100.0
	func _draw() -> void:
		draw_rect(Rect2(0,0,1280,720),Color("#27324b"))
		shield.draw(self,center,clock)

var checks:=0
var failures:=0
var results: Array=[]
func _initialize() -> void:
	run.call_deferred()

func check(ok: bool,label: String) -> bool:
	checks+=1
	if not ok:
		failures+=1
		printerr("FAIL ",label)
	return ok

func frame(f: Fixture, native: bool) -> Image:
	BarrierCastFx.use_native_impact_commands=native
	BarrierCastFx.use_impact_meshes=false
	f.queue_redraw()
	for i in 3:
		await process_frame
		await RenderingServer.frame_post_draw
	return root.get_texture().get_image()

func compare(f: Fixture,label: String) -> void:
	var original:=await frame(f,false)
	var candidate:=await frame(f,true)
	var x:=original.get_data()
	var y:=candidate.get_data()
	var maximum:=0
	var changed:=0
	if check(x.size()==y.size(),label+" dimensions"):
		for i in x.size():
			var difference:=absi(int(x[i])-int(y[i]))
			maximum=maxi(maximum,difference)
			changed+=int(difference>0)
		check(maximum<=1,label+" pixel parity")
		results.append({"label":label,"max_channel":maximum,"changed_channels":changed})

func run() -> void:
	if DisplayServer.get_name()=="headless":
		quit(2)
		return
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_NO_FOCUS,true)
	DisplayServer.window_set_size(Vector2i(1280,720))
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps=0
	var f:=Fixture.new()
	root.add_child(f)
	for enhanced in [false,true]:
		for scenario in 6:
			var s:=f.shield
			s.reset()
			s.enhanced=enhanced
			s.radius=96.0 if scenario%2==0 else 134.375
			s.ink=Color("#ff819f") if enhanced else PlayerShield.INK
			f.center=Vector2(540.25+scenario*0.17,320.75-scenario*0.13)
			s.active=scenario!=5
			s._raised_at=f.clock-(0.07 if scenario==3 else 1.0)
			var ages: Array[float]=[-0.025,0.0,0.099,0.10,0.14,0.18,0.22,0.25,0.50,0.97,0.999,1.1]
			for i in PlayerShield.MAX_RIPPLES:
				var age: float=ages[i] if scenario%3==0 else (0.72 if scenario%3==1 else 0.33)
				# Same-direction overlaps test source-over compositing, not only isolated cells.
				var angle:=float(i)*TAU/12.0 if scenario%2==0 else float(i%3)*0.19
				s.record_impact(Vector2.from_angle(angle),f.clock-age*PlayerShield.RIPPLE_LIFE)
			if scenario>=3:
				for i in 4:s.record_purge(f.center+Vector2(35+i*4,-3),Vector2.RIGHT,f.clock-0.08)
			if scenario==5:
				s._released_at=f.clock-0.04
				s._shattered_at=f.clock-0.04
				s._shatter_center=f.center
				s._shatter_direction=Vector2.RIGHT
			await compare(f,str(enhanced)+"_"+str(scenario))
	BarrierCastFx.use_native_impact_commands=true
	BarrierCastFx.use_impact_meshes=true
	f.free()
	var output:=FileAccess.open("user://engine6_native_shield_pixels.json",FileAccess.WRITE)
	if output!=null:
		output.store_string(JSON.stringify({"checks":checks,"failures":failures,"pixels":results},"  "))
		output.close()
	else:check(false,"write evidence")
	print("NATIVE_SHIELD_RENDER checks=",checks," failures=",failures," pixels=",JSON.stringify(results))
	quit(int(failures>0))

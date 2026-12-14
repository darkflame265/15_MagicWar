extends SceneTree
var checks:=0
var failures:=0
var rendered:=false
var views: Array[SubViewport]=[]
var fields: Array[BulletField]=[]
var bars: Array[BarrierSystem]=[]
var saved: Array=[]
const FIELD=Rect2(0,0,900,700)
func _initialize() -> void:run.call_deferred()
func check(ok: bool,label: String) -> void:
	checks+=1
	if not ok:
		failures+=1
		printerr("FAIL ",label)
func add_wave(n: int,life: float,offset: int) -> void:
	for i in n:
		var p:=Vector2(60+(i%45)*17,70+(i/45)*20)
		var v:=Vector2(28+float(i%7)*3,12)
		for b in fields:b.spawn(p,v,i%2,1.0,life,(i+offset)%31)
func advance() -> void:
	for i in 2:
		fields[i].advance(1.0/60.0,bars[i],PackedVector2Array([Vector2(-1000,-1000)]),false,PackedVector4Array(),FIELD,FIELD)
	check(fields[0].count==fields[1].count,"same live count")
	for k in 2:
		var source: Array=fields[k]._simulation.render_buffers(fields[k].count,0)
		var full: Array=fields[k]._simulation.render_buffers(fields[k]._capacity,0)
		check(source[0]==full[0].slice(0,fields[k].count*12) and source[1]==full[1].slice(0,fields[k].count*12),"current/previous prefix")
	check(fields[0]._simulation.render_buffers(fields[0].count,0)==fields[1]._simulation.render_buffers(fields[1].count,0),"exact logical render state")
	check(fields[1]._mesh.visible_instance_count==fields[1].count and fields[1]._mesh.instance_count>=fields[1].count,"visible/capacity invariant")
func pixels(label: String) -> void:
	if rendered:
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		var a:=views[0].get_texture().get_image().get_data()
		var b:=views[1].get_texture().get_image().get_data()
		var changed:=0
		var maximum:=0
		if a!=b:
			for i in a.size():
				var d:=absi(int(a[i])-int(b[i]))
				changed+=int(d>0)
				maximum=maxi(maximum,d)
		check(a==b,"exact rendered "+label)
		print("COMPACT_PIXELS ",label," changed=",changed," max=",maximum," count=",fields[0].count," capacity=",fields[0]._capacity,"/",fields[1]._capacity)
	saved.append({"label":label,"live":fields[0].count,"reference_capacity":fields[0]._capacity,"compact_capacity":fields[1]._capacity})
func run() -> void:
	rendered=DisplayServer.get_name()!="headless"
	if rendered:
		Engine.max_fps=120
		DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_NO_FOCUS,true)
	for i in 2:
		var view:=SubViewport.new()
		view.size=Vector2i(900,700)
		view.render_target_update_mode=SubViewport.UPDATE_ALWAYS
		view.physics_interpolation_mode=Node.PHYSICS_INTERPOLATION_MODE_ON
		root.add_child(view)
		views.append(view)
		var field:=BulletField.new()
		view.add_child(field)
		fields.append(field)
		bars.append(BarrierSystem.new())
	fields[0].use_compact_render_capacity=false
	fields[0]._simulation.set_projectile_style_table(false)
	fields[0]._simulation.set_render_buffer_pool(false)
	check(fields[1]._simulation.render_buffer_pool_enabled(),"production pool default")
	check(fields[1]._simulation.projectile_style_table_enabled(),"production style table default")
	check(fields[1].use_compact_render_capacity,"compact production default")
	fields[1].use_compact_render_capacity=true
	fields[1]._simulation.set_work_profiling(true)
	add_wave(90,5.0,0)
	for t in 32:advance()
	var pool_work: Dictionary=fields[1]._simulation.work_statistics()
	check(pool_work.buffer_calls>=32,"production render path sampled")
	if not rendered:
		check(pool_work.buffer_storage_reuses>0,"production path reuses array storage")
		check(fields[1]._simulation.render_buffer_pool_active(),"headless production pool active")
	fields[1]._simulation.set_work_profiling(false)
	check(fields[1]._capacity==128,"shrink after stable low count")
	await pixels("shrink")
	add_wave(470,.25,9)
	advance()
	check(fields[0]._capacity==1024 and fields[1]._capacity==640,"compact growth")
	await pixels("grow")
	for t in 18:advance()
	await pixels("expiry")
	for t in 32:advance()
	check(fields[1]._capacity==128,"shrink after expiry")
	await pixels("shrink_again")
	for f in fields:f.clear()
	check(fields[1]._simulation.render_buffer_pool_active(),"clear resets guarded pool")
	advance()
	await pixels("empty")
	add_wave(180,5,24)
	advance()
	check(fields[1]._capacity==256,"regrow after clear")
	await pixels("regrow")
	for f in fields:f.set_lord_phase_two(true)
	await pixels("phase_two")
	var file:=FileAccess.open("user://compact_buffer_visual.json",FileAccess.WRITE)
	if file!=null:
		file.store_string(JSON.stringify({"checks":checks,"failures":failures,"rendered":rendered,"rows":saved}, "  "))
		file.close()
	else:check(false,"save evidence")
	for v in views:v.free()
	print("COMPACT_BUFFER_TEST checks=",checks," failures=",failures," rendered=",rendered)
	quit(int(failures>0))

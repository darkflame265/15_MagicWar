extends "res://tests/boss_beam_fps_probe.gd"
const Visual = preload("res://combat/beam_visual.gd")
var probe_rows: Array=[]
var pixels: Array=[]
var beam_canvas: Node2D
var isolated: SubViewport
var visual_boss: Mage
var visual_now:=0.0
var draw_us:=0
var draw_calls:=0
var isolated_split: Array[Node2D]=[]

func set_mode(boss: Mage, enabled: bool) -> void:
	boss.split_beam_visuals=enabled

func draw_isolated() -> void:
	var t:=Time.get_ticks_usec()
	if not visual_boss.split_beam_visuals:
		visual_boss.draw_lord_layer(beam_canvas,Vector2.ZERO,visual_now,Mage.VisualLayer.BEAM)
	draw_us+=Time.get_ticks_usec()-t
	draw_calls+=1

func draw_isolated_segment(index: int) -> void:
	visual_boss.draw_beam_segment(isolated_split[index],index,visual_now)

func set_age(boss: Mage, age: float, fade_age:=0.0) -> void:
	boss.beam_started=a.barriers.clock-age
	boss.beam_until=a.barriers.clock-fade_age if fade_age>0.0 else a.barriers.clock+1.0
	boss._trace_beam(Vector2.INF,a.barriers,0.0)
	visual_now=a.barriers.clock

func compare_pixels(boss: Mage) -> void:
	isolated=SubViewport.new()
	isolated.size=Vector2i(1920,1080)
	isolated.transparent_bg=true
	isolated.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	root.add_child(isolated)
	beam_canvas=Node2D.new()
	isolated.add_child(beam_canvas)
	beam_canvas.scale=Vector2(1920.0/boss.arena_field.size.x,1080.0/boss.arena_field.size.y)
	beam_canvas.position=-boss.arena_field.position*beam_canvas.scale
	visual_boss=boss
	beam_canvas.draw.connect(draw_isolated)
	for i in 6:
		var node:=Node2D.new()
		beam_canvas.add_child(node)
		isolated_split.append(node)
		node.draw.connect(draw_isolated_segment.bind(i))
		node.hide()
	for spec in [[0.025,0.0],[0.13,0.0],[0.28,0.0],[0.51,0.0],[0.83,0.0],[1.1,0.06]]:
		set_age(boss,spec[0],spec[1])
		var pair: Array[Image]=[]
		for mode in [false,true]:
			set_mode(boss,mode)
			beam_canvas.queue_redraw()
			for i in isolated_split.size():
				isolated_split[i].visible=mode and i<boss._beam_draw_segments.size()
				isolated_split[i].queue_redraw()
			await drawn()
			await drawn()
			pair.append(isolated.get_texture().get_image())
		var equal:=pair[0].get_data()==pair[1].get_data()
		var active:=pair[0].get_used_rect().has_area()
		pixels.append({"age":spec[0],"fade":spec[1],"exact":equal,"active":active})
		check(equal and active,"exact isolated beam pixels age "+str(spec[0]))
		print("BEAM_PIXEL ",JSON.stringify(pixels[-1]))
	isolated.free()
	await drawn()

func compare_world_pixels(boss: Mage) -> void:
	CombatEffects.pause_clock()
	a._perf_render_fraction_override=.5
	a._hud_metrics_at=Time.get_ticks_usec()+100000000
	set_age(boss,.6)
	var images: Array[Image]=[]
	for mode in [false,true,false]:
		set_mode(boss,mode)
		a._lord_layer_owner=0
		a._process(0.0)
		await drawn()
		await drawn()
		images.append(root.get_texture().get_image())
	var control:=images[0].get_data()==images[2].get_data()
	var exact:=images[0].get_data()==images[1].get_data()
	for i in images.size():images[i].save_png("user://beam_world_pair%d.png"%i)
	print("BEAM_WORLD_PIXELS control=",control," exact=",exact)
	pixels.append({"full_world":true,"control_exact":control,"exact":exact})
	if control:check(exact,"whole world exact pixel parity")
	CombatEffects.resume_clock()
	a._perf_render_fraction_override=-1.0
	a._hud_metrics_at=0

func compare_world(boss: Mage) -> void:
	CombatEffects.pause_clock()
	a._perf_render_fraction_override=.5
	a._hud_metrics_at=Time.get_ticks_usec()+100000000
	var checksum: String=a._engine6.statistics().checksum
	var ticks: int=a._engine6.step_count
	var frames: Array[PackedFloat64Array]=[PackedFloat64Array(),PackedFloat64Array()]
	var cpu: Array[PackedFloat64Array]=[PackedFloat64Array(),PackedFloat64Array()]
	var layer: Node2D=a._lord_tick_layers[Mage.VisualLayer.BEAM]
	var before:=0
	var after:=0
	for block in 8:
		var mode:=block%2 if block%4<2 else 1-block%2
		set_mode(boss,mode==1)
		for i in 100:
			# Same eight render frames per simulated visual tick, no gameplay advance.
			if i%8==0:
				set_age(boss,.30+float(i/8)*.01666666667)
				a._sync_lord_beam_segments(layer,boss.split_beam_visuals,true)
				layer.queue_redraw()
			var offsets: int=a._combat_profile.samples.get("lord_layer_draw_cpu",PackedFloat64Array()).size()
			var start:=Time.get_ticks_usec()
			a._process(0.0)
			await drawn()
			if i>=16:
				frames[mode].append((Time.get_ticks_usec()-start)/1000.0)
				var values: PackedFloat64Array=a._combat_profile.samples.get("lord_layer_draw_cpu",PackedFloat64Array())
				if values.size()>offsets:
					var sum:=0.0
					for j in range(offsets,values.size()):sum+=values[j]
					cpu[mode].append(sum)
	for mode in 2:
		var row={"kind":"world_matched","split":mode==1,"frame":stat_frame(frames[mode]),"draw_cpu":stat_frame(cpu[mode]),"same_state":checksum==a._engine6.statistics().checksum and ticks==a._engine6.step_count}
		probe_rows.append(row)
		print("BEAM_OPT ",JSON.stringify(row))
		check(row.same_state and row.frame.samples>0 and row.draw_cpu.samples>0,"matched native world and draw samples")
	check(a._lord_beam_segments.size()<=6,"bounded segment canvases")
	CombatEffects.resume_clock()
	a._perf_render_fraction_override=-1.0
	a._hud_metrics_at=0

func measure_dense(boss: Mage) -> void:
	# Same fixed projectile state; no physics advance, no game balance edits.
	var samples: Array[PackedFloat64Array]=[PackedFloat64Array(),PackedFloat64Array(),PackedFloat64Array()]
	for mode in [0,1,2,2,1,0]:
		a.bullets.clear()
		var total: int=[0,1200,2400][mode]
		for i in total:
			var point:=boss.arena_field.position+Vector2(fposmod(i*37.0,boss.arena_field.size.x-20.0)+10.0,fposmod(i*53.0,boss.arena_field.size.y-20.0)+10.0)
			a.bullets.spawn(point,Vector2.RIGHT*120.0,1,1.0,12.0,BulletField.BOSS_RING)
		# Publish native spawn count and interpolated buffer without moving the fixture.
		a.bullets.count=a.bullets._simulation.get_count()
		a.bullets._sync_render_instances()
		# Bullet presentation runs through the existing shared render path.
		for i in 150:
			var t:=Time.get_ticks_usec()
			a._process(0.0)
			await drawn()
			if i>=30:samples[mode].append((Time.get_ticks_usec()-t)/1000.0)
		print("BEAM_DENSE count=",a.bullets.count," expected=",total)
		check(a.bullets.count==total and a.bullets._mesh.visible_instance_count==total,"fixed visible projectile count "+str(total))
	for mode in 3:
		var row={"kind":"dense_render","bullets":[0,1200,2400][mode],"frame":stat_frame(samples[mode])}
		probe_rows.append(row)
		print("BEAM_OPT ",JSON.stringify(row))
	a.bullets.clear()

func measure_trace(boss: Mage) -> void:
	boss.aiming=false
	boss.beam_started=a.barriers.clock-.8
	boss.beam_until=a.barriers.clock+1.0
	var original_pairs:=PackedVector2Array()
	var original_segments: Array=[]
	var timings: Array[PackedFloat64Array]=[PackedFloat64Array(),PackedFloat64Array()]
	for block in 8:
		var mode:=block%2 if block%4<2 else 1-block%2
		boss.reuse_full_beam_trace=mode==1
		boss._beam_full_ready=false
		for i in 240:
			var start:=Time.get_ticks_usec()
			boss._trace_beam(Vector2.INF,a.barriers,0.0)
			var elapsed: float=(Time.get_ticks_usec()-start)/1000.0
			if i>=20:timings[mode].append(elapsed)
		var segments: Array=[]
		for segment in boss._beam_draw_segments:
			segments.append([segment.a,segment.b,segment.age,segment.blocked])
		if block==0:
			original_pairs=boss.beam_live_segments.duplicate()
			original_segments=segments.duplicate(true)
		else:
			check(original_pairs==boss.beam_live_segments and original_segments==segments,"trace output parity block "+str(block))
	for mode in 2:
		var row={"kind":"trace_cpu","reuse":mode==1,"cpu":stat_frame(timings[mode])}
		probe_rows.append(row)
		print("BEAM_OPT ",JSON.stringify(row))
	print("BEAM_TRACE builds=",boss.beam_full_trace_builds," hits=",boss.beam_full_trace_hits)
	check(boss.beam_full_trace_hits>0,"full trace reused")
	boss.reuse_full_beam_trace=true

func measure_ai(boss: Mage) -> void:
	var samples:=PackedFloat64Array()
	var danger:=0
	var core=a._engine6
	for i in 40:
		var t:=Time.get_ticks_usec()
		var count:=0
		for unit in core.records:
			if unit.team==0 and unit.active and unit.hp>0.0:
				if boss.beam_escape_goal(unit.position,unit.hit_radius,a.battle.clock,a.battle.cover).is_finite():count+=1
		danger=count
		samples.append((Time.get_ticks_usec()-t)/1000.0)
	var row={"kind":"escape_full_uncached_scan","units":core.records.size(),"danger":danger,"cpu":stat_frame(samples)}
	probe_rows.append(row)
	print("BEAM_OPT ",JSON.stringify(row))

func run() -> void:
	if DisplayServer.get_name()=="headless":
		quit(1)
		return
	a=load("res://battlefield/arena.tscn").instantiate()
	root.add_child(a)
	a.set_process(false)
	a.set_physics_process(false)
	a.set_process_input(false)
	a.set_process_unhandled_input(false)
	a.unlocks.saves_enabled=false
	uncapped()
	await drawn()
	if not prepare_phase(2):
		check(false,"phase2 setup")
		quit(1)
		return
	var boss: Mage=a.field_boss
	force_warning(boss)
	boss.aiming=false
	set_age(boss,.5)
	a._process(0.0)
	await drawn()
	await compare_pixels(boss)
	await compare_world_pixels(boss)
	set_age(boss,.5)
	a._combat_profile.begin(60.0)
	a._combat_profile.campaign_detail=true
	a._combat_profile.start_usec=Time.get_ticks_usec()-2000000
	await compare_world(boss)
	a._combat_profile.enabled=false
	measure_trace(boss)
	boss.aiming=true
	boss.beam_until=-INF
	measure_ai(boss)
	boss.aiming=false
	boss.beam_until=-INF
	await measure_dense(boss)
	var f:=FileAccess.open("user://boss_beam_optimization_probe.json",FileAccess.WRITE)
	if f!=null:
		f.store_string(JSON.stringify({"rows":probe_rows,"pixels":pixels,"checks":checks,"failed":failed},"  "))
		f.close()
	print("BEAM_OPT_COMPLETE checks=",checks," failed=",failed)
	a.free()
	quit(int(failed))

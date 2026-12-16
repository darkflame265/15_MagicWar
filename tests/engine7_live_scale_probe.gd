extends "res://tests/engine7_mixed_scale_probe.gd"
# Separate host lifetimes, deterministic fixed tick/2-frame workload.
# No uncapped benchmark; record wall time, including 60Hz cap, not live FPS certification.
var live_results:Array=[]
const WARM=4
const MEASURE=12
func prepare_live(count:int,gpu:bool)->bool:
	h.campaign_player_init(Vector2(3200,1800),100000,14)
	h.configure_terrain(PackedVector2Array(),true,true,true)
	h.campaign_set_dynamic_pursuit(true)
	h.campaign_set_mage_projectiles(true)
	h.set_campaign_shield_visual(Vector2(3200,1800),1800)
	h.campaign_lightning_field(Vector2(3200,1800))
	for i in count:
		var p:=Vector2(200+i%80*74,250+(i/80)*46)
		if not h.campaign_arcane_projectile(i%2,p,p+Vector2(100,0),1,90,3,false,SCALE_FIELD,false,0.0,-1):return false
	tick(1)
	check(h.configure_body_batch(sizes),"reference body configured")
	check(h.configure_team_rings(ring_assets,count/2,count/2,SCALE_FIELD),"reference ring configured")
	h.set_gpu_info(false)
	h.set_local_info_retention(true)
	if gpu:
		composition=Composition.new();viewport.add_child(composition);composition.scale=canvas.scale
		return check(composition.configure(h,canvas,SCALE_FIELD,body_atlases,ring_assets,BulletField.projectile_atlas().get_size(),false),"candidate configure")
	return true
func tracked()->Dictionary:
	return {"video":RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED),"texture":RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED),"buffer":RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_BUFFER_MEM_USED)}
func counters()->Dictionary:
	var a:Dictionary=h.call("engine7_air_statistics")
	var p:Dictionary=h.call("engine7_projectile_statistics")
	var u:Dictionary=h.call("engine7_underlay_statistics")
	var w:Dictionary=h.call("engine7_warning_statistics")
	var i:Dictionary=h.call("engine7_info_statistics")
	var r:Dictionary=h.call("engine7_ring_statistics")
	return {"body_bytes":composition._body.upload_bytes,"air_bytes":a.bytes+a.path_bytes+a.instance_bytes+a.page_bytes+a.triangle_bytes,"projectile_bytes":p.bytes+p.instance_bytes+p.page_bytes,"underlay_state_bytes":u.gpu_bytes,"warning_path_bytes":w.path_bytes,"info_bytes":i.anchor_bytes+i.style_bytes+i.instance_bytes+i.variant_bytes,"ring_bytes":r.bytes,"air_page_builds":a.page_builds,"air_page_reuses":a.page_reuses,"air_triangle_bytes":a.triangle_bytes,"air_triangle_builds":a.triangle_builds,"air_triangle_uploads":a.triangle_uploads,"air_fixed_bytes":a.fixed_bytes,"air_fixed_builds":a.fixed_builds,"air_fixed_hits":a.fixed_hits,"air_fixed_uploads":a.fixed_uploads,"projectile_page_builds":p.page_builds,"projectile_page_reuses":p.page_reuses,"projectile_quad_builds":p.quad_page_builds,"projectile_quad_reuses":p.quad_page_reuses,"underlay_page_builds":u.page_builds,"underlay_page_reuses":u.page_reuses,"cast_page_builds":w.cast_page_builds,"cast_page_reuses":w.cast_page_reuses}
func run_mode(count:int,gpu:bool)->Dictionary:
	canvas.show()
	for j in 3:await RenderingServer.frame_post_draw
	var baseline:=tracked()
	if not setup_scale(count):return {}
	if not prepare_live(count,gpu):h.shutdown();return {}
	var times:={"tick":[],"publish":[],"interpolate":[],"frame":[],"cpu":[],"gpu":[]}
	var checksums:Array=[]
	var first:Dictionary={}
	var last:Dictionary={}
	var fallback:=0
	var rid:=viewport.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(rid,true)
	for k in WARM+MEASURE:
		var start:=Time.get_ticks_usec()
		tick(1)
		var tick_ms:=(Time.get_ticks_usec()-start)/1000.0
		var checksum:String=h.statistics().checksum
		if k>=WARM:
			times.tick.append(tick_ms)
			checksums.append(checksum)
		for f in [.25,.75]:
			var frame_start:=Time.get_ticks_usec()
			var ok:=true
			if gpu:ok=composition.present(f,SCALE_FIELD)
			else:h.present(f,true,SCALE_FIELD,true)
			var submit:=(Time.get_ticks_usec()-frame_start)/1000.0
			if not ok:fallback+=1
			await RenderingServer.frame_post_draw
			if k>=WARM:
				if f==.25:times.publish.append(submit)
				else:times.interpolate.append(submit)
				times.frame.append((Time.get_ticks_usec()-frame_start)/1000.0)
				times.cpu.append(RenderingServer.viewport_get_measured_render_time_cpu(rid))
				times.gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(rid))
		if gpu and k==WARM-1:first=counters()
		check(h.statistics().checksum==checksum,"presentation unchanged")
		if not gpu:check(h.statistics().presented_bodies==count,"all bodies rendered")
	if gpu:last=counters()
	var memory:=tracked()
	var result:={"count":count,"mode":"candidate" if gpu else "reference","checksums":checksums,"fallbacks":fallback,"timing":{},"baseline":baseline,"memory":memory,"counter_delta":{}}
	for key in times:result.timing[key+"_ms"]=summary(times[key])
	for key in first:result.counter_delta[key]=last[key]-first[key]
	if gpu:
		composition.release(false);composition.free();composition=null
	h.shutdown();h=null
	canvas.show()
	for j in 4:await RenderingServer.frame_post_draw
	result["released"]=tracked()
	check(fallback==0,"no fallback in live route")
	RenderingServer.viewport_set_measure_render_time(rid,false)
	print("ENGINE7_LIVE_SCALE ",JSON.stringify(result))
	return result
func run()->void:
	if DisplayServer.get_name()=="headless":quit(2);return
	set_physics_interpolation_enabled(false)
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_NO_FOCUS,true)
	Engine.max_fps=60
	viewport=SubViewport.new();viewport.world_2d=World2D.new();viewport.size=Vector2i(2560,1440);viewport.transparent_bg=true;viewport.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	canvas=Node2D.new();viewport.add_child(canvas);canvas.scale=Vector2.ONE*.4
	for atlas:Texture2D in preload("res://battlefield/army/engine6_campaign.gd").ATLASES:
		body_atlases.append(atlas);sizes.append(atlas.get_size());atlases.append(atlas.get_rid())
	atlases.append(BulletField.projectile_atlas().get_rid())
	ring_assets=rings.native_assets()
	for count in [1000,2000,5000]:
		var ref:Dictionary
		var gpu:Dictionary
		if count==2000:
			gpu=await run_mode(count,true)
			ref=await run_mode(count,false)
		else:
			ref=await run_mode(count,false)
			gpu=await run_mode(count,true)
		if not check(not ref.is_empty() and not gpu.is_empty(),"both runs"):continue
		check(ref.checksums==gpu.checksums and ref.checksums.size()==MEASURE,"matched actual tick sequence")
		check(gpu.counter_delta.projectile_page_builds==0 and gpu.counter_delta.projectile_quad_builds==0 and gpu.counter_delta.projectile_quad_reuses>0,"quad topology retained across actual projectile churn")
		check(gpu.counter_delta.air_page_builds==0 and gpu.counter_delta.air_triangle_builds==0 and gpu.counter_delta.air_triangle_uploads==MEASURE,"immutable air triangle mesh across changing ticks")
		live_results.append({"count":count,"reference":ref,"candidate":gpu,"matched":ref.checksums==gpu.checksums})
	check(live_results.size()==3,"all matched scales")
	viewport.free()
	var file:=FileAccess.open("user://engine7_live_scale_probe.json",FileAccess.WRITE)
	if file==null:quit(1);return
	file.store_string(JSON.stringify({"complete":failures==0 and live_results.size()==3,"checks":checks,"failures":failures,"samples":live_results,"fps_certified":false,"fps_cap":60,"warm_ticks":WARM,"measured_ticks":MEASURE,"frames_per_tick":2,"timing_scope":"deterministic bounded actual simulation ticks, separate host lifetime, 60Hz cap; not uncapped live game FPS or raster certification"}));file.close()
	print("ENGINE7_LIVE_SCALE_CHECK checks=",checks," failures=",failures)
	quit(int(failures>0))

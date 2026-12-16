
extends "res://tests/engine7_live_scale_probe.gd"
# Same viewport and assets, independent native hosts and composition roots.
# Warm all scales once, then require identical post-release GPU accounting
# for repeated identical workloads. This is not driver/process RSS proof.
const COUNTS=[1000,2000,5000]
const CYCLES=3
var lifecycle_samples:Array=[]
func settle(frames:int=8)->void:
	for j in frames:await RenderingServer.frame_post_draw
func released_layers()->bool:
	return h.call("engine7_air_statistics").snapshot_tick==-1 and h.call("engine7_air_statistics").fixed_cache_entries==0 and h.call("engine7_underlay_statistics").tick==-1 and h.call("engine7_underlay_statistics").protected_cache_rows==0 and h.call("engine7_ring_statistics").tick==-1 and h.call("engine7_warning_statistics").snapshot_tick==-1 and h.call("engine7_projectile_statistics").tick==-1 and h.call("engine7_info_statistics").tick==-1
func visit(count:int,cycle:int)->Dictionary:
	canvas.show()
	await settle()
	var baseline:=tracked()
	if not setup_scale(count):return {}
	if not prepare_live(count,true):
		h.shutdown();h=null
		return {}
	var old_host:WeakRef=weakref(h)
	var old_root:WeakRef=weakref(composition)
	var old_body:WeakRef=weakref(composition._body)
	var checksums:Array=[]
	for k in 8:
		tick(1)
		var checksum:String=h.statistics().checksum
		for f in [.25,.75]:
			check(composition.present(f,SCALE_FIELD),"resident admitted")
			await RenderingServer.frame_post_draw
		check(h.statistics().checksum==checksum,"presentation unchanged")
		checksums.append(checksum)
	var active_memory:=tracked()
	var fallback_count:=composition.fallback_frames
	check(composition.accepted_frames==16 and fallback_count==0,"all frames admitted")
	var stats:Dictionary=h.call("engine7_air_statistics")
	check(stats.fixed_cache_entries>0 and stats.fixed_rows>0,"actual fixed cache exercised")
	var implicit:=cycle%2==1
	if implicit:
		composition.free();composition=null
	else:
		composition.release(false)
		check(not composition.active and composition._host==null and composition._body==null,"explicit root release")
		composition.free();composition=null
	var layers_ok:=released_layers()
	check(layers_ok,"all six resident layers and caches released")
	h.shutdown();h=null
	canvas.show()
	await settle(12)
	var weak_ok:=old_root.get_ref()==null and old_body.get_ref()==null and old_host.get_ref()==null
	check(weak_ok,"old root, body and host freed")
	var released:=tracked()
	var sample:={"count":count,"cycle":cycle,"implicit":implicit,"baseline":baseline,"active":active_memory,"released":released,"checksums":checksums,"fallbacks":fallback_count,"layers_released":layers_ok,"owners_released":weak_ok}
	print("ENGINE7_LIFETIME ",JSON.stringify(sample))
	return sample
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
	var reference:Dictionary={}
	var post_warm:Dictionary={}
	for cycle in CYCLES:
		for count:int in COUNTS:
			var result:=await visit(count,cycle)
			if not check(not result.is_empty(),"completed visit"):continue
			lifecycle_samples.append(result)
			if cycle==0:reference[count]=result.checksums
			else:check(result.checksums==reference.get(count,[]),"deterministic independent host")
			if cycle>0:check(result.released==result.baseline,"return to warmed GPU baseline "+str(count))
			if cycle==1:post_warm[count]=result.released
			if cycle==2:check(result.released==post_warm.get(count,{}),"post-warm repeated GPU accounting "+str(count))
	check(lifecycle_samples.size()==COUNTS.size()*CYCLES,"all nine visits")
	viewport.free()
	var data:=JSON.stringify({"complete":failures==0,"checks":checks,"failures":failures,"samples":lifecycle_samples,"fps_certified":false,"production_activated":false,"memory_scope":"Godot tracked video/texture/buffer; no driver RSS or long-duration leak certification"})
	var file:=FileAccess.open("user://engine7_lifecycle_probe.json",FileAccess.WRITE)
	if file==null or data.to_utf8_buffer().size()>32768:quit(1);return
	file.store_string(data);file.close()
	print("ENGINE7_LIFECYCLE checks=",checks," failures=",failures)
	quit(int(failures>0))

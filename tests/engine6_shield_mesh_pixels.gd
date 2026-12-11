extends "res://tests/engine6_native_shield_render_test.gd"
var cache_checked:=false

func frame(f: Fixture,native: bool) -> Image:
	BarrierCastFx.use_native_impact_commands=true
	BarrierCastFx.use_impact_meshes=native
	f.queue_redraw()
	for i in 3:
		await process_frame
		await RenderingServer.frame_post_draw
	if native and not cache_checked:
		cache_checked=true
		check(BarrierCastFx.impact_meshes_available(),"validated engine uses mesh path")
		check(BarrierCastFx._impact_fill_mesh!=null and BarrierCastFx._impact_rim_mesh!=null,"both retained meshes built")
		if BarrierCastFx._impact_rim_mesh!=null:
			check(BarrierCastFx._impact_rim_mesh.surface_get_array_len(0)==42,"42 AA vertices")
	return root.get_texture().get_image()

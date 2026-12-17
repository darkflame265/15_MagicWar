extends SceneTree
# Bounded actual arena screenshot; candidate texture is never activated by this probe.
const Corridor=preload("res://battlefield/reaper_corridor.gd")
func _initialize()->void:run.call_deferred()
func run()->void:
	if DisplayServer.get_name()=="headless":quit(2);return
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_NO_FOCUS,true)
	Engine.max_fps=30
	var a=load("res://battlefield/arena.tscn").instantiate()
	root.add_child(a)
	a.set_physics_process(false)
	a.unlocks.saves_enabled=false
	if a._reaper_corridor==null:quit(3);return
	var args:=OS.get_cmdline_user_args()
	var c=a._reaper_corridor
	a._finish_reaper_opening()
	var prior:Texture2D=c.background_obstacles.floor
	if not args.is_empty():
		var im:=Image.load_from_file(args[0])
		if im==null or im.is_empty() or im.get_size()!=Vector2i(2240,720):quit(4);return
		c.background_obstacles.floor=ImageTexture.create_from_image(im)
		var keys: Array[String]=["wall_segment","pillar","soul_brazier","seal_crystal","east_portal_frame"]
		if args.size()!=1 and args.size()!=6:quit(6);return
		if args.size()==6:
			for i in keys.size():
				var prop:=Image.load_from_file(args[i+1])
				if prop==null or prop.is_empty():quit(7);return
				c.prop_art[keys[i]]=ImageTexture.create_from_image(prop)
	for i in 3:
		var point:Vector2=[Corridor.START,Vector2(1320,360),Vector2(1950,360)][i]
		a.bodies[0]=point
		a.old_player=point
		if i==2:
			for j in 3:c.apply_hit(BattleWeapons.VOLLEY_BOLT_DAMAGE,a.barriers.clock,a.barriers)
		a._reset_camera_view(point)
		for frame in 4:await process_frame
		await RenderingServer.frame_post_draw
		var shot:=root.get_texture().get_image()
		if shot==null or shot.is_empty() or shot.save_png("user://reaper_corridor_art_%d.png"%i)!=OK:quit(5);return
		print("REAPER_ART_CAPTURE ",ProjectSettings.globalize_path("user://reaper_corridor_art_%d.png"%i))
	c.background_obstacles.floor=prior
	a.free()
	quit(0)

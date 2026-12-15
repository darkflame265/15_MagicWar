extends "res://tests/engine6_run_progression_test.gd"
const Z=preload("res://battlefield/stage_exit_zone.gd")
const LOC=DevelopmentMapMenu.Location
var canvas:=Node2D.new()
var draw_count:=0
func draw_probe():
	a._draw_stage_exit_zones(canvas)
	draw_count+=1
# The draw fixture disables _process, so moving the player alone
# leaves the actual camera stale. Test label submission inside the view.
func place_observer(point:Vector2)->void:
	a.bodies[0]=point
	a.camera.position=a._bounded_camera_center(point)
	a.camera.force_update_scroll()
	check(a._view_bounds().grow(48.0).has_point(point),"observer in camera view")

func idle_atlas_check():
	var atlas:Texture2D=Z.VORTEX
	var im:=atlas.get_image()
	var seen:Dictionary={}
	for i in Z.IDLE_FRAMES:
		var t:float=(i+.25)/Z.IDLE_RATE
		var r:=Z.idle_region(t)
		check(r.size==Z.VORTEX_SOURCE.size and Rect2(Vector2.ZERO,Vector2(atlas.get_size())).encloses(r),"atlas region in bounds")
		check(Z.idle_frame(t)==i,"clock selects exact frame")
		var frame:=im.get_region(Rect2i(r))
		seen[hash(frame.get_data())]=true
		check(frame.detect_alpha()!=Image.ALPHA_NONE,"animated frame transparency")
		# Animation is clipped to the interior, not the frame.
		var edge_ok:=true
		for p in [Vector2i.ZERO,Vector2i(frame.get_width()-1,0),Vector2i(0,frame.get_height()-1),frame.get_size()-Vector2i.ONE]:
			edge_ok=edge_ok and frame.get_pixelv(p).a<.01
		check(edge_ok,"vortex corners transparent")
	check(seen.size()==Z.IDLE_FRAMES,"all 120 frames distinct")
	check(Z.idle_region(.001)==Z.idle_region(2.001),"two second loop repeats")
	check(Z.idle_region(1.25)==Z.idle_region(1.25),"same simulation clock same frame")
	var r:=Z.idle_region(0)
	check(im.get_pixel(int(r.position.x)-1,int(r.position.y)-1).a==0.0,"transparent atlas gutter")
	for phase in [Z.Phase.CLOSED_IDLE,Z.Phase.OPENING]:
		for observer in [Vector2.ZERO,Vector2(145,0),Vector2.INF]:
			check(Z.label_opacity(phase,observer,Vector2.ZERO)==0.0,"locked labels hidden at every distance")
	for phase in [Z.Phase.OPEN_IDLE,Z.Phase.ENTER_REACT]:
		check(Z.label_opacity(phase,Vector2.ZERO,Vector2.ZERO)==1.0,"near open label")
		check(Z.label_opacity(phase,Vector2(200,0),Vector2.ZERO)==0.0,"far open label hidden")
		check(Z.label_opacity(phase,Vector2(145,0),Vector2.ZERO)>0.0 and Z.label_opacity(phase,Vector2(145,0),Vector2.ZERO)<1.0,"open label proximity fade")
	check(Z.visual_visible(Rect2(10,20,100,140),Rect2(0,0,40,40)),"visible portal retained")
	check(Z.visual_visible(Rect2(10,20,100,140),Rect2(-30,-30,20,20)),"conservative edge margin")
	check(not Z.visual_visible(Rect2(10,20,100,140),Rect2(500,500,20,20)),"offscreen portal excluded")
	check(Z.visual_visible(Rect2(10,20,100,140),Rect2()),"default test view unrestricted")

func run():
	if DisplayServer.get_name()!="headless":quit(2);return
	check(Z.phase(false,-1.0)==Z.Phase.CLOSED_IDLE,"preclear closed")
	check(Z.phase(false,0.0)==Z.Phase.OPENING,"clear begins")
	check(Z.phase(true,.79)==Z.Phase.OPENING,"opening still locked")
	check(Z.phase(false,4.0)==Z.Phase.OPENING,"physical gate remains locked")
	check(Z.phase(true,.8)==Z.Phase.OPEN_IDLE,"open after animation")
	check(Z.phase(true,1.0,.3)==Z.Phase.ENTER_REACT,"entry feedback")
	check(Z.phase(true,1.0,0)==Z.Phase.OPEN_IDLE,"exit resets response")
	check(Z.opening_fraction(-1,false)==0.0 and Z.opening_fraction(.4,true)==.5 and Z.opening_fraction(4,true)==1.0,"opening timing")
	check(Z.DOOR.get_size()==Vector2(96,146) and Z.SEAL.get_size()==Vector2(96,50),"distinct open and closed artwork")
	var g:=Z.new().portal_geometry(Vector2(1380,720),Z.EXCHANGE_RADIUS)
	var inner:Rect2=g.inner
	var bounds:Rect2=g.bounds
	check(bounds.encloses(inner),"interior overlay inside fixed arch")
	check(is_equal_approx(inner.size.x/bounds.size.x,52.0/96.0),"interior width correct")
	check(is_equal_approx(inner.size.y/bounds.size.y,87.0/146.0),"interior height correct")
	idle_atlas_check()
	a=load("res://battlefield/arena.tscn").instantiate()
	root.add_child(a)
	a.set_process(false)
	a.set_physics_process(false)
	a.unlocks.saves_enabled=false
	a._development_maps._campaign_ai.select(5)
	a._development_maps._campaign_record.button_pressed=false
	root.add_child(canvas)
	canvas.draw.connect(draw_probe)
	for loc in [LOC.FOREST_PATH,LOC.VILLAGE_ENTRANCE,LOC.VILLAGE_A,LOC.LORD_GATE,LOC.LORD_COURTYARD,LOC.LORD_HALL,LOC.LORD_DUEL]:
		a._start_development_map(loc)
		var zones:Array[Rect2]=a._stage_exit_regions(true)
		var is_boss:bool=loc==LOC.LORD_DUEL
		check(zones.size()==(0 if is_boss else 1),"closed marker count "+str(loc))
		check(a._stage_exit_regions().is_empty() and not a._exchange_portal_available(),"no entry before clear "+str(loc))
		check(a._exchange_portal_present()==(loc==LOC.LORD_HALL),"only preboss exchange marker")
		if not zones.is_empty():check(a._forward_destination(0)==(Z.Destination.BOSS if loc==LOC.LORD_HALL else Z.Destination.BATTLE),"destination type before clear")
		var before:int=draw_count
		canvas.queue_redraw()
		await process_frame
		await process_frame
		check(draw_count>before,"actual closed draw path "+str(loc))
		if not zones.is_empty():
			var save:Vector2=a.bodies[0]
			a.bodies[0]=zones[0].get_center()
			check(not a._advance_stage_exit(2.0) and a._exit_zone.active_index==-1,"closed forward rejects dwell")
			a.bodies[0]=save
	a._start_development_map(LOC.LORD_HALL)
	var map:BattleStage=a._entry_map()
	var marker:Array[Rect2]=a._stage_exit_regions(true)
	var portal:Vector2=a.EXCHANGE_PORTAL_CENTER
	var cash:int=a._souls.balance
	var visits:int=a.run_items.visits.size()
	var before_draw:int=draw_count
	canvas.queue_redraw()
	await process_frame
	await process_frame
	check(draw_count>before_draw and a.run_items.visits.size()==visits and a._souls.balance==cash,"closed drawing has no reward side effects")
	a.bodies[0]=portal
	check(not a._advance_stage_exit(1.0) and not a.exchange_room.visible and not a.run_exchange.visible,"closed exchange rejects dwell")
	# Real common draw path near both closed markers: cache remains empty,
	# proving that neither closed label is measured/submitted.
	a._exit_zone._label_cache.clear()
	for p in [marker[0].get_center(),portal]:
		place_observer(p)
		canvas.queue_redraw()
		await process_frame
		await process_frame
		check(a._exit_zone._label_cache.is_empty(),"actual closed draw no text")

	a.bodies[0]=a.village.entry_point
	a.old_player=a.bodies[0]
	a.player_hp=10000
	a.player_target.max_hp=10000
	a._begin_entry_combat()
	for i in 720:
		if is_instance_valid(a._engine6) or a._engine6_failed:break
		a._physics_process(1.0/60)
	if check(is_instance_valid(a._engine6),"actual native combat"):
		check(a._stage_exit_regions(true)==marker and a._stage_exit_regions().is_empty() and a._exchange_portal_present(),"closed during native fight")
		for u in a._engine6.records:
			if u.team==1:a._engine6.host.queue_command(1,a._engine6.ids_by_unit[u],100000,Vector2.RIGHT)
		for i in 720:
			a._physics_process(1.0/60)
			if map.cleared:break
		check(map.cleared and not is_instance_valid(a._engine6),"actual clear triggers opening")
		check(a._exit_clear_age()<Z.OPEN_TIME and Z.phase(false,a._exit_clear_age())==Z.Phase.OPENING,"opening starts from actual clock")
		check(a._stage_exit_regions().is_empty() and not a._exchange_portal_available(),"opening blocks both exits")
		var saved:Vector2=a.bodies[0]
		for p in [marker[0].get_center(),portal]:
			a.bodies[0]=p
			check(not a._advance_stage_exit(2.0) and a._exit_zone.active_index==-1 and not a.run_exchange.visible,"cannot skip opening with dwell")
		a.bodies[0]=saved
		a.old_player=saved
		var frozen:float=a._exit_clear_age()
		a._open_pause_menu()
		for i in 60:a._physics_process(1.0/60)
		check(is_equal_approx(a._exit_clear_age(),frozen),"pause freezes opening")
		a._close_pause_menu()
		for i in 24:a._physics_process(1.0/60)
		check(a._stage_exit_regions().is_empty() and not a._exchange_portal_available(),"halfway opening still locked")
		a._exit_zone._label_cache.clear()
		place_observer(portal)
		canvas.queue_redraw()
		await process_frame
		await process_frame
		check(a._exit_zone._label_cache.is_empty(),"actual opening draw no text")
		a.bodies[0]=saved
		a.old_player=saved

		canvas.queue_redraw()
		await process_frame
		await process_frame
		for i in 60:a._physics_process(1.0/60)
		check(a._stage_exit_regions()==marker and a._exchange_portal_available(),"same anchors open after clear")
		a._exit_zone._label_cache.clear()
		place_observer(portal)
		canvas.queue_redraw()
		await process_frame
		await process_frame
		check(not a._exit_zone._label_cache.is_empty(),"actual open draw near label")

		a.bodies[0]=portal
		check(not a._advance_stage_exit(.15) and a._exit_zone.active_index==marker.size(),"entry reaction after open")
		check(Z.phase(true,a._exit_clear_age(),a._exit_zone.elapsed/Z.DWELL)==Z.Phase.ENTER_REACT,"entry phase")
		a.bodies[0]=portal-Vector2(250,0)
		check(not a._advance_stage_exit(.15) and a._exit_zone.active_index==-1,"leave cancels entry")
		a.bodies[0]=portal
		check(not a._advance_stage_exit(.26) and a.run_exchange.visible,"reward remains first")
		a._close_run_exchange()
		check(a._advance_stage_exit(.26) and a.exchange_room.visible,"same automatic exchange entry")
		a.exchange_room.point=a.exchange_room.POINTS.exit
		a.exchange_room._input(key(KEY_G))
		check(a.field_boss!=null and a._stage_exit_regions(true).is_empty(),"boss arrival no phantom exit")
	a._start_development_map(LOC.LORD_HALL,true)
	check(not a._exchange_portal_present() and not a._exchange_portal_available(),"explicit measurement fixture no shop marker")
	a._start_development_map(LOC.LORD_HALL)
	check(a._exit_clear_age()<0 and a._stage_exit_regions().is_empty() and a._stage_exit_regions(true)==marker,"restart closes at same anchors")
	canvas.free()
	a.free()
	await process_frame
	print("PORTAL_ANIMATION checks=",checks," failures=",failures)
	quit(int(failures>0))

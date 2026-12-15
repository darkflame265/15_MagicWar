extends SceneTree
# Native state + real renderer acceptance, no legacy combat or injected visual timers.
const ROLE=BattalionBattle.Role
const FIELD=Rect2(0,0,900,700)
var checks:=0
var failures:=0
var rendered:=false
var viewport: SubViewport
var canvas: Node2D
var h: IndependentBattleHost
var atlases: Array[RID]=[]
func _initialize() -> void:run.call_deferred()
func check(ok: bool,label: String) -> bool:
	checks+=1
	if not ok:
		failures+=1
		printerr("FAIL ",label)
	return ok
func tick(n: int) -> void:
	for i in n:
		h.request_tick()
		h.campaign_sync()
func setup(points: PackedVector2Array,meta: PackedFloat64Array) -> bool:
	h=IndependentBattleHost.new()
	var ids:=PackedInt64Array()
	var faces:=PackedVector2Array()
	for i in points.size():
		ids.append(i+1)
		faces.append(Vector2.RIGHT if i==0 else Vector2.LEFT)
	return check(h.setup(ids,points,faces,meta,FIELD,false,false,true,true),"native setup") and check(h.configure_render(canvas.get_canvas_item(),atlases),"native render configure")
func present(view:=FIELD) -> Dictionary:
	var checksum: String=h.statistics().checksum
	h.present(1.0,true,view)
	var stats: Dictionary=h.statistics()
	check(stats.checksum==checksum,"render is presentation only")
	return stats
func capture(label: String) -> Image:
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var im:=viewport.get_texture().get_image()
	check(im.save_png("user://engine6_unit_fx_"+label+".png")==OK,"capture "+label)
	# Compare exact cache with the original arc generator on this same snapshot.
	h.set_exact_arc_cache(false)
	var before: Dictionary=h.statistics()
	var reference:=present()
	if reference.fx_arc_calls>before.fx_arc_calls:
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		var original:=viewport.get_texture().get_image().get_data()
		h.set_exact_arc_cache(true)
		present()
		var cached:=present()
		check(cached.fx_arc_hits>reference.fx_arc_hits,"exact arc geometry reused "+label)
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		check(original==viewport.get_texture().get_image().get_data(),"exact arc pixels "+label)
		h.set_exact_arc_cache(false)
	# Same immutable snapshot, different fractions. A cache that bakes the
	# original world position into the pose must fail this comparison.
	for fraction in [.37,.83]:
		h.set_prepared_poses(false)
		h.present(fraction,true,FIELD)
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		var original:=viewport.get_texture().get_image().get_data()
		var before_pose: Dictionary=h.statistics()
		h.set_prepared_poses(true)
		h.present(.12,true,FIELD)
		h.present(fraction,true,FIELD)
		var after_pose: Dictionary=h.statistics()
		check(after_pose.fx_pose_reuses>before_pose.fx_pose_reuses,"prepared pose reused "+label)
		check(after_pose.checksum==before_pose.checksum,"prepared pose immutable "+label)
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		check(original==viewport.get_texture().get_image().get_data(),"prepared pose interpolation exact "+label)
	h.set_prepared_poses(false)
	present()
	return im
# The candidate uses exact packet equality, never a coarser time or position.
func underlay_pair(label: String) -> void:
	h.set_unit_underlay_retention(false)
	var first:=present()
	var im: PackedByteArray
	if rendered:
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		im=viewport.get_texture().get_image().get_data()
	h.set_unit_underlay_retention(true)
	var second:=present()
	check(second.fx_underlay_rebuilds==first.fx_underlay_rebuilds and second.fx_underlay_reuses==first.fx_underlay_reuses+1,label+" same packet retained")
	if rendered:
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		check(im==viewport.get_texture().get_image().get_data(),label+" exact retained pixels")
	h.set_unit_underlay_retention(false)
# Compare the unchanged exact command path with its direct reference.
func combat_layer_pair(label: String) -> void:
	# This historical test exercises the whole-layer candidate independently.
	h.set_local_info_retention(false)
	h.set_work_profiling(true)
	h.set_health_rect_trace(true)
	h.set_combat_layer_retention(false)
	var start: Dictionary=h.work_statistics()
	var reference:=present()
	var direct: Dictionary=h.work_statistics()
	var rects:=var_to_bytes(h.health_rect_trace())
	var image: PackedByteArray
	if rendered:
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		image=viewport.get_texture().get_image().get_data()
	h.set_combat_layer_retention(true)
	var warm:=present()
	var before: Dictionary=h.work_statistics()
	var retained:=present()
	var after: Dictionary=h.work_statistics()
	check(retained.fx_layer_reuses-warm.fx_layer_reuses==3,label+" all three exact layers retained")
	check(retained.fx_layer_commands_reused>warm.fx_layer_commands_reused,label+" nonempty commands retained")
	check(after.render_clears-before.render_clears==direct.render_clears-start.render_clears-3,label+" three redundant clears removed")
	check(after.render_draw_commands-before.render_draw_commands<direct.render_draw_commands-start.render_draw_commands,label+" fewer submitted commands")
	check(rects==var_to_bytes(h.health_rect_trace()) and retained.checksum==reference.checksum,label+" exact HP inputs and native checksum")
	print("COMBAT_LAYER_RETAIN ",label," draws ",direct.render_draw_commands-start.render_draw_commands," -> ",after.render_draw_commands-before.render_draw_commands," clears ",direct.render_clears-start.render_clears," -> ",after.render_clears-before.render_clears)
	if rendered:
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		check(image==viewport.get_texture().get_image().get_data(),label+" exact retained pixels")
	# Camera culling and interpolation must invalidate any changed commands.
	for view in [Rect2(0,0,1,1),FIELD]:
		h.present(.37,true,view)
		var candidate:=h.statistics()
		var candidate_rects:=var_to_bytes(h.health_rect_trace())
		var candidate_image: PackedByteArray
		if rendered:
			await RenderingServer.frame_post_draw
			await RenderingServer.frame_post_draw
			candidate_image=viewport.get_texture().get_image().get_data()
		h.set_combat_layer_retention(false)
		h.present(.37,true,view)
		var direct_state:=h.statistics()
		check(candidate_rects==var_to_bytes(h.health_rect_trace()) and candidate.checksum==direct_state.checksum,label+" changed view exact")
		check(candidate.fx_health_bars==direct_state.fx_health_bars and candidate.fx_cooldown_rings==direct_state.fx_cooldown_rings and candidate.fx_status_marks==direct_state.fx_status_marks,label+" changed view effect counts")
		if rendered:
			await RenderingServer.frame_post_draw
			await RenderingServer.frame_post_draw
			check(candidate_image==viewport.get_texture().get_image().get_data(),label+" changed view exact pixels")
		h.set_combat_layer_retention(true)
		present(view)
	h.set_health_rect_trace(false)
	h.set_work_profiling(false)
	present()
	await local_info_pair(label)

# Compare native local-coordinate HP/cooldown packets with the unchanged
# world-coordinate reference, including culling and toggling.
func local_info_pair(label: String) -> void:
	h.set_health_rect_trace(true)
	h.set_work_profiling(true)
	var views: Array=[FIELD,FIELD,Rect2(0,0,1,1),FIELD]
	var fractions: Array=[.17,.83,.37,1.0]
	var refs: Array=[]
	var images: Array=[]
	h.set_local_info_retention(false)
	for i in views.size():
		h.present(fractions[i],true,views[i])
		var st: Dictionary=h.statistics()
		refs.append([h.health_rect_trace(),st.fx_health_bars,st.fx_danger_bars,st.fx_cooldown_rings,st.fx_status_marks,st.checksum])
		if rendered:
			await RenderingServer.frame_post_draw
			await RenderingServer.frame_post_draw
			images.append(viewport.get_texture().get_image().get_data())
	h.set_local_info_retention(true)
	for i in views.size():
		h.present(fractions[i],true,views[i])
		var st: Dictionary=h.statistics()
		var actual: Array=h.health_rect_trace()
		var expected: Array=refs[i][0]
		var exact:=actual==expected
		if not exact:
			print("LOCAL_INFO_RECT_DIFF ",label," ",i," actual=",actual.slice(0,3)," expected=",expected.slice(0,3))
		check(exact,label+" local HP rectangle inputs exact "+str(i))
		check([st.fx_health_bars,st.fx_danger_bars,st.fx_cooldown_rings,st.fx_status_marks,st.checksum]==refs[i].slice(1),label+" local counts and checksum exact "+str(i))
		if rendered:
			await RenderingServer.frame_post_draw
			await RenderingServer.frame_post_draw
			check(images[i]==viewport.get_texture().get_image().get_data(),label+" local actual pixels exact "+str(i))
	var warm: Dictionary=h.statistics()
	h.present(1.0,true,FIELD)
	var after: Dictionary=h.statistics()
	check(after.fx_info_rebuilds==warm.fx_info_rebuilds and (after.fx_info_reuses>warm.fx_info_reuses if warm.fx_info_visible>0 else after.fx_info_visible==0),label+" local geometry retained or correctly absent")
	print("LOCAL_INFO_PAIR ",label," ",JSON.stringify({"created":after.fx_info_created,"visible":after.fx_info_visible,"rebuilds":after.fx_info_rebuilds,"reuses":after.fx_info_reuses,"moves":after.fx_info_moves}))
	h.set_local_info_retention(false)
	h.present(1.0,true,FIELD)
	check(h.statistics().fx_info_visible==0,label+" local items hidden on reference switch")
	if rendered:
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		check(images[-1]==viewport.get_texture().get_image().get_data(),label+" no stale local items")
	h.set_health_rect_trace(false)
	h.set_work_profiling(false)
	h.set_local_info_retention(true)
	present()

# Inspect actual ordered world-space commands, not an approximation of FX.
func fx_geometry_pair(label: String) -> void:
	h.set_local_info_retention(false)
	h.set_unit_underlay_retention(false)
	h.set_combat_layer_retention(true)
	h.set_fx_geometry_trace(true)
	for frac in [.17,.83]:
		h.set_fx_geometry(false)
		h.present(frac,true,FIELD)
		var old: Array=h.fx_geometry_trace()
		var ref: Dictionary=h.statistics()
		h.set_fx_geometry(true)
		h.present(frac,true,FIELD)
		var fresh: Array=h.fx_geometry_trace()
		check(old==fresh,label+" exact ordered FX inputs "+str(frac))
		check(old[1][0] and old[2][0],label+" tracked overlay and warning "+str(frac))
		var st: Dictionary=h.statistics()
		for key in ["checksum","fx_status_marks","fx_heal_beams","fx_heal_bursts","fx_mage_charges","fx_priest_casts","fx_giant_sweep","fx_fall_dust","fx_rise"]:
			check(ref[key]==st[key],label+" exact "+key)
	h.set_fx_geometry_trace(false)
	# The no-allocation fast path is only enabled with trace OFF.
	h.set_fx_geometry(false)
	h.present(.83,true,FIELD)
	var previous: Array=h.fx_geometry_trace()
	h.set_fx_geometry(true)
	h.present(.83,true,FIELD)
	check(previous==h.fx_geometry_trace(),label+" exact retained prefix without temporary arrays")
	h.set_local_info_retention(true)
	h.set_fx_geometry(true)

func fx_moving_cost() -> void:
	var points:=PackedVector2Array()
	var meta:=PackedFloat64Array()
	for i in 64:
		var enemy:=i>=32
		var j:=i%32
		points.append(Vector2((480 if enemy else 100)+(j%8)*24,220+floori(float(j)/8)*27))
		meta.append_array(PackedFloat64Array([1 if enemy else 0,ROLE.RANGED if enemy else ROLE.SHIELD,i,0,0 if enemy else 1,10000,14,10000,1,1]))
	if not setup(points,meta):return
	h.campaign_player_init(Vector2(390,300),10000,14)
	h.configure_terrain(PackedVector2Array(),true,true,true)
	h.set_work_profiling(true)
	var totals: Array=[{},{}]
	var status_peak:=0
	for t in 90:
		if t in [0,35]:
			check(h.campaign_lightning_field(Vector2(565,260)),"actual dense lightning")
		tick(1)
		for k in 2:
			var mode: int=(k+t+int("--reverse-order" in OS.get_cmdline_user_args()))%2
			h.set_fx_geometry(mode==1)
			h.present(0.0,true,FIELD)
			var before: Dictionary=h.work_statistics()
			var geom: Dictionary=h.fx_geometry_statistics()
			var marks:=0
			for f in [.25,.5,.75,1.0]:
				h.present(f,true,FIELD)
				var st: Dictionary=h.statistics()
				marks+=int(st.fx_status_marks)
				status_peak=maxi(status_peak,int(st.fx_status_marks))
			var after: Dictionary=h.work_statistics()
			var g: Dictionary=h.fx_geometry_statistics()
			for key in ["present_cycles","present_cycle_samples","render_draw_commands","render_clears","render_polyline_points"]:
				totals[mode][key]=int(totals[mode].get(key,0))+int(after[key])-int(before[key])
			for key in geom:
				totals[mode][key]=int(totals[mode].get(key,0))+int(g[key])-int(geom[key])
			totals[mode]["status_marks"]=int(totals[mode].get("status_marks",0))+marks
		if t%15==0:fx_geometry_pair("moving stun "+str(t))
	check(status_peak>4,"dense real stun coverage")
	check(totals[0].status_marks==totals[1].status_marks,"moving status totals exact")
	check(totals[0].render_draw_commands==totals[1].render_draw_commands,"moving submission totals exact")
	check(totals[0].present_cycle_samples==360 and totals[1].present_cycle_samples==360,"paired presentation timing coverage")
	print("FX_GEOMETRY_COST ",JSON.stringify({"label":"dense_stun","peak_status":status_peak,"reference":totals[0],"candidate":totals[1]}))
	h.shutdown()

func fx_continuous_cost() -> void:
	# Same native authored unit inputs, independent presentation state.
	# Time EVERY present, including changed geometry on the first fraction.
	var points:=PackedVector2Array()
	var meta:=PackedFloat64Array()
	for i in 64:
		var enemy:=i>=32
		var j:=i%32
		var role: int=ROLE.RANGED if enemy else ROLE.SHIELD
		if j>=28:role=ROLE.CLERIC
		elif j>=24:role=ROLE.MAGE
		points.append(Vector2((480 if enemy else 100)+(j%8)*24,220+floori(float(j)/8)*27))
		meta.append_array(PackedFloat64Array([1 if enemy else 0,role,i,0,0 if enemy else 1,10000,14,10000,1,1]))
	var hosts: Array=[]
	for mode in 2:
		if not setup(points,meta):return
		check(h.fx_geometry_enabled(),"default FX geometry active")
		h.set_fx_geometry(mode==1)
		h.campaign_player_init(Vector2(390,300),10000,14)
		h.configure_terrain(PackedVector2Array(),true,true,true)
		check(h.campaign_set_mage_projectiles(true),"continuous mage path")
		h.set_work_profiling(true)
		hosts.append(h)
	var status_peak:=0
	var marks: Array=[0,0]
	for t in 120:
		for k in 2:
			var mode: int=(k+t+int("--reverse-order" in OS.get_cmdline_user_args()))%2
			h=hosts[mode]
			if t in [0,35]:
				check(h.campaign_lightning_field(Vector2(565,260)),"continuous actual lightning")
			if t==0:
				for id in range(33,41):h.queue_command(1,id,200,Vector2.RIGHT)
			tick(1)
			for frac in [0.0,.25,.5,.75]:
				h.present(frac,true,FIELD)
				var st: Dictionary=h.statistics()
				marks[mode]+=int(st.fx_status_marks)
				status_peak=maxi(status_peak,int(st.fx_status_marks))
		check(hosts[0].statistics().checksum==hosts[1].statistics().checksum,"continuous simulation exact "+str(t))
	var totals: Array=[]
	for mode in 2:
		h=hosts[mode]
		var w: Dictionary=h.work_statistics()
		var g: Dictionary=h.fx_geometry_statistics()
		var row: Dictionary=g.duplicate()
		for key in ["present_cycles","present_cycle_samples","render_draw_commands","render_clears","render_polyline_points"]:row[key]=w[key]
		row["status_marks"]=marks[mode]
		totals.append(row)
	for key in ["status_marks","present_cycle_samples","render_draw_commands","render_clears","render_polyline_points"]:
		check(totals[0][key]==totals[1][key],"continuous exact "+key)
	check(status_peak>4 and totals[0].render_draw_commands>0,"continuous moving and status coverage")
	check(totals[0].present_cycle_samples==480 and totals[1].present_cycle_samples==480,"continuous all frames sampled")
	check(totals[1].path_array_reuses>0,"continuous actual path arrays avoided")
	print("FX_GEOMETRY_CONTINUOUS ",JSON.stringify({"label":"continuous_mixed","peak_status":status_peak,"reference":totals[0],"candidate":totals[1]}))
	for host in hosts:host.shutdown()

func palette_count(im: Image,center: Vector2,radius: int,jade: bool) -> int:
	var count:=0
	for y in range(maxi(0,int(center.y)-radius),mini(im.get_height(),int(center.y)+radius+1)):
		for x in range(maxi(0,int(center.x)-radius),mini(im.get_width(),int(center.x)+radius+1)):
			var c:=im.get_pixel(x,y)
			if jade:
				count+=int(c.g>.72 and c.b>.50 and c.g>c.r+.14)
			else:
				count+=int(c.r>.80 and c.g>.60 and c.b>.30 and c.r>c.g+.045 and c.g>c.b+.12)
	return count
func royal_cleric() -> void:
	if not setup(PackedVector2Array([Vector2(200,300),Vector2(360,300)]),PackedFloat64Array([1,ROLE.CLERIC,0,0,0,100,14,100,1,1,1,ROLE.RANGED,1,0,0,100,14,98,1,1])):return
	tick(25)
	var state:=h.campaign_support_visual(1)
	check(state.size()==10 and state[4]==2 and not state[2],"staff windup with actual patient")
	check(present().fx_heal_beams==0,"no beam before windup")
	tick(20)
	state=h.campaign_support_visual(1)
	check(state[2] and state[4]==2 and not state[3],"actual connected treatment")
	check(present().fx_heal_beams==1,"one native gold beam")
	await combat_layer_pair("cleric beam and cooldown")
	fx_geometry_pair("cleric beam")
	if rendered:
		var im:=await capture("gold_beam")
		var p: Vector2=h.campaign_unit(1)[1]
		var q: Vector2=h.campaign_unit(2)[1]
		check(palette_count(im,p.lerp(q,.5),20,false)>4,"visible gold beam midspan")
		check(palette_count(im,p.lerp(q,.5),12,true)==0,"no old green beam midspan")
	tick(40)
	state=h.campaign_support_visual(1)
	check(h.campaign_unit(2)[4]==100.0 and state[0]<=state[5] and not state[2],"full heal does not start a cooldown")
	var stats:=present()
	check(stats.fx_cooldown_rings==0 and stats.fx_heal_beams==0,"completed basic heal has no cooldown ring")
	check(stats.fx_heal_bursts==1,"heal completion burst")
	fx_geometry_pair("heal completion")
	if rendered:await capture("gold_heal_completion")
	tick(200)
	check(present().fx_cooldown_rings==0 and h.statistics().fx_heal_bursts==0,"cooldown and burst expire")
	h.shutdown()
func priest_escape_fx() -> void:
	if not setup(PackedVector2Array([Vector2(300,300),Vector2(540,300)]),PackedFloat64Array([1,ROLE.CLERIC,0,0,0,100,14,100,1,1,1,ROLE.RANGED,1,0,0,100,14,98,1,1])):return
	h.campaign_player_init(Vector2(100,300),100,14)
	h.queue_command(1,1,10,Vector2.RIGHT)
	tick(1)
	var state:=h.campaign_support_visual(1)
	check(state[6]>state[5] and h.campaign_unit(1)[4]==100.0,"escape actual ready deadline")
	check(present().fx_cooldown_rings==1,"escape displays gold special cooldown ring")
	await local_info_pair("priest escape cooldown")
	if rendered:await capture("priest_escape")
	h.shutdown()

func grave_priest() -> void:
	if not setup(PackedVector2Array([Vector2(200,300),Vector2(300,300),Vector2(260,360),Vector2(200,420)]),PackedFloat64Array([0,ROLE.CLERIC,0,0,1,100,14,100,1,1,0,ROLE.SKELETON,1,0,1,10,14,10,1,1,0,ROLE.SHIELD,2,0,0,10,14,10,1,1,0,ROLE.SKELETON,3,0,1,10,14,0,0,1])):return
	h.campaign_player_init(Vector2(300,300),30,14)
	h.queue_command(1,2,100,Vector2.RIGHT)
	h.queue_command(1,3,100,Vector2.RIGHT)
	tick(45)
	var state:=h.campaign_support_visual(1)
	check(state[4]==2 and state[1]>state[5],"grave priest actual windup")
	check(present().fx_priest_casts==1 and h.statistics().fx_heal_beams==0,"jade resurrection distinct from healing")
	fx_geometry_pair("priest cast")
	if rendered:await capture("priest_cast")
	for i in 25:
		if h.campaign_unit(2)[4]>0.0:break
		tick(1)
	state=h.campaign_support_visual(1)
	check(absf(state[0]-state[5]-1.0)<.002 and h.campaign_unit(2)[4]==10.0,"resurrection starts one-second cooldown")
	check(present().fx_cooldown_rings==1 and h.statistics().fx_priest_casts==0,"jade cooldown")
	fx_geometry_pair("priest rise and cooldown")
	if rendered:
		var im:=await capture("priest_cooldown")
		check(palette_count(im,h.campaign_unit(1)[1]+Vector2(0,-32),9,true)>0,"visible jade overhead cooldown")
	h.shutdown()
func mage() -> void:
	if not setup(PackedVector2Array([Vector2(200,300)]),PackedFloat64Array([1,ROLE.MAGE,0,0,0,100,14,100,1,1])):return
	h.campaign_player_init(Vector2(500,300),100,14)
	# The canonical campaign explicitly enables projectile barrages; this
	# isolated host must do the same to exercise the current spell, not ward.
	h.configure_terrain(PackedVector2Array(),true,true,true)
	check(h.campaign_set_mage_projectiles(true),"current mage projectiles enabled")
	tick(1)
	check(present().fx_cooldown_rings>0,"actual initial mage cooldown")
	check(h.statistics().fx_info_visible>0,"default native local info path active")
	await local_info_pair("mage initial cooldown")
	var windup:=false
	# Initial special cooldown is deterministically staggered by unit ID (2-10s).
	for i in 900:
		tick(1)
		if i%5==4 and is_finite(h.campaign_ranged_state(1)[3]) and present().fx_mage_charges==1:
			windup=true
			break
	check(windup,"native mage windup has crystal and spell effect")
	if windup:
		await combat_layer_pair("mage windup and warning")
		fx_geometry_pair("mage windup")
		if rendered:await capture("mage_charge")
	await underlay_pair("mage underlay")
	check(h.campaign_lightning_field(h.campaign_unit(1)[1]),"actual lightning field accepted")
	tick(1)
	check(present().fx_status_marks>0,"actual native stun visible")
	await combat_layer_pair("native stun and cooldown")
	fx_geometry_pair("mage stun")
	tick(61)
	check(present().fx_status_marks==0,"expired stun no stale commands")
	check(h.campaign_wards().is_empty(),"retired ward not restored")
	h.shutdown()
func slow_status() -> void:
	# Same actual arcane-sigil hit used by the native campaign regression.
	if not setup(PackedVector2Array([Vector2(220,300)]),PackedFloat64Array([1,ROLE.RANGED,0,0,0,100,14,100,1,1])):return
	h.campaign_player_init(Vector2(80,300),30,14)
	check(h.campaign_arcane_projectile(0,Vector2(180,300),Vector2(420,300),2,1280,1,false,FIELD,true),"sigil projectile accepted")
	tick(18)
	check(h.campaign_unit(1)[4]==98,"actual sigil damage unchanged")
	check(h.campaign_unit(1)[10]>h.frame_info().clock and present().fx_status_marks==1,"actual moving slow arc")
	fx_geometry_pair("moving slow arc")
	tick(30)
	check(present().fx_status_marks==0,"slow expires without stale geometry")
	h.shutdown()

func giant_and_transitions() -> void:
	if not setup(PackedVector2Array([Vector2(200,300),Vector2(560,300)]),PackedFloat64Array([0,ROLE.GIANT_SKELETON,0,0,1,80,26,80,1,1,1,ROLE.RANGED,1,0,0,100,14,100,1,1])):return
	h.campaign_lightning_field(Vector2(560,300))
	tick(12)
	check(present().fx_giant_walk==1,"distance-driven giant walking")
	if rendered:await capture("giant_walk")
	h.shutdown()
	# Same contact geometry as the existing giant combat regression; a moving
	# archer retreat in the walk fixture need not produce a melee strike.
	if not setup(PackedVector2Array([Vector2(400,300),Vector2(443,300),Vector2(444,323),Vector2(348,300)]),PackedFloat64Array([0,ROLE.GIANT_SKELETON,0,0,1,80,26,80,1,1,1,ROLE.RANGED,1,0,0,100,14,100,1,1,1,ROLE.RANGED,2,0,0,100,14,100,1,1,1,ROLE.RANGED,3,0,0,100,14,100,1,1])):return
	h.campaign_lightning_field(Vector2(400,300))
	tick(27)
	check(h.campaign_unit(2)[4]==98.0 and h.campaign_unit(3)[4]==98.0,"giant actual cone contact")
	tick(4)
	check(present().fx_giant_sweep==1,"giant visible sweep during contact")
	fx_geometry_pair("giant sweep")
	if rendered:await capture("giant_sweep")
	h.queue_command(1,1,1000,Vector2.RIGHT)
	tick(1)
	check(h.campaign_visual_state(1)==2 and present().fx_fall_dust>=1,"falling bone chips")
	fx_geometry_pair("fall dust")
	if rendered:await capture("giant_fall")
	tick(30)
	check(h.campaign_visual_state(1)==3 and present().fx_fall_dust==0,"grave without lingering fall FX")
	h.campaign_player_init(h.campaign_unit(1)[1]+Vector2(-100,0),100,14)
	check(h.campaign_raise(),"in-range raise command accepted")
	tick(12)
	check(h.campaign_visual_state(1)==4 and present().fx_rise==0,"E uses the violet landing instead of the priest underlay")
	if rendered:await capture("giant_rise")
	await underlay_pair("rise underlay")
	tick(26)
	check(h.campaign_visual_state(1)==1 and present().fx_rise==0,"active without lingering rise FX")
	h.shutdown()
func knight_dash_and_health() -> void:
	# The close-range thrust has priority. Spend it through actual ticks,
	# then induce a pursuit dash while the skill is on cooldown.
	if not setup(PackedVector2Array([Vector2(120,300)]),PackedFloat64Array([1,ROLE.KNIGHT,0,0,0,96,20,96,1,1])):return
	h.campaign_player_init(Vector2(170,300),1000,14)
	tick(61)
	check(h.frame_info().player_hp==990,"actual thrust before pursuit")
	var point:Vector2=h.campaign_unit(1)[1]
	h.campaign_player_body(point+Vector2(125,0),14,false)
	for i in 30:
		tick(1)
		if h.campaign_special_visual(1)[0]==5:break
	check(present().fx_dash_ghosts>0,"real native pursuit dash afterimages")
	check(h.campaign_presentation_revision()>=3,"updated presentation ABI")
	if rendered:await capture("knight_dash")
	await underlay_pair("dash underlay")
	h.queue_command(1,1,48,Vector2.RIGHT)
	tick(1)
	check(h.campaign_unit(1)[4]==48.0 and present().fx_health_bars>=1,"half-health knight normal HP bar")
	if rendered:await capture("knight_health")
	check(h.statistics().event_counts[20]==0,"retired passive never emits")
	h.shutdown()

func shield_and_danger() -> void:
	if not setup(PackedVector2Array([Vector2(180,300),Vector2(480,300)]),PackedFloat64Array([0,ROLE.SHIELD,0,0,1,100,14,100,1,1,0,ROLE.SHIELD,1,0,1,100,14,100,1,1])):return
	tick(1)
	var point: Vector2=h.campaign_unit(1)[1]
	h.set_campaign_shield_visual(point,96.0)
	check(present().fx_protected_marks==1,"only ally within actual shield gets mark")
	if rendered:await capture("protected_mark")
	await underlay_pair("protected mark underlay")
	fx_geometry_pair("shield mark")
	h.set_campaign_shield_visual(point,0.0)
	check(present().fx_protected_marks==0,"release removes marks")
	# Attacks from behind bypass the shieldman's directional guard.
	h.queue_command(1,1,10,Vector2.RIGHT)
	tick(1)
	check(h.campaign_unit(1)[4]==90.0 and present().fx_danger_bars==0,"small hit alone does not trigger danger")
	h.queue_command(1,1,10,Vector2.RIGHT)
	tick(1)
	check(h.campaign_unit(1)[4]==80.0 and present().fx_danger_bars==1,"20 percent burst triggers danger outline")
	if rendered:await capture("danger_bar")
	await combat_layer_pair("danger HP bar")
	tick(41)
	check(present().fx_danger_bars==0 and h.statistics().fx_health_bars==1,"danger expires before damage visibility")
	tick(60)
	check(present().fx_health_bars==0,"healthy wounded bar expires")
	h.campaign_unit_support(1,40,4,0)
	h.queue_command(1,1,15,Vector2.RIGHT)
	tick(1)
	check(h.campaign_unit(1)[4]==80.0 and present().fx_health_bars==0,"absorbed contact does not restart loss timer")
	h.shutdown()

func dense_combat_layers() -> void:
	var points:=PackedVector2Array()
	var meta:=PackedFloat64Array()
	for i in 64:
		points.append(Vector2(90+(i%8)*80,90+(i/8)*65))
		meta.append_array(PackedFloat64Array([0,ROLE.SHIELD,i,0,1,100,14,100,1,1]))
	if not setup(points,meta):return
	tick(1)
	for i in 64:h.queue_command(1,i+1,60,Vector2.RIGHT)
	tick(1)
	check(present().fx_health_bars==64,"64 visible damaged units")
	await combat_layer_pair("64 unit health overlays")
	h.shutdown()

func adaptive_pose_load() -> void:
	var points:=PackedVector2Array()
	var meta:=PackedFloat64Array()
	for i in 66:
		points.append(Vector2(90+(i%11)*60,90+(i/11)*60))
		meta.append_array(PackedFloat64Array([0,ROLE.SHIELD,i,0,1,100,14,100,1,1]))
	if not setup(points,meta):return
	tick(1)
	h.set_prepared_pose_policy(0)
	var reference:=present()
	check(reference.presented_bodies==66,"dense visible reference")
	var original: PackedByteArray
	if rendered:
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		original=viewport.get_texture().get_image().get_data()
	h.set_prepared_pose_policy(2)
	present()
	var retained:=present()
	check(retained.fx_pose_reuses-reference.fx_pose_reuses==66,"adaptive dense load reuses every pose")
	if rendered:
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		check(original==viewport.get_texture().get_image().get_data(),"adaptive dense exact pixels")
	var tiny:=Rect2(75,75,10,10)
	var culled:=present(tiny)
	check(culled.presented_bodies<64,"viewport drops below adaptive threshold")
	var next:=present(tiny)
	check(next.fx_pose_reuses==culled.fx_pose_reuses,"small visible load uses direct calculation")
	h.shutdown()

func work_measurement() -> void:
	if not setup(PackedVector2Array([Vector2(180,300),Vector2(250,300),Vector2(320,300)]),PackedFloat64Array([0,ROLE.SHIELD,0,0,1,100,14,100,1,1,0,ROLE.SHIELD,1,0,1,100,14,100,1,1,0,ROLE.SHIELD,2,0,1,100,14,100,1,1])):return
	var sizes:=PackedVector2Array()
	for atlas: Texture2D in preload("res://battlefield/army/engine6_campaign.gd").ATLASES:sizes.append(atlas.get_size())
	check(h.configure_body_batch(sizes),"instrumented body batch configure")
	tick(1)
	h.present(.5,true,FIELD,true)
	check(h.work_statistics().render_frames==0,"work profiling off by default")
	var original:=PackedByteArray()
	if rendered:
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		original=viewport.get_texture().get_image().get_data()
	var checksum: String=h.statistics().checksum
	h.set_work_profiling(true)
	h.present(.5,true,FIELD,true)
	var stats: Dictionary=h.work_statistics()
	check(h.statistics().checksum==checksum,"work instrumentation preserves simulation")
	check(stats.render_frames==1 and stats.present_samples==1,"real presentation counted")
	check(stats.render_triangle_arrays>0 and stats.render_triangle_vertices==12 and stats.render_triangle_indices==18,"actual triangle submission input counted")
	check(stats.present_cycle_samples==1 and stats.present_cycles>0,"native render thread cycles captured")
	if rendered:
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		check(original==viewport.get_texture().get_image().get_data(),"profiling on/off exact pixels")
	tick(1)
	var after: Dictionary=h.work_statistics()
	check(after.compute_samples==1 and after.publish_samples==1 and after.compute_cycle_samples==1,"real simulation clock coverage")
	h.set_work_profiling(false)
	h.present(.5,true,FIELD,true)
	check(h.work_statistics()==after,"disabled instrumentation stops accumulating")
	h.shutdown()

func rectangle_batch_pair() -> void:
	if not setup(PackedVector2Array([Vector2(180,300),Vector2(193,301),Vector2(320,300)]),PackedFloat64Array([0,ROLE.SHIELD,0,0,1,100,14,100,1,1,0,ROLE.SHIELD,1,0,1,100,14,100,1,1,0,ROLE.SHIELD,2,0,1,100,14,100,1,1])):return
	h.queue_command(1,1,25,Vector2.RIGHT)
	h.queue_command(1,2,55,Vector2.RIGHT)
	h.queue_command(1,3,75,Vector2.RIGHT)
	tick(1)
	h.set_local_info_retention(false)
	h.set_work_profiling(true)
	for fraction in [0.0,.37,.83,1.0]:
		h.set_overlay_rect_batch(false)
		var start: Dictionary=h.work_statistics()
		h.present(fraction,true,FIELD)
		var ref: Dictionary=h.work_statistics()
		var image: PackedByteArray
		if rendered:
			await RenderingServer.frame_post_draw
			await RenderingServer.frame_post_draw
			image=viewport.get_texture().get_image().get_data()
		h.set_overlay_rect_batch(true)
		h.present(fraction,true,FIELD)
		var candidate: Dictionary=h.work_statistics()
		check(ref.render_rects>start.render_rects and candidate.render_triangle_arrays>ref.render_triangle_arrays,"rect batch actually exercised")
		check(candidate.render_draw_commands-ref.render_draw_commands<ref.render_draw_commands-start.render_draw_commands,"fewer ordered rect commands")
		if rendered:
			await RenderingServer.frame_post_draw
			await RenderingServer.frame_post_draw
			var actual:=viewport.get_texture().get_image().get_data()
			var changed:=0
			var maximum:=0
			if image!=actual:
				for i in image.size():
					var diff:=absi(int(image[i])-int(actual[i]))
					changed+=int(diff>0)
					maximum=maxi(maximum,diff)
			print("RECT_BATCH_PIXELS fraction=",fraction," channels=",changed," max=",maximum)
			check(image==actual,"rect batch exact pixels")
	h.set_overlay_rect_batch(false)
	h.shutdown()

func lazy_ring_pair() -> void:
	if not setup(PackedVector2Array([Vector2(180,300),Vector2(250,300),Vector2(620,300)]),PackedFloat64Array([0,ROLE.SKELETON,0,0,1,20,14,20,1,1,0,ROLE.GIANT_SKELETON,1,0,1,80,26,80,1,1,1,ROLE.RANGED,2,0,0,100,14,100,1,1])):return
	var rings:=preload("res://ui/combat/troop_ring_batch.gd").new()
	check(h.configure_team_rings(rings.native_assets(),2,1,FIELD),"lazy ring configure")
	h.set_work_profiling(true)
	for step in [0,1,2,3]:
		if step==2:
			h.queue_command(1,1,1000,Vector2.RIGHT)
		tick(1)
		for fraction in [.23,.79]:
			h.set_lazy_ring_writes(false)
			var initial: Dictionary=h.statistics()
			h.present(fraction,true,FIELD)
			var reference: Dictionary=h.statistics()
			var image: PackedByteArray
			if rendered:
				await RenderingServer.frame_post_draw
				await RenderingServer.frame_post_draw
				image=viewport.get_texture().get_image().get_data()
			h.set_lazy_ring_writes(true)
			h.present(fraction,true,FIELD)
			var result: Dictionary=h.statistics()
			check(result.ring_component_tests-reference.ring_component_tests==(reference.ring_component_tests-initial.ring_component_tests)/2,"half exact ring component comparisons")
			check(result.ring_write_acquires==reference.ring_write_acquires and result.ring_uploads==reference.ring_uploads,"unchanged ring no writable pointer or upload")
			check(result.checksum==reference.checksum and result.ring_instances==reference.ring_instances,"same ring state")
			if rendered:
				await RenderingServer.frame_post_draw
				await RenderingServer.frame_post_draw
				check(image==viewport.get_texture().get_image().get_data(),"lazy ring exact pixels")
		# Change interpolation with candidate first, then compare reference.
		h.present(.41,true,FIELD)
		var candidate: Dictionary=h.statistics()
		var candidate_image: PackedByteArray
		if rendered:
			await RenderingServer.frame_post_draw
			await RenderingServer.frame_post_draw
			candidate_image=viewport.get_texture().get_image().get_data()
		h.set_lazy_ring_writes(false)
		h.present(.41,true,FIELD)
		check(h.statistics().ring_uploads==candidate.ring_uploads,"candidate updated identical moving ring data")
		if rendered:
			await RenderingServer.frame_post_draw
			await RenderingServer.frame_post_draw
			check(candidate_image==viewport.get_texture().get_image().get_data(),"lazy moving ring exact pixels")
	h.shutdown()

func run() -> void:
	rendered=DisplayServer.get_name()!="headless"
	viewport=SubViewport.new()
	viewport.size=Vector2i(900,700)
	viewport.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	canvas=Node2D.new()
	viewport.add_child(canvas)
	for atlas: Texture2D in preload("res://battlefield/army/engine6_campaign.gd").ATLASES:atlases.append(atlas.get_rid())
	atlases.append(BulletField.projectile_atlas().get_rid())
	if rendered:
		DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_NO_FOCUS,true)
		Engine.max_fps=120
	await royal_cleric()
	await priest_escape_fx()
	await grave_priest()
	if "--priest-fx-only" in OS.get_cmdline_user_args():
		viewport.free()
		print("PRIEST_FX checks=",checks," failures=",failures)
		quit(int(failures>0))
		return
	await mage()
	slow_status()
	await giant_and_transitions()
	await knight_dash_and_health()
	await shield_and_danger()
	await dense_combat_layers()
	await adaptive_pose_load()
	await work_measurement()
	await rectangle_batch_pair()
	await lazy_ring_pair()
	fx_moving_cost()
	if not rendered:fx_continuous_cost()
	viewport.free()
	print("UNIT_FX checks=",checks," failures=",failures," rendered=",rendered)
	quit(int(failures>0))

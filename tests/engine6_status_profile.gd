extends SceneTree
const DT:=1.0/60.0
const LOC:=DevelopmentMapMenu.Location
var a
var checks:=0
var failures:=0
var captures: Array=[]
var traces: Array=[]
var retention: Array=[]
var sentry: Dictionary={}
var gui:=false

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool,label: String) -> void:
	checks+=1
	if not ok:
		failures+=1
		printerr("FAIL ",label)

func drawn() -> void:
	await process_frame
	if gui:
		await RenderingServer.frame_post_draw

func capture(label: String, region:=Rect2()) -> void:
	if not gui:
		return
	await drawn()
	var im:=root.get_texture().get_image()
	if region.has_area():
		var safe:=Rect2i(region.intersection(Rect2(Vector2.ZERO,Vector2(im.get_size()))))
		if safe.has_area():
			im=im.get_region(safe)
	im.save_png("user://engine6_status_%s.png"%label)
	captures.append({"name":label,"size":[im.get_width(),im.get_height()]})

func key(code: Key) -> void:
	var e:=InputEventKey.new()
	e.physical_keycode=code
	e.keycode=code
	e.pressed=true
	root.push_input(e,true)

func click(menu: UpgradeMenu,local: Vector2,button:=MOUSE_BUTTON_LEFT) -> void:
	var e:=InputEventMouseButton.new()
	e.button_index=button
	e.pressed=true
	e.position=menu.get_global_transform_with_canvas()*local
	root.push_input(e,true)

func geometry_checks(menu: UpgradeMenu) -> void:
	var panel:=menu._panel_rect()
	for tab in UpgradeMenu.TAB_ORDER:
		check(panel.encloses(menu._tab_rect(panel,tab)),"actual viewport tab fits")
	for id in UpgradeMenu.NODES:
		var node: Dictionary=UpgradeMenu.NODES[id]
		var frame:=menu._node_rect(node,panel)
		var tooltip:=menu.tooltip_rect(frame,panel,460,120)
		check(panel.encloses(tooltip) and menu._tree_rect(panel).encloses(tooltip),"tooltip inside tree %s"%id)
	var roster:=menu._army_roster_rect(panel)
	check(panel.encloses(roster),"roster fits")

func setup_map(location: int) -> bool:
	seed(20261210)
	a._development_maps._campaign_ai.select(5)
	a._development_maps._campaign_record.button_pressed=false
	a._start_development_map(location)
	a.set_process(false)
	a.set_physics_process(false)
	a.unlocks.saves_enabled=false
	a._begin_entry_combat()
	for i in 720:
		if is_instance_valid(a._engine6) or a._engine6_failed:
			break
		a._physics_process(DT)
	return is_instance_valid(a._engine6)

func normal_trace(location: int,label: String) -> void:
	if not setup_map(location):
		check(false,"native setup "+label)
		return
	var start_hp: float=a.player_hp
	var start_units: int=a.battle.counts.x+a.battle.counts.y
	var shots:=0
	var observed: Dictionary={}
	var ticks:=0
	for i in 360:
		if a.player_hp<=0.0 or not is_instance_valid(a._engine6):
			break
		if location!=LOC.LORD_DUEL and a.barriers.clock>=a.fire_at and i%12==0:
			for unit in a._engine6.records:
				if unit.team!=1 or unit.hp<=0:
					continue
				var row: Array=a._engine6.host.campaign_unit(a._engine6.ids_by_unit[unit])
				if not row.is_empty() and row[4]>0.0:
					a.weapons.selected=BattleWeapons.Weapon.LASER
					a._engine6_fire_weapon(a.bodies[0].direction_to(row[1]))
					shots+=1
					break
		a._physics_process(DT)
		ticks+=1
		if not is_instance_valid(a._engine6):
			break
		if i%4==0:
			a._process(DT*4.0)
			if gui:
				await drawn()
		for unit in a._engine6.records:
			if unit.field_role not in [BattalionBattle.Role.KNIGHT,BattalionBattle.Role.SENTRY]:
				continue
			var pose: Array=a._engine6.host.campaign_special_visual(a._engine6.ids_by_unit[unit])
			if not pose.is_empty() and int(pose[0])>0 and not observed.has(int(pose[0])):
				observed[int(pose[0])]=true
				a._process(0.0)
				await capture(label+"_action_"+str(pose[0]))
				if int(pose[0]) in [1,2,6,7]:
					var region:=Rect2(a.get_canvas_transform()*Vector2(pose[1]),Vector2.ZERO)
					if int(pose[0]) in [2,6,7]:
						region=region.expand(a.get_canvas_transform()*Vector2(pose[3]))
					await capture(label+"_detail_"+str(pose[0]),region.grow(115.0))
		if i==100:
			a._process(0.0)
			await capture(label+"_normal")
	if is_instance_valid(a._engine6):
		var live:=0
		for unit in a._engine6.records:
			if unit.team==0 and unit.undead and ArmyFormation.BATTLE_ROLES.has(unit.field_role):
				var state: Array=a._engine6.host.campaign_unit(a._engine6.ids_by_unit[unit])
				if not state.is_empty() and state[4]>0:
					live+=1
		a._sync_army_menu()
		check(a.upgrade_menu.army_summary().x==live,"post-combat status agrees with native living roster "+label)
	var native: Dictionary=a._engine6.statistics() if is_instance_valid(a._engine6) else a._engine6_last_stats
	check(start_hp==a.player_target.max_hp and start_hp<10000.0,"normal player HP "+label)
	check(ticks>0 and int(native.get("legacy_ai_ticks",-1))==0,"native ownership "+label)
	var row: Dictionary={"map":label,"start_hp":start_hp,"end_hp":a.player_hp,"start_units":start_units,"end_units":a.battle.counts.x+a.battle.counts.y,"ticks":ticks,"requested_shots":shots,"special_actions":observed.keys(),"native":is_instance_valid(a._engine6),"legacy_ai_ticks":native.get("legacy_ai_ticks",-1)}
	traces.append(row)
	print("NORMAL_TRACE ",JSON.stringify(row))

func sum_counts(counts: PackedInt32Array) -> int:
	var total:=0
	for count in counts:
		total+=count
	return total

func test_menu() -> void:
	var menu: UpgradeMenu=a.upgrade_menu
	check(menu.active_tab==UpgradeMenu.Tab.ARMY,"default status is army")
	# Real pause input path, with no OS keyboard or focus change.
	a.set_process_input(true)
	key(KEY_TAB)
	check(menu.visible and paused,"TAB opens and pauses")
	if not menu.visible:
		a._open_upgrade_menu()
	var actual:=menu.army_summary()
	check(actual.x==sum_counts(a.battle.legion_counts()),"actual living count")
	check(actual.y==sum_counts(a.battle.legion_total_counts()),"actual total count")
	# Presentation-only fixture, includes zero role and 5000-scale numbers.
	menu.army_live_by_role=PackedInt32Array([36,0,5,4,2])
	menu.army_total_by_role=PackedInt32Array([50,2,5,6,3])
	check(menu.army_summary()==Vector3i(47,66,19),"correct casualty summary")
	check(menu.army_preview_count(0)==24 and menu.army_preview_count(1)==0 and menu.army_preview_count(2)==5,"living-only bounded preview")
	var sizes: Array=[Vector2i(1920,1080),Vector2i(1280,720),Vector2i(960,540),Vector2i(1024,768)] if gui else [Vector2i(1920,1080)]
	for res in sizes:
		if gui:
			DisplayServer.window_set_size(res)
			for i in 4:
				await drawn()
		menu._fit_layout()
		geometry_checks(menu)
		click(menu,menu._tab_rect(menu._panel_rect(),UpgradeMenu.Tab.ARMY).get_center())
		check(menu.active_tab==UpgradeMenu.Tab.ARMY,"click army in actual viewport "+str(res))
		menu._elapsed=1.0
		menu.self_modulate.a=1.0
		menu.queue_redraw()
		await drawn()
		await capture("army_%dx%d"%[res.x,res.y])
		for i in 3:
			await drawn()
		var before: int=menu._army_draw_count
		for i in 20:
			menu._process(DT)
			await drawn()
		var idle_draws:=menu._army_draw_count-before
		check(idle_draws<=1,"idle roster retained "+str(res))
		var forced_start:=menu._army_draw_count
		for i in 20:
			if i%2==0:
				menu.queue_redraw()
			await drawn()
		var forced_draws:=menu._army_draw_count-forced_start
		check(forced_draws>=9,"forced reference redraws "+str(res))
		retention.append({"requested_size":[res.x,res.y],"idle_draws":idle_draws,"forced_draws":forced_draws,"display_frames":20})
		click(menu,menu._tab_rect(menu._panel_rect(),UpgradeMenu.Tab.WEAPONS).get_center())
		check(menu.active_tab==UpgradeMenu.Tab.WEAPONS,"click weapon tab "+str(res))
		menu.selected[UpgradeMenu.Tab.WEAPONS]=&"arcane_tracking"
		menu.queue_redraw()
		await capture("weapons_%dx%d"%[res.x,res.y])
		if res==sizes[0]:
			var node: Dictionary=UpgradeMenu.NODES[&"arcane_tracking"]
			var original:=menu.arcane_tracking
			if original:
				click(menu,menu._node_rect(node,menu._panel_rect()).get_center(),MOUSE_BUTTON_RIGHT)
				check(not menu.arcane_tracking and not a.weapons.volley.auto_tracking,"right click removes tracking")
			click(menu,menu._action_rect(menu._detail_rect(menu._panel_rect())).get_center())
			check(menu.arcane_tracking and a.weapons.volley.auto_tracking,"actual action applies tracking")
			if not original:
				click(menu,menu._node_rect(node,menu._panel_rect()).get_center(),MOUSE_BUTTON_RIGHT)
				check(not menu.arcane_tracking and not a.weapons.volley.auto_tracking,"right click restores original tracking state")
		click(menu,menu._tab_rect(menu._panel_rect(),UpgradeMenu.Tab.SPELLS).get_center())
		check(menu.active_tab==UpgradeMenu.Tab.SPELLS,"click spells tab "+str(res))
		click(menu,menu._tab_rect(menu._panel_rect(),UpgradeMenu.Tab.PLAYER).get_center())
		check(menu.active_tab==UpgradeMenu.Tab.PLAYER,"click player tab "+str(res))
	# Restore actual state, test all-dead/large counts without affecting combat.
	menu.army_live_by_role=PackedInt32Array([0,0,0,0,0])
	menu.army_total_by_role=PackedInt32Array([20,2,1,0,0])
	check(menu.army_summary()==Vector3i(0,23,23) and menu.army_preview_count(0)==0,"zero living")
	menu.army_live_by_role=PackedInt32Array([4999,0,0,0,0])
	menu.army_total_by_role=PackedInt32Array([5000,0,0,0,0])
	check(menu.army_summary()==Vector3i(4999,5000,1) and menu.army_preview_count(0)==24,"large roster count exact, preview bounded")
	a._sync_army_menu()
	key(KEY_ESCAPE)
	check(not menu.visible and not paused,"ESC closes and resumes")
	if menu.visible:
		a._close_upgrade_menu()
	a.set_process_input(false)
	if gui:
		DisplayServer.window_set_size(Vector2i(1920,1080))
		await drawn()

func audio_checks() -> void:
	var fx: CounterFeedback=a.counter_feedback
	fx.stop()
	check(fx.claim_cue(&"weapon_test",1.0,fx.WEAPON_INTERVAL),"first cue allowed")
	check(not fx.claim_cue(&"weapon_test",1.04,fx.WEAPON_INTERVAL),"rapid cue suppressed")
	check(fx.claim_cue(&"weapon_test",1.09,fx.WEAPON_INTERVAL),"next cue allowed")
	if gui:
		check(fx.weapon(BattleWeapons.Weapon.LASER),"real audio first laser cue")
		check(not fx.weapon(BattleWeapons.Weapon.LASER),"real audio active cue not restarted")
		await create_timer(0.24).timeout
		check(fx.weapon(BattleWeapons.Weapon.FLAME),"real audio next flame cue")
		check(not fx.weapon(BattleWeapons.Weapon.FLAME),"real audio same flame not restarted")
	fx.stop()
	check(not fx._weapon.playing and fx._last_cue.is_empty(),"audio stops on reset")

# Isolated actual native sentry fixture with authored damage and timing.
# Separate from the real campaign traces; no new production art or rules.
func sentry_fixture() -> void:
	var h:=IndependentBattleHost.new()
	var canvas:=Node2D.new()
	root.add_child(canvas)
	var atlases: Array[RID]=[]
	for atlas: Texture2D in preload("res://battlefield/army/engine6_campaign.gd").ATLASES:
		atlases.append(atlas.get_rid())
	atlases.append(BulletField.projectile_atlas().get_rid())
	var bounds:=Rect2(0,0,900,700)
	check(h.setup(PackedInt64Array([1]),PackedVector2Array([Vector2(250,300)]),PackedVector2Array([Vector2.RIGHT]),PackedFloat64Array([1,BattalionBattle.Role.SENTRY,0,0,0,19,14,19,1,1,-1,0,0]),bounds,false,false,true,true),"sentry fixture")
	check(h.configure_render(canvas.get_canvas_item(),atlases),"sentry native sprite and warning renderer")
	h.campaign_player_init(Vector2(350,300),20,14)
	for i in 15:
		h.request_tick()
		h.campaign_sync()
	var pose:=h.campaign_special_visual(1)
	check(pose[0]==6 and pose[3].x>350,"sentry true windup")
	var checksum: String=h.statistics().checksum
	h.present(.5,true,Rect2(0,0,900,700))
	check(h.statistics().special_visuals==1 and h.statistics().checksum==checksum,"sentry render preserves state")
	await capture("sentry_windup",Rect2(Vector2(130,150),Vector2(440,310)))
	for i in 10:
		h.request_tick()
		h.campaign_sync()
	check(h.campaign_special_visual(1)[0]==7,"sentry true dash")
	h.present(.5,true,Rect2(0,0,900,700))
	await capture("sentry_dash",Rect2(Vector2(130,150),Vector2(440,310)))
	for i in 14:
		h.request_tick()
		h.campaign_sync()
	check(h.frame_info().player_hp==16,"sentry authored damage unchanged")
	sentry={"windup":6,"dash":7,"player_hp":h.frame_info().player_hp}
	h.shutdown()
	canvas.free()
	await drawn()

func run() -> void:
	gui=DisplayServer.get_name()!="headless"
	a=load("res://battlefield/arena.tscn").instantiate()
	root.add_child(a)
	a.set_process(false)
	a.set_physics_process(false)
	a.set_process_input(false)
	a.set_process_unhandled_input(false)
	a.unlocks.saves_enabled=false
	if gui:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
		DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_NO_FOCUS,true)
		DisplayServer.window_set_size(Vector2i(1920,1080))
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps=120
	check(setup_map(LOC.LORD_HALL),"hall native menu fixture")
	if failures==0:
		await test_menu()
		await audio_checks()
		await normal_trace(LOC.LORD_HALL,"hall")
		await normal_trace(LOC.LORD_DUEL,"boss")
	a.free()
	await drawn()
	await sentry_fixture()
	var f:=FileAccess.open("user://engine6_status_profile%s.json"%("_gui" if gui else "_headless"),FileAccess.WRITE)
	if f!=null:
		f.store_string(JSON.stringify({"checks":checks,"failures":failures,"captures":captures,"traces":traces,"retention":retention,"sentry":sentry},"  "))
		f.close()
	else:
		failures+=1
	print("STATUS_PROFILE checks=",checks," failures=",failures," captures=",captures.size())
	quit(int(failures>0))

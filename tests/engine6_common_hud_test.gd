extends SceneTree
const DT:=1.0/60.0
var checks:=0
var failures:=0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool,label: String) -> void:
	checks+=1
	if not ok:
		failures+=1
		printerr("FAIL ",label)

func run() -> void:
	var a=load("res://battlefield/arena.tscn").instantiate()
	root.add_child(a)
	a.set_process(false)
	a.set_physics_process(false)
	a.unlocks.saves_enabled=false
	var loc:=DevelopmentMapMenu.Location
	for location in [loc.FOREST_PATH,loc.VILLAGE_ENTRANCE,loc.VILLAGE_A,loc.LORD_GATE,loc.LORD_COURTYARD,loc.LORD_HALL,loc.LORD_DUEL]:
		a._development_maps._campaign_ai.select(5)
		a._start_development_map(location)
		a._perf_force_full_hud=false
		a._hud_redraw_at=0
		a._queue_combat_hud(DT)
		check(a._hud_icon_base.visible and a._hud_icon_signature>=0,"map %d retained icons"%location)
		var future:=Time.get_ticks_usec()+10000000
		a._hud_redraw_at=future
		a._queue_combat_hud(0.0)
		check(a._hud_redraw_at==future,"map %d retains stable HUD"%location)
		check(a._hud_last_motion==a._bullet_hell_mode(),"map %d precision overlay policy"%location)
		a.weapons.selected=BattleWeapons.Weapon.FLAME if a.weapons.selected!=BattleWeapons.Weapon.FLAME else BattleWeapons.Weapon.VOLLEY
		a._queue_combat_hud(0.0)
		check(a._hud_redraw_at<future,"map %d weapon immediate invalidation"%location)
		var prior: int=a._hud_icon_signature
		a.lightning_field_enabled=not a.lightning_field_enabled
		a._queue_combat_hud(0.0)
		check((prior^a._hud_icon_signature)&128==128,"map %d lightning icon changes"%location)
		a._perf_force_full_hud=true
		a._hud_redraw_at=future
		a._queue_combat_hud(0.0)
		check(a._hud_redraw_at<future and not a._hud_icon_base.visible,"map %d benchmark full rate"%location)
		a._perf_force_full_hud=false
		a._hud_redraw_at=0
		a._queue_combat_hud(0.0)
		check(a._hud_icon_base.visible,"map %d restores retention"%location)
	a._refresh_lord_visual(0.0)
	var warning: int=a._warning_syncs
	a._refresh_lord_visual(0.0)
	check(a._warning_syncs==warning,"same boss tick retains warning meshes")
	a._perf_force_warning_sync=true
	a._refresh_lord_visual(0.0)
	check(a._warning_syncs==warning+1,"warning diagnostic full-rate")
	a._perf_force_warning_sync=false
	a._physics_process(DT)
	a._refresh_lord_visual(0.0)
	check(a._warning_syncs>warning+1,"new combat tick updates warnings")
	a._start_development_map(loc.FOREST_PATH)
	a._refresh_lord_visual(0.0)
	check(a._warning_owner==0,"leave boss clears warning owner")
	a._queue_combat_hud(0.0)
	check(not a._hud_last_motion and not a._hud_last_margin.has_area(),"leave boss clears moving overlay and margins")
	for viewport in [Vector2(1920,1080),Vector2(1280,720),Vector2(2560,1440),Vector2(1600,900)]:
		var factor:=UpgradeMenu.layout_scale(viewport)
		var logical: Vector2=viewport/factor
		check(logical.x>=1920 and logical.y>=1080 and factor<=1.0,"minimum logical menu layout")
		check(logical*factor==viewport,"menu fits viewport")
	check(a.boss_hud_offset(1920)==0.0,"wide boss label row")
	check(a.boss_hud_offset(1280)==42.0,"720p boss panel below stage tag")
	check(a.boss_hud_offset(960)==84.0,"narrow boss panel below precision hint")
	var menu: UpgradeMenu=a.upgrade_menu
	menu._fit_layout()
	check(menu.size.x>=1920 and menu.size.y>=1080,"actual menu logical layout")
	a._open_upgrade_menu()
	for tab in UpgradeMenu.TAB_ORDER:
		var frame:=menu._tab_rect(menu._panel_rect(),tab)
		var pixel:=menu.get_global_transform_with_canvas()*frame.get_center()
		menu._select_at(menu.get_global_transform_with_canvas().affine_inverse()*pixel)
		check(menu.active_tab==tab,"scaled tab hit test")
		check(menu._panel_rect().encloses(frame),"tab inside logical panel")
	a._close_upgrade_menu()
	a.free()
	print("COMMON_HUD_TEST checks=",checks," failures=",failures)
	quit(int(failures>0))

extends "res://tests/engine6_campaign_practice_parity_test.gd"

func verify_size(a,percent: int,label: String) -> void:
	var factor:=BattleSkillBar.scale_for_percent(percent)
	var size: Vector2=a.get_viewport_rect().size
	var rect:=BattleSkillBar.screen_rect(size,factor)
	check(is_equal_approx(a._combat_hud_scale,factor),label+" scale")
	for layer in [a._hud_backdrop,a._resource_hud,a._hud_icon_base,a.skill_hud]:
		check(layer.scale.is_equal_approx(Vector2.ONE*factor),label+" retained layer scale")
	check(is_equal_approx(rect.size.x,(BattleSkillBar.WIDTH+20.0)*.8*percent/100.0) and is_equal_approx(rect.end.y,size.y),label+" anchored footprint")
	check(a._over_battle_hud(rect.get_center()) and not a._over_battle_hud(Vector2(size.x*.5,rect.position.y-2.0)),label+" actual world exclusion matches HUD")
	var row:=Vector2((size.x/factor-BattleSkillBar.WIDTH)*.5,size.y/factor-112.0)
	for i in BattleSkillBar.KEY_LABELS.size():
		var cursor: Vector2=(row+Vector2(i*(BattleSkillBar.SLOT+BattleSkillBar.GAP)+BattleSkillBar.SLOT*.5,40))*factor
		check(rect.has_point(cursor) and BattleSkillBar.hovered_slot(size/factor,cursor/factor)==i,label+" slot "+str(i))
	a._queue_combat_hud(0.0)
	check(a._hud_icon_base.visible and a._hud_icon_size==size and a._resource_last_size==size,label+" retained layout rebuilt")

func run() -> void:
	var a=load("res://tests/engine6_scripted_input_arena.tscn").instantiate()
	root.add_child(a)
	a.set_process(false)
	a.set_physics_process(false)
	a._campaign_unlocks=BattleUnlocks.new()
	a._campaign_unlocks.saves_enabled=false
	var settings=root.get_node("GameSettings")
	var menu=a.pause_menu._settings_menu
	setup_mode(a,LOC.FOREST_PATH,false)
	verify_size(a,80,"F5 default")
	for percent in [60,70,80,90,100]:
		menu.open()
		menu._hud_size.select(settings.HUD_SIZE_CHOICES.find(percent))
		menu._apply()
		check(settings.values.hud_size==percent,"settings menu apply "+str(percent))
		verify_size(a,percent,"F5 "+str(percent))
		var persisted: Dictionary=settings.read_preferences(settings.SAVE_PATH,settings.desktop_size())
		check(persisted.hud_size==percent,"saved size "+str(percent))
		menu.hide()
	setup_mode(a,LOC.LORD_DUEL,true)
	verify_size(a,100,"F10 retains saved preference")
	menu.open()
	menu._reset_defaults()
	check(menu._collect().hud_size==80,"reset menu default")
	# Apply the HUD change without modifying other display settings.
	menu._load_values(settings.values)
	menu._hud_size.select(settings.HUD_SIZE_CHOICES.find(80))
	menu._apply()
	menu.hide()
	verify_size(a,80,"F10 default restored")
	a.free()
	await process_frame
	print("HUD_SIZE_TEST checks=",checks," failures=",failures)
	quit(int(failures>0))

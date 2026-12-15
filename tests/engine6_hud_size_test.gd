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

func check_alpha(a,expected:float,label:String) -> void:
	check(is_equal_approx(a._hud_occlusion_alpha,expected),label+" alpha")
	for layer in [a._hud_backdrop,a._resource_hud,a._hud_icon_base,a.skill_hud]:
		check(is_equal_approx(layer.modulate.a,expected),label+" synchronized layer")
	check(is_equal_approx(a.hud.modulate.a,1.0) and is_equal_approx(a._hud_motion.modulate.a,1.0),label+" upper HUD unaffected")

func verify_occlusion(a) -> void:
	a._reset_hud_occlusion()
	a._hud_occlusion_step(true,.05)
	check_alpha(a,.65,"half fade")
	a._hud_occlusion_step(true,.05)
	check_alpha(a,.3,"overlap fully faded")
	check(a._over_battle_hud(BattleSkillBar.screen_rect(a.get_viewport_rect().size,a._combat_hud_scale).get_center()),"faded HUD retains input exclusion")
	a._hud_occlusion_step(false,.14)
	check_alpha(a,.3,"clear hold")
	a._hud_occlusion_step(false,.11)
	check_alpha(a,.65,"half restore")
	a._hud_occlusion_step(false,.1)
	check_alpha(a,1.0,"restore complete")
	# Deliberately put the player's rendered body across the top edge, with
	# its center outside the actual panel. Exercise projected geometry.
	var screen:Rect2=BattleSkillBar.screen_rect(a.get_viewport_rect().size,a._combat_hud_scale)
	var old:Vector2=a.old_player
	var current:Vector2=a.bodies[0]
	var center:Vector2=a.get_canvas_transform().affine_inverse()*Vector2(screen.get_center().x,screen.position.y-9.0)
	a.old_player=center
	a.bodies[0]=center
	a._prepare_hud_occlusion(1.0)
	check(a._hud_occlusion_local,"player visual edge overlaps")
	a._finish_hud_occlusion(.1)
	check_alpha(a,.3,"projected overlap")
	a.old_player=old
	a.bodies[0]=current
	a._reset_hud_occlusion()
	check_alpha(a,1.0,"reset")

func verify_static_skill_overlay(a) -> void:
	var saved_ready=a.spells.ready.duplicate()
	var saved_mana:float=a.barriers.mana[0]
	for i in a.spells.ready.size():a.spells.ready[i]=a.barriers.clock
	a._battle_skill_bar.reset_feedback()
	a._hud_static_skill_key.clear()
	a._hud_redraw_at=0
	a._queue_combat_hud(0.0)
	var redraws:int=a._hud_skill_redraw_requests
	var retained:int=a._hud_skill_retained
	for i in 60:
		a._hud_redraw_at=0
		a._queue_combat_hud(0.0)
	check(a._hud_skill_redraw_requests==redraws and a._hud_skill_retained==retained+60,"unchanged static HUD skips redundant refreshes")
	a.barriers.mana[0]=0.0
	a._hud_redraw_at=0
	a._queue_combat_hud(0.0)
	check(a._hud_skill_redraw_requests==redraws+1,"mana shortage invalidates static HUD")
	a.spells.ready[1]=a.barriers.clock+2.0
	redraws=a._hud_skill_redraw_requests
	for i in 3:
		a._hud_redraw_at=0
		a._queue_combat_hud(0.0)
	check(a._hud_skill_redraw_requests==redraws+3,"active cooldown retains normal cadence")
	a.spells.ready[1]=a.barriers.clock
	a._battle_skill_bar._cooldown_seen[4]=1.0
	a._hud_redraw_at=0
	a._queue_combat_hud(0.0)
	check(a._hud_static_skill_key.is_empty(),"pending ready flash cannot retain stale cooldown")
	a._battle_skill_bar._cooldown_seen[4]=0.0
	a._battle_skill_bar._ready_until[4]=a.barriers.clock+.25
	a._hud_redraw_at=0
	a._queue_combat_hud(0.0)
	check(a._hud_static_skill_key.is_empty(),"ready flash retains normal cadence")
	a._battle_skill_bar._ready_until[4]=a.barriers.clock
	redraws=a._hud_skill_redraw_requests
	a._hud_redraw_at=0
	a._queue_combat_hud(0.0)
	check(a._hud_skill_redraw_requests==redraws+1 and not a._hud_static_skill_key.is_empty(),"final flash clear redraws once")
	a.spells.ready=saved_ready
	a.barriers.mana[0]=saved_mana
	a._battle_skill_bar.reset_feedback()
	a._hud_static_skill_key.clear()
	a._hud_redraw_at=0
	a._queue_combat_hud(0.0)

func verify_native_overlap(a) -> void:
	a._begin_entry_combat()
	for i in 720:
		if is_instance_valid(a._engine6) or a._engine6_failed:break
		ticks(a,1)
	check(is_instance_valid(a._engine6),"native owner for HUD overlap")
	if not is_instance_valid(a._engine6):return
	var host:IndependentBattleHost=a._engine6.host
	var found:=false
	for row in host.campaign_roster():
		if float(row[4])<=0.0 or not bool(row[5]):continue
		var p:Vector2=row[1]
		# A narrow patch above the anchor: outside the normal collision circle.
		host.set_hud_occlusion_rect(Rect2(p+Vector2(-2,-23),Vector2(4,5)))
		host.present(1.0,true,Rect2(),false)
		if host.is_hud_occluded():
			found=true
			break
	check(found,"native visual footprint beyond center")
	var checksum:String=host.statistics().checksum
	host.set_hud_occlusion_rect(Rect2(-100000,-100000,10,10))
	host.present(1.0,true,Rect2(),false)
	check(not host.is_hud_occluded(),"native clear rectangle")
	host.set_hud_occlusion_rect(Rect2())
	host.present(1.0,true,Rect2(),false)
	check(not host.is_hud_occluded() and host.statistics().checksum==checksum,"disabled query preserves simulation")
	a._reset_hud_occlusion()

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
	verify_occlusion(a)
	for percent in [60,70,80,90,100]:
		menu.open()
		menu._hud_size.select(settings.HUD_SIZE_CHOICES.find(percent))
		menu._apply()
		check(settings.values.hud_size==percent,"settings menu apply "+str(percent))
		verify_size(a,percent,"F5 "+str(percent))
		var persisted: Dictionary=settings.read_preferences(settings.SAVE_PATH,settings.desktop_size())
		check(persisted.hud_size==percent,"saved size "+str(percent))
		menu.hide()
	a._hud_occlusion_step(true,.1)
	setup_mode(a,LOC.LORD_DUEL,true)
	check_alpha(a,1.0,"stage transition reset")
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
	verify_occlusion(a)
	verify_static_skill_overlay(a)
	verify_native_overlap(a)
	a.free()
	await process_frame
	print("HUD_SIZE_TEST checks=",checks," failures=",failures)
	quit(int(failures>0))

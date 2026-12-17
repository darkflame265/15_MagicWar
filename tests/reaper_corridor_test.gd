extends SceneTree
const Corridor=preload("res://battlefield/reaper_corridor.gd")
var checks:=0
var failures:=0
func _initialize()->void:run.call_deferred()
func check(ok:bool,label:String)->void:
	checks+=1
	if not ok:
		failures+=1
		printerr("FAIL ",label)
func ticks(a,n:int,move:=Vector2.ZERO,fire:=false,aim:=Vector2.ZERO)->void:
	for i in n:
		if a._reaper_corridor==null:break
		a._advance_reaper_corridor(1.0/60.0,move,fire,aim)
func run()->void:
	var expected:=OS.get_environment("MAGICWAR_TEST_USER_DIR").replace("\\","/").simplify_path()
	var actual:=OS.get_user_data_dir().replace("\\","/").simplify_path()
	check(not expected.is_empty() and expected==actual and "/performance_reports/test_user_data/" in actual,"isolated profile writes only")
	if failures>0:quit(1);return
	var a=load("res://battlefield/arena.tscn").instantiate()
	root.add_child(a)
	a.set_process(false)
	a.set_physics_process(false)
	a.unlocks.saves_enabled=false
	check(not a.unlocks.prologue_completed,"new profile requires prologue")
	check(a._reaper_corridor!=null and not a.forest_start and a._engine6_selected,"default starts in corridor")
	if a._reaper_corridor==null:a.free();quit(1);return
	var c=a._reaper_corridor
	check(a._dev_z_enabled==OS.has_feature("editor"),"Z attack editor feature gate")
	check(a._dev_z_target()==Corridor.SEAL and not a.weapons.volley.auto_tracking,"Z aims at seal without enabling tracking")
	var z:=InputEventKey.new()
	z.physical_keycode=KEY_Z
	z.pressed=true
	Input.parse_input_event(z)
	Input.flush_buffered_events()
	check(a._dev_z_held() and a._raw_attack_held(),"Z enters shared attack input")
	check(not a._attack_requested(),"Z cannot attack during opening")
	a._dev_z_enabled=false
	check(not a._dev_z_held() and not a._raw_attack_held(),"disabled developer gate ignores Z")
	a._dev_z_enabled=OS.has_feature("editor")
	var mouse:=InputEventMouseButton.new()
	mouse.button_index=MOUSE_BUTTON_LEFT
	mouse.pressed=true
	Input.parse_input_event(mouse)
	Input.flush_buffered_events()
	check(a._attack_aim()==a.get_global_mouse_position(),"mouse aim takes priority over Z")
	mouse=mouse.duplicate()
	mouse.pressed=false
	Input.parse_input_event(mouse)
	z=z.duplicate()
	z.pressed=false
	Input.parse_input_event(z)
	Input.flush_buffered_events()
	check(not a._raw_attack_held(),"releasing both inputs stops attack request")
	check(a._reaper_opening.active and not a._can_use_abilities(),"story starts with input locked")
	ticks(a,120,Vector2.RIGHT,true,Corridor.SEAL)
	check(a.bodies[0]==Corridor.START and a.barriers.clock==0.0 and a.bullets.count==0,"story does not advance combat or movement")
	var presentation=a._reaper_presentation
	check(presentation.corridor_active and presentation.ambience.stream.loop_mode==AudioStreamWAV.LOOP_FORWARD,"corridor ambience owns a loop")
	a._advance_reaper_story(11.1)
	check(a._reaper_opening.active and a._reaper_opening.wishes()<1000000000000,"wish threshold not reached early")
	check(presentation.cue_counts.get(&"wish_gather",0)==1 and not presentation.cue_counts.has(&"approval"),"gather once before approval")
	a._advance_reaper_story(0.2)
	check(a._reaper_opening.active and a._reaper_opening.wishes()==1000000000000,"wish approved at one trillion")
	check(presentation.cue_counts.get(&"approval",0)==1,"approval cue exactly once")
	paused=true
	var before=a._reaper_opening.elapsed
	a._advance_reaper_story(4.0)
	check(a._reaper_opening.elapsed==before and not presentation.cue_counts.has(&"divine"),"pause freezes story cues")
	paused=false
	a._advance_reaper_story(3.0)
	check(presentation.cue_counts.get(&"divine",0)==1,"divine cue exactly once")
	a._advance_reaper_story(6.0)
	check(not a._reaper_opening.active,"story terminates once at 20 seconds")
	a._advance_reaper_story(1.0)
	check(presentation.cue_counts.get(&"approval",0)==1 and presentation.cue_counts.get(&"divine",0)==1,"finished story never repeats cues")
	check(not a._reaper_opening.active and a._can_use_abilities() and a._wait_for_attack_release,"control handoff requires fresh attack")
	check(a.battle.field==Corridor.FIELD and a.bodies[0]==Corridor.START and a.battle.squads.is_empty(),"straight empty start")
	check(a._entry_map()==null and a._souls==null and a._recruitment_stage_index==0,"no campaign reward or seed consumed")
	check(not a._can_open_status() and not a._combat_skill_hud_visible(),"no unrelated tutorials")
	ticks(a,120)
	check(a.bodies[0]==Corridor.START and c.seal.hp==Corridor.HP,"idle safe")
	ticks(a,32,Vector2.UP)
	check(a.bodies[0].y<Corridor.START.y,"existing WASD movement")
	ticks(a,32,Vector2.DOWN)
	ticks(a,320,Vector2.RIGHT)
	check(a.bodies[0].x<=c.movement_bounds().end.x-a.BODY_RADIUS+0.1 and c.seal.hp==Corridor.HP,"sealed corridor prevents passage")
	ticks(a,100,Vector2.ZERO,true,Vector2(0,100))
	check(c.seal.hp==Corridor.HP,"misses do not damage seal")
	check(not presentation.cue_counts.has(&"seal_hit") and not presentation.cue_counts.has(&"seal_break"),"misses do not play seal cues")
	ticks(a,60)
	for hit in 3:
		ticks(a,1,Vector2.ZERO,true,a._dev_z_resolve_aim())
		ticks(a,60)
		check(is_equal_approx(c.seal.hp,Corridor.HP-(hit+1)*BattleWeapons.VOLLEY_BOLT_DAMAGE),"actual magic contact "+str(hit+1)+" HP="+str(c.seal.hp))
	check(c.seal.hp==0.0 and c.walls.is_empty(),"gate opened only after three contacts")
	check(a._dev_z_resolve_aim().is_equal_approx(a.bodies[0]+a.dash.last_move_direction*BattleWeapons.VOLLEY_REACH) and not a.weapons.volley.auto_tracking,"Z falls back to last movement after seal")
	check(not a.unlocks.prologue_completed and not FileAccess.file_exists(BattleUnlocks.SAVE_PATH),"seal alone never records completion")
	check(presentation.cue_counts.get(&"seal_hit",0)==2 and presentation.cue_counts.get(&"seal_break",0)==1,"two contacts and one break cue")
	presentation.exit_progress(0.125)
	check(presentation.fade>0.0 and presentation.fade<1.0,"portal hold fades screen")
	presentation.exit_progress(0.0)
	check(presentation.fade==0.0 and not presentation.visible and presentation.ambience.volume_db==presentation.AMBIENT_DB,"leaving portal restores presentation")
	check(a.player_hp==a.player_target.max_hp and a._engine6==null,"no damage or alternate army")
	# Restart must restore the locked initial prefix, even after clearing it.
	a._restart_from_keyboard()
	check(a._reaper_opening.active,"restart resets opening")
	check(presentation.cue_counts.is_empty() and presentation.corridor_active and presentation.fade==0.0,"restart clears old cues and fade")
	a._finish_reaper_opening()
	check(a._reaper_corridor!=c and a._reaper_corridor.seal.hp==Corridor.HP and a.bodies[0]==Corridor.START,"restart resets corridor")
	ticks(a,195,Vector2.RIGHT)
	ticks(a,180,Vector2.ZERO,true,Corridor.SEAL)
	check(a._reaper_corridor.seal.hp==0.0,"held attack completes actual seal")
	var profile:BattleUnlocks=a.unlocks
	profile.gold=37
	profile.saves_enabled=true
	ticks(a,220,Vector2.RIGHT)
	check(a._reaper_corridor==null and a.forest_start and a.bodies[0]==ForestPath.START,"walk through portal to forest")
	check(a.battle.counts==Vector2i(0,5) and a._souls.balance==0 and a._recruitment_stage_index==1,"original forest roster and seed")
	var nearest: CombatTarget=a._pick_arcane_lock(a.bodies[0])
	check(nearest!=null and a._dev_z_target()==nearest.attack_center() and not a.weapons.volley.auto_tracking,"forest Z uses existing target picker")
	check(a.battle.cover.solid_footprints.size()==11 and a.get_node_or_null("ForestScenery/WakeGrave")==null and a.get_node_or_null("ForestScenery/GraveShadow")==null,"grave and its collision removed")
	check(a.battle.cover.outside_ruins(Vector2(147,382),Vector2(147,382)).is_equal_approx(Vector2(147,382)),"former grave ground is walkable")
	var grave:=load("res://art/environment/forest_path/grave_atlas.tres") as AtlasTexture
	check(grave!=null and grave.region==Rect2(50,109,555,441),"original grave art retained as reusable atlas resource")
	check(a._engine6_selected and not a._practice and a._entry_preparing(),"canonical forest preparation")
	check(a.bullets.count==0 and a.player_hp==a.player_target.max_hp,"transition clears tutorial state")
	check(not presentation.corridor_active and presentation.cue_counts=={&"crossing":1} and presentation.fade==1.0,"crossing replaces all corridor audio once")
	check(not a._can_use_abilities() and presentation.arrival_remaining==presentation.ARRIVAL_TIME,"arrival locks input while hidden")
	var pos:Vector2=a.bodies[0]
	a._physics_process(0.1)
	check(a.bodies[0]==pos,"arrival does not simulate movement")
	paused=true
	a._advance_reaper_arrival(1.0)
	check(presentation.fade==1.0,"pause freezes arrival fade")
	paused=false
	a._advance_reaper_arrival(0.3)
	check(presentation.fade>0.0 and presentation.fade<1.0,"forest becomes visible gradually")
	check(presentation.arrival_player_alpha()==0.0 and presentation.arrival_player_offset().x<0.0,"reaper starts hidden inside rift")
	check(a.hud.modulate.a==0.0 and a._entry_boundary_opacity(a.bodies[0])==0.0,"no HUD or entry outline under the emerging rift")
	a._advance_reaper_arrival(0.45)
	check(presentation.fade==0.0 and presentation.arrival_player_alpha()==1.0 and presentation.arrival_player_offset().x<0.0 and not a._can_use_abilities(),"visible glide through rift before control")
	check(a.bodies[0]==pos and a.barriers.clock==0.0,"visual glide never advances simulation")
	check(a._reaper_presentation.arrival_player_offset().y<0 and a.hud.modulate.a==0,"visual lift keeps the gameplay HUD hidden")
	a._advance_reaper_arrival(0.76)
	check(a.hud.modulate.a==1.0 and a._entry_boundary_opacity(a.bodies[0])>0,"arrival restores HUD and safe area together")
	check(presentation.fade==0.0 and not presentation.visible and a._can_use_abilities() and presentation.arrival_player_offset()==Vector2.ZERO,"arrival releases input")
	check(profile.prologue_completed and not profile.save_error,"actual portal saves completion")
	var loaded:=BattleUnlocks.new()
	loaded.load_profile()
	check(loaded.prologue_completed and loaded.gold==37,"completion persists without losing gold")
	a._restart_from_keyboard()
	check(a.forest_start and a._reaper_corridor==null and not a._reaper_opening.active,"R after completion retries forest directly")
	check(presentation.arrival_remaining==0.0 and presentation.fade==0.0,"stage retry skips arrival animation")
	a._start_campaign_run(DevelopmentMapMenu.Location.CAMPAIGN)
	check(presentation.arrival_remaining==presentation.ARRIVAL_TIME and presentation.fade==0.0 and presentation.cue_counts=={&"crossing":1},"new run starts with same rift without fade")
	a._advance_reaper_arrival(1.51)
	a._open_pause_menu()
	var menu=a.pause_menu
	check(paused and menu._prologue.visible,"replay available in normal campaign")
	menu._prologue.pressed.emit()
	check(menu._confirm.visible and not menu._prologue.visible and a.forest_start,"replay requires confirmation")
	menu._back.pressed.emit()
	check(menu._prologue.visible and a.forest_start,"cancel preserves run")
	menu._prologue.pressed.emit()
	menu._confirm.pressed.emit()
	check(not paused and a._reaper_opening.active and a._reaper_corridor!=null and profile.prologue_completed,"confirmed replay preserves completion")
	a._restart_from_keyboard()
	check(a._reaper_opening.active and a._reaper_corridor!=null,"R during replay restarts prologue")
	a._start_campaign_run(DevelopmentMapMenu.Location.CAMPAIGN)
	check(a.forest_start and a._reaper_corridor==null,"normal start after replay still skips")
	a._start_campaign_run(DevelopmentMapMenu.Location.FOREST_PATH)
	check(a.forest_start and a._practice and a._reaper_corridor==null and not a._reaper_opening.active,"forest practice skips prefix")
	check(not presentation.corridor_active and presentation.cue_counts=={&"crossing":1} and presentation.arrival_remaining==presentation.ARRIVAL_TIME,"practice uses same arrival and no corridor audio")
	a._advance_reaper_arrival(1.51)
	check(a._can_use_abilities(),"practice releases input after arrival")
	a.player_hp=0.0
	check(a._retry_campaign_stage() and presentation.arrival_remaining==0.0 and a.bodies[0]==ForestPath.START,"death retry skips arrival")
	check(not a.unlocks.prologue_completed and not a.unlocks.saves_enabled and profile.prologue_completed,"practice cannot alter completion")
	a._start_campaign_run(DevelopmentMapMenu.Location.VILLAGE_ENTRANCE)
	check(a._practice and a.village is VillageEntrance,"entrance practice uses shared hint map")
	check(VillageEntrance.ENTRANCE_FIELD.has_point(VillageEntrance.SHIELD_HINT) and VillageEntrance.ENTRANCE_FIELD.has_point(VillageEntrance.DASH_HINT),"both control signs within entrance map")
	a.free()
	var reopened=load("res://battlefield/arena.tscn").instantiate()
	root.add_child(reopened)
	reopened.set_process(false)
	reopened.set_physics_process(false)
	check(reopened.forest_start and reopened._reaper_corridor==null and reopened.unlocks.prologue_completed and reopened._reaper_presentation.arrival_remaining==reopened._reaper_presentation.ARRIVAL_TIME,"fresh arena loads completion and starts forest arrival")
	reopened.free()
	var missing:=BattleUnlocks.new()
	missing.path="user://missing_prologue_dir/profile.cfg"
	check(not missing.complete_prologue() and not missing.prologue_completed and missing.save_error,"failed save never claims completion")
	missing.saves_enabled=false
	check(not missing.complete_prologue() and not missing.prologue_completed,"disabled save never claims completion")
	var legacy:=ConfigFile.new()
	legacy.set_value("battle","gold",12)
	var legacy_path:="user://legacy_prologue_fixture.cfg"
	check(legacy.save(legacy_path)==OK,"legacy profile fixture")
	var legacy_profile:=BattleUnlocks.new()
	legacy_profile.path=legacy_path
	legacy_profile.load_profile()
	check(not legacy_profile.prologue_completed and legacy_profile.gold==12,"legacy profile retains gold and requires prologue")
	legacy.set_value("campaign","prologue_completed","true")
	legacy.save(legacy_path)
	legacy_profile.load_profile()
	check(not legacy_profile.prologue_completed,"malformed completion defaults to false")
	print("REAPER_CORRIDOR checks=",checks," failures=",failures)
	quit(int(failures>0))

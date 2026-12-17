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
	var a=load("res://battlefield/arena.tscn").instantiate()
	root.add_child(a)
	a.set_process(false)
	a.set_physics_process(false)
	a.unlocks.saves_enabled=false
	check(a._reaper_corridor!=null and not a.forest_start and a._engine6_selected,"default starts in corridor")
	if a._reaper_corridor==null:a.free();quit(1);return
	var c=a._reaper_corridor
	check(a._reaper_opening.active and not a._can_use_abilities(),"story starts with input locked")
	ticks(a,120,Vector2.RIGHT,true,Corridor.SEAL)
	check(a.bodies[0]==Corridor.START and a.barriers.clock==0.0 and a.bullets.count==0,"story does not advance combat or movement")
	check(not a._reaper_opening.advance(11.1) and a._reaper_opening.wishes()<1000000000000,"wish threshold not reached early")
	check(not a._reaper_opening.advance(0.2) and a._reaper_opening.wishes()==1000000000000,"wish approved at one trillion")
	check(a._reaper_opening.advance(9.0),"story terminates once at 20 seconds")
	a._finish_reaper_opening()
	check(not a._reaper_opening.active and a._can_use_abilities() and a._wait_for_attack_release,"control handoff requires fresh attack")
	check(a.battle.field==Corridor.FIELD and a.bodies[0]==Corridor.START and a.battle.squads.is_empty(),"straight empty start")
	check(a._entry_map()==null and a._souls==null and a._recruitment_stage_index==0,"no campaign reward or seed consumed")
	check(not a._can_open_status() and not a._combat_skill_hud_visible(),"no unrelated tutorials")
	ticks(a,120)
	check(not c.moved and c.seal.hp==Corridor.HP,"idle safe")
	ticks(a,32,Vector2.UP)
	check(a.bodies[0].y<Corridor.START.y and c.moved,"existing WASD movement")
	ticks(a,32,Vector2.DOWN)
	ticks(a,320,Vector2.RIGHT)
	check(a.bodies[0].x<=c.movement_bounds().end.x-a.BODY_RADIUS+0.1 and c.seal.hp==Corridor.HP,"sealed corridor prevents passage")
	ticks(a,100,Vector2.ZERO,true,Vector2(0,100))
	check(c.seal.hp==Corridor.HP,"misses do not damage seal")
	ticks(a,60)
	for hit in 3:
		ticks(a,1,Vector2.ZERO,true,Corridor.SEAL)
		ticks(a,60)
		check(is_equal_approx(c.seal.hp,Corridor.HP-(hit+1)*BattleWeapons.VOLLEY_BOLT_DAMAGE),"actual magic contact "+str(hit+1)+" HP="+str(c.seal.hp))
	check(c.seal.hp==0.0 and c.walls.is_empty(),"gate opened only after three contacts")
	check(a.player_hp==a.player_target.max_hp and a._engine6==null,"no damage or alternate army")
	# Restart must restore the locked initial prefix, even after clearing it.
	a._restart_from_keyboard()
	check(a._reaper_opening.active,"restart resets opening")
	a._finish_reaper_opening()
	check(a._reaper_corridor!=c and a._reaper_corridor.seal.hp==Corridor.HP and a.bodies[0]==Corridor.START,"restart resets corridor")
	ticks(a,195,Vector2.RIGHT)
	ticks(a,180,Vector2.ZERO,true,Corridor.SEAL)
	check(a._reaper_corridor.seal.hp==0.0,"held attack completes actual seal")
	ticks(a,220,Vector2.RIGHT)
	check(a._reaper_corridor==null and a.forest_start and a.bodies[0]==ForestPath.START,"walk through portal to forest")
	check(a.battle.counts==Vector2i(0,5) and a._souls.balance==0 and a._recruitment_stage_index==1,"original forest roster and seed")
	check(a._engine6_selected and not a._practice and a._entry_preparing(),"canonical forest preparation")
	check(a.bullets.count==0 and a.player_hp==a.player_target.max_hp,"transition clears tutorial state")
	a._start_campaign_run(DevelopmentMapMenu.Location.FOREST_PATH)
	check(a.forest_start and a._practice and a._reaper_corridor==null and not a._reaper_opening.active,"forest practice skips prefix")
	a.free()
	print("REAPER_CORRIDOR checks=",checks," failures=",failures)
	quit(int(failures>0))

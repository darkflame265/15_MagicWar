extends SceneTree
# Real native ownership, authored deployment, E and stage-exit dispatch.
# Only defeat damage is injected; never mutate a dormant script mirror.
const DT:=1.0/60.0
var a
var checks:=0
var failures:=0
var full_override:=false
func _initialize() -> void:
	run.call_deferred()
func check(ok: bool,label: String) -> bool:
	checks+=1
	if not ok:
		failures+=1
		printerr("FAIL ",label)
	return ok
func ticks(n: int) -> void:
	for i in n:
		a._physics_process(DT)
func roster() -> Vector2i:
	var counts:=Vector2i.ZERO
	for squad in a.battle.squads:
		if squad.team!=0:
			continue
		for u in squad.soldiers:
			if u.hp>0.0 and u.undead:
				if u.field_role==BattalionBattle.Role.SKELETON:
					counts.x+=1
				elif u.field_role==BattalionBattle.Role.RANGED:
					counts.y+=1
	return counts
func e_key() -> void:
	var event:=InputEventKey.new()
	event.physical_keycode=KEY_E
	event.keycode=KEY_E
	event.pressed=true
	a._input(event)
func test_stage(label: String,enemy_count: int) -> bool:
	var before := roster()
	var prior_known: Dictionary = a._recruitment_history.duplicate()
	var stage: BattleStage=a._entry_map()
	check(stage!=null and a.battle.counts.y==enemy_count,"authored enemies "+label)
	e_key()
	check(not stage.cleared,"E blocked before victory "+label)
	a._begin_entry_combat()
	for i in 720:
		if is_instance_valid(a._engine6) or a._engine6_failed:
			break
		ticks(1)
	if not check(is_instance_valid(a._engine6) and stage.deployment.use_live_portal_release and stage.deployment.arrival_count==0,"native ownership before deployment "+label):
		return false
	var staged: int=stage.deployment.pending()
	var ids: Array[int]=[]
	for u in a._engine6.records:
		if u.team==1:
			ids.append(a._engine6.ids_by_unit[u])
	check(ids.size()==enemy_count,"enemy IDs "+label)
	for id in ids:
		check(a._engine6.host.queue_command(1,id,100000,Vector2.RIGHT),"native defeat command "+str(id))
	for i in 720:
		ticks(1)
		if not is_instance_valid(a._engine6):break
	check(stage.deployment.pending()==0 and stage.deployment.arrival_count+stage.deployment.live_carried_reserve==staged,"reserve accounting "+label)
	if not check(not is_instance_valid(a._engine6) and a.battle.counts.y==0 and stage.cleared,"handoff, automatic victory "+label):
		return false
	var dead:=0
	var eligible_by_role: Dictionary = {}
	var claimed:=0
	for squad in a.battle.squads:
		if squad.team==1:
			for u in squad.soldiers:
				if u.hp<=0.0:
					dead+=1
					if u.recruitable_after_defeat:
						var role := BattalionBattle.recruited_role(u.field_role)
						eligible_by_role[role] = int(eligible_by_role.get(role,0))+1
						claimed += int(u.recruitment_claimed)
	check(dead==enemy_count,"all defeated records transferred "+label)
	ticks(90)
	var n := Vector2i(int(stage.victory_recruit_roles.get(BattalionBattle.Role.SKELETON,0)),int(stage.victory_recruit_roles.get(BattalionBattle.Role.RANGED,0)))
	var expected := before+n
	check(stage.cleared and stage.victory_eligible==enemy_count and claimed==enemy_count and stage.victory_recruits==n.x+n.y,"automatic independent results and all opportunities consumed "+label)
	var skeletons := int(eligible_by_role.get(BattalionBattle.Role.SKELETON,0))
	var archers := int(eligible_by_role.get(BattalionBattle.Role.RANGED,0))
	if label=="forest":
		check(n==Vector2i(5,0),"opening five guaranteed")
	elif full_override:
		check(n==Vector2i(skeletons,archers) and stage.victory_recruit_rate==100.0,"all eligible at 100 percent "+label)
		check(stage.recruitment_override_percent==100,"active stage override "+label)
		if archers>0 and before.y==0:check(n.y>=1,"first archer guaranteed")
	else:
		var random:=RandomNumberGenerator.new()
		random.seed=hash([stage.recruitment_seed,int(BattalionBattle.Role.SKELETON)])
		check(n.x==BattalionBattle.recruitment_rolls(skeletons,40,not prior_known.has(BattalionBattle.Role.SKELETON) and before.x==0,random).size(),"individual skeleton results "+label)
		random.seed=hash([stage.recruitment_seed,int(BattalionBattle.Role.RANGED)])
		check(n.y==BattalionBattle.recruitment_rolls(archers,40,not prior_known.has(BattalionBattle.Role.RANGED) and before.y==0,random).size(),"individual archer results "+label)
		if archers>0 and before.y==0:check(n.y>=1,"first archer guaranteed")
	check(roster()==expected,"role roster "+label+" actual="+str(roster()))
	check(is_equal_approx(stage.victory_recruit_rate,100.0*stage.victory_recruits/enemy_count),"real rate "+label)
	check(a._campaign_notice()==stage.victory_recruit_notice and stage.victory_recruit_notice.contains("%.1f%%" % stage.victory_recruit_rate),"live victory HUD rate "+label)
	a._sync_army_menu()
	if full_override:
		check(a.upgrade_menu.recruitment_probability_lines()[0].contains("100%"),"live effective stats "+label)
	else:
		check(a.upgrade_menu.recruitment_probability_lines()[0].contains("100%" if label=="forest" else "40%"),"live common probability "+label)

	print("PROB_ROUTE ",label," eligible=",enemy_count," new=",n," army=",expected)

	var souls: int=a._souls.balance
	e_key()
	ticks(2)
	check(roster()==expected and stage.victory_recruits==n.x+n.y and a._souls.balance==souls,"repeat E cannot duplicate "+label)
	check(not a._exchange_portal_available() and not a.exchange_room.visible,"no early shop portal "+label)
	var zones: Array[Rect2]=a._stage_exit_regions()
	if not check(not zones.is_empty(),"legal forward exit "+label):
		return false
	a.bodies[0]=zones[0].get_center()
	a.old_player=a.bodies[0]
	var advanced: bool=a._advance_stage_exit(0.26)
	if a.run_exchange.visible:
		check(not advanced and paused and a._entry_map()==stage,"progression gates exit "+label)
		a._close_run_exchange()
		if a.run_exchange.visible:a._close_run_exchange()
		advanced=a._advance_stage_exit(0.26)
	check(advanced and a._entry_map()!=stage,"real forward dispatcher "+label)
	return check(roster()==expected,"preserved roster across map "+label)
func run() -> void:
	a=load("res://battlefield/arena.tscn").instantiate()
	root.add_child(a)
	a.set_process(false)
	a.set_physics_process(false)
	a.unlocks.saves_enabled=false
	full_override="--test-full-recruitment" in OS.get_cmdline_user_args()
	if full_override:a._recruitment_override_percent=100
	seed(20261210)
	a.rng.seed=20261210
	check(a.forest_start and a._engine6_selected,"normal native F5 start")
	# Keep the player alive through the fixture without modifying unit balance.
	a.player_hp=10000.0
	a.player_target.max_hp=10000.0
	if test_stage("forest",5):
		check(a.village is VillageEntrance,"entrance reached")
		if test_stage("entrance",7):
			check(a.village is VillageA and not a.village is VillageEntrance,"Village A reached")
			if test_stage("village",28):
				check(a.village is LordGate and a.battle.counts.x>=6 and a.battle.counts.x<=40 and a.battle.counts.y==14,"independent allied troops transferred to gate")
				if full_override:check(a.battle.counts.x==40 and a._recruitment_override_percent==100,"override persists through actual transition")
	a.free()
	await process_frame
	print("ENGINE6_VILLAGE_RECRUITMENT checks=",checks," failures=",failures)
	quit(int(failures>0))

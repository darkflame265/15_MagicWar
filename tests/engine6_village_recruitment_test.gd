extends SceneTree
# Real native ownership, authored deployment, E and stage-exit dispatch.
# Only defeat damage is injected; never mutate a dormant script mirror.
const DT:=1.0/60.0
var a
var checks:=0
var failures:=0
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
func test_stage(label: String,expected: Vector2i,enemy_count: int) -> bool:
	var stage: BattleStage=a._entry_map()
	check(stage!=null and a.battle.counts.y==enemy_count,"authored enemies "+label)
	e_key()
	check(not stage.cleared,"E blocked before victory "+label)
	a._begin_entry_combat()
	for i in 720:
		if is_instance_valid(a._engine6) or a._engine6_failed:
			break
		ticks(1)
	if not check(is_instance_valid(a._engine6) and stage.deployment.pending()==0,"native ownership after deployment "+label):
		return false
	var ids: Array[int]=[]
	for u in a._engine6.records:
		if u.team==1:
			ids.append(a._engine6.ids_by_unit[u])
	check(ids.size()==enemy_count,"enemy IDs "+label)
	for id in ids:
		check(a._engine6.host.queue_command(1,id,100000,Vector2.RIGHT),"native defeat command "+str(id))
	ticks(1)
	if not check(not is_instance_valid(a._engine6) and a.battle.counts.y==0 and not stage.cleared,"handoff, no automatic E "+label):
		return false
	var dead:=0
	for squad in a.battle.squads:
		if squad.team==1:
			for u in squad.soldiers:
				if u.hp<=0.0:
					dead+=1
	check(dead==enemy_count,"all defeated records transferred "+label)
	e_key()
	ticks(90)
	check(stage.cleared and stage.victory_recruits==enemy_count,"E recruits every defeated enemy "+label)
	check(roster()==expected,"role roster "+label+" actual="+str(roster()))
	var souls: int=a._souls.balance
	e_key()
	ticks(2)
	check(roster()==expected and stage.victory_recruits==enemy_count and a._souls.balance==souls,"repeat E cannot duplicate "+label)
	var zones: Array[Rect2]=a._stage_exit_regions()
	if not check(not zones.is_empty(),"legal forward exit "+label):
		return false
	a.bodies[0]=zones[0].get_center()
	a.old_player=a.bodies[0]
	check(a._advance_stage_exit(0.26) and a._entry_map()!=stage,"real forward dispatcher "+label)
	return check(roster()==expected,"preserved roster across map "+label)
func run() -> void:
	a=load("res://battlefield/arena.tscn").instantiate()
	root.add_child(a)
	a.set_process(false)
	a.set_physics_process(false)
	a.unlocks.saves_enabled=false
	seed(20261210)
	a.rng.seed=20261210
	check(a.forest_start and a._engine6_selected,"normal native F5 start")
	# Keep the player alive through the fixture without modifying unit balance.
	a.player_hp=10000.0
	a.player_target.max_hp=10000.0
	if test_stage("forest",Vector2i(5,0),5):
		check(a.village is VillageEntrance,"entrance reached")
		if test_stage("entrance",Vector2i(11,2),8):
			check(a.village is VillageA and not a.village is VillageEntrance,"Village A reached")
			if test_stage("village",Vector2i(39,2),28):
				check(a.village is LordGate and a.battle.counts==Vector2i(41,9),"41 allied troops transferred to gate")
	a.free()
	await process_frame
	print("ENGINE6_VILLAGE_RECRUITMENT checks=",checks," failures=",failures)
	quit(int(failures>0))

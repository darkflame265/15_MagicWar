extends SceneTree
# Production arena import only: never call campaign_set_dynamic_pursuit
# or set pursuit_enabled in the fixture. Test real F10 Practice maps.
const LOC=DevelopmentMapMenu.Location
const ROLE=BattalionBattle.Role
var checks:=0
var failures:=0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool,label: String) -> void:
	checks+=1
	if not ok:
		failures+=1
		printerr("FAIL ",label)

func ticks(a,n: int) -> void:
	for i in n:
		if paused or a._engine6_failed or a.player_hp<=0.0:break
		a._physics_process(1.0/60.0)

func target_point(a) -> Vector2:
	# Choose a clear, walkable point close to a real rear ranged soldier.
	# No scripted roster replacement or direct host mode command.
	var best:=Vector2.INF
	var score: float=-INF
	for squad in a.battle.squads:
		for u in squad.soldiers:
			if u.team!=1 or not u.active or u.hp<=0.0 or u.field_role==ROLE.TRAVELER:continue
			var row: Array=a._engine6.host.campaign_unit(a._engine6.ids_by_unit[u])
			if row.is_empty() or not row[5]:continue
			var origin: Vector2=row[1]
			for axis in [Vector2.RIGHT,Vector2.DOWN,Vector2.UP,Vector2.LEFT]:
				var point: Vector2=origin+axis*90.0
				if not a.battle.field.grow(-25.0).has_point(point):continue
				if not a.battle.cover.clear_travel(point,point+Vector2(.1,0),14):continue
				if not a.battle.cover.clear_travel(point,origin,1):continue
				var value: float=point.distance_to(a.bodies[0])+(1200.0 if u.field_role in [ROLE.RANGED,ROLE.MAGE] else 0.0)
				if value>score:
					score=value
					best=point
	return best

func exercise(a,loc: int) -> void:
	paused=false
	a._start_development_map(loc)
	a.set_process(false)
	a.set_physics_process(false)
	check(a._practice,"Practice mode "+str(loc))
	a._begin_entry_combat()
	for i in 720:
		if is_instance_valid(a._engine6) or a._engine6_failed:break
		ticks(a,1)
	check(is_instance_valid(a._engine6) and not a._engine6_failed,"real Practice native import "+str(loc))
	if not is_instance_valid(a._engine6):return
	# Let a few allied bodies actually emerge; otherwise the native lone-player
	# rule legitimately attacks the player without detaching a pursuit squad.
	for i in 180:
		if not is_instance_valid(a._engine6):return
		if a._engine6.counts.x>0:break
		ticks(a,1)
	if loc==LOC.LORD_DUEL:
		ticks(a,30)
		var f: Dictionary=a._engine6.host.frame_info()
		check(f.pressure_level==0 and f.pressure_local==0 and f.pursuing==0,"boss excluded")
		return
	check(a.battle.pursuit_enabled,"common native entry enables pursuit "+str(loc))
	var point:=target_point(a)
	if not point.is_finite() and loc in [LOC.FOREST_PATH,LOC.VILLAGE_A]:
		check(a._engine6.statistics().legacy_ai_ticks==0,"civilian specialist native owner "+str(loc))
		return
	check(point.is_finite(),"real rear point found "+str(loc))
	if not point.is_finite():return
	# Move the actual arena player body, using normal native input on each tick.
	a.bodies[0]=point
	a.old_player=point
	a.player_target.position=point
	a.player_velocity=Vector2.ZERO
	var peak:=0
	var level:=0
	var peak_hunters:=0
	var peak_local:=0
	var player_damage:=0.0
	var hp:float=a.player_hp
	var knight_ids: Array[int]=[]
	for u in a._engine6.records:
		if u.team==1 and u.field_role==ROLE.KNIGHT:
			knight_ids.append(a._engine6.ids_by_unit[u])
	var knight_pursuit:=false
	for i in 120:
		if not is_instance_valid(a._engine6) or a.player_hp<=0.0 or paused:break
		ticks(a,1)
		if not is_instance_valid(a._engine6):break
		var f:Dictionary=a._engine6.host.frame_info()
		level=maxi(level,f.pressure_level)
		peak=maxi(peak,f.pursuing+f.pressure_local)
		peak_hunters=maxi(peak_hunters,f.pursuing)
		peak_local=maxi(peak_local,f.pressure_local)
		for id in knight_ids:
			var state: Array=a._engine6.host.campaign_ranged_state(id)
			if state.size()>6 and state[6]:knight_pursuit=true
		player_damage=maxf(player_damage,hp-a.player_hp)
	print("PRACTICE_PRESSURE map=",loc," point=",point," allies=",a.battle.counts.x," enemy=",a.battle.counts.y," enabled=",a.battle.pursuit_enabled," level=",level," responders=",peak," hunters=",peak_hunters," local=",peak_local," player_damage=",player_damage)
	# Civilian-only forest has no normal combat classes; allied-free battles
	# use the existing lone-player targeting rule. Full detachments require
	# actual surviving allies and enough eligible enemy soldiers.
	if loc==LOC.LORD_HALL:
		check(not knight_ids.is_empty() and not knight_pursuit,"actual hall knights never pursue player")
		check(peak_hunters==0 and peak_local>0,"actual hall individual threat without fixed hunters")
	if loc in [LOC.LORD_GATE,LOC.LORD_COURTYARD,LOC.LORD_HALL]:
		check(level>0 and peak>0,"actual rear proximity draws native responders "+str(loc))
		check(player_damage>0.0,"player receives actual damage after rear entry "+str(loc))
		if loc in [LOC.LORD_COURTYARD,LOC.LORD_HALL]:
			check(peak_hunters==0 and peak_local>0,"actual individual response in larger map "+str(loc))
	if is_instance_valid(a._engine6):
		check(a._engine6.statistics().legacy_ai_ticks==0,"no legacy tick "+str(loc))

func run() -> void:
	var a=load("res://battlefield/arena.tscn").instantiate()
	root.add_child(a)
	a.set_process(false)
	a.set_physics_process(false)
	a.unlocks.saves_enabled=false
	for loc in [LOC.LORD_GATE,LOC.LORD_COURTYARD,LOC.LORD_HALL,LOC.VILLAGE_ENTRANCE,LOC.VILLAGE_A,LOC.FOREST_PATH,LOC.LORD_DUEL]:
		exercise(a,loc)
	a.free()
	print("ENGINE6_PRACTICE_PRESSURE checks=",checks," failures=",failures)
	quit(int(failures>0))

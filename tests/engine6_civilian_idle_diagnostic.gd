extends SceneTree
var a
func _initialize():run.call_deferred()
func run():
	a=load("res://battlefield/arena.tscn").instantiate()
	root.add_child(a)
	a.set_process(false)
	a.set_physics_process(false)
	a.unlocks.saves_enabled=false
	a._start_development_map(DevelopmentMapMenu.Location.VILLAGE_A)
	a.player_hp=10000
	a.player_target.max_hp=10000
	a._director_recovery_for_fixture = not "--historical-director-fixture" in OS.get_cmdline_user_args()
	a._begin_entry_combat()
	if not a.village is VillageA or a.village is VillageEntrance:
		printerr("FAIL wrong diagnostic map")
		a.free()
		quit(1)
		return
	var field: Rect2=a.battle.field
	var edges: Array=[]
	for wall in a.battle.cover.ruins:
		for i in range(0,wall.points.size(),2):
			edges.append([Array([wall.points[i].x,wall.points[i].y]),Array([wall.points[i+1].x,wall.points[i+1].y])])
	print("IDLE_GEOMETRY ",JSON.stringify({"low":[field.position.x,field.position.y],"high":[field.end.x,field.end.y],"edges":edges}))
	var starts: Dictionary={}
	var previous: Dictionary={}
	var idle: Dictionary={}
	var max_idle: Dictionary={}
	var trace: Array=[]
	var incoming: Dictionary={}
	var samples: Array=[]
	var verify: bool="--verify-recovery" in OS.get_cmdline_user_args()
	var observed:=0
	for tick in 1200:
		a._physics_process(1.0/60.0)
		if not is_instance_valid(a._engine6):
			if a._entry_map().cleared:break
			continue
		if tick%60!=0:continue
		observed+=1
		var h=a._engine6.host
		var roster: Array=h.campaign_roster()
		var foes: Array=[]
		for row in roster:
			var unit=a._engine6.record_for(row[0])
			if unit.team==1 and row[4]>0 and row[5]:foes.append(row)
		var stationary:=0
		var lost:=0
		var blocked:=0
		var near_idle:=0
		var rows: Array=[]
		for row in roster:
			var unit=a._engine6.record_for(row[0])
			if unit.team!=0 or row[4]<=0 or not row[5] or unit.field_role!=BattalionBattle.Role.SKELETON:continue
			var id: int=row[0]
			var point: Vector2=row[1]
			if not starts.has(id):starts[id]=point
			var step: float=point.distance_to(previous.get(id,point))
			previous[id]=point
			var ms: Array=h.campaign_melee_state(id)
			var target: int=ms[0]
			var nearest: Array=[]
			var d:=INF
			for foe in foes:
				var dist: float=point.distance_to(foe[1])
				if dist<d:d=dist;nearest=foe
			if step<1.0 and tick>0 and not foes.is_empty():
				stationary+=1
				idle[id]=int(idle.get(id,0))+1
				max_idle[id]=maxi(int(max_idle.get(id,0)),idle[id])
				if target<0:lost+=1
				if d<100:near_idle+=1
				var goal: Vector2=ms[1]
				var travel_ok: bool=a.battle.cover.clear_travel(point,goal,unit.hit_radius)
				if not travel_ok:blocked+=1
				if target<0:
					var foes_points: Array=[]
					for foe in foes:foes_points.append([foe[1].x,foe[1].y])
					samples.append({"tick":tick,"id":id,"point":[point.x,point.y],"foes":foes_points})
				if idle[id]>=2 and rows.size()<12:
					rows.append({"id":id,"p":str(point),"hp":row[4],"target":target,"goal":str(goal),"nearest":nearest[0],"gap":snappedf(d,.1),"goal_clear_script":travel_ok,"swing":str(ms[5]),"stun":str(row[9]),"idle_seconds":idle[id]})
			else:idle[id]=0
		print("IDLE_DIAG tick=",tick," alive=",a.battle.counts," stationary=",stationary," no_target=",lost," goal_blocked=",blocked," near100=",near_idle," examples=",JSON.stringify(rows))
	print("IDLE_DIAG_MAX ",JSON.stringify(max_idle))
	print("IDLE_SAMPLES ",JSON.stringify(samples))
	var failures:=0
	if verify:
		if observed!=20:failures+=1;printerr("FAIL incomplete natural village sampling")
		if not samples.is_empty():failures+=1;printerr("FAIL targetless idle in known village route")
	a.free()
	await process_frame
	if verify:print("CIVILIAN_RECOVERY_NATURAL checks=",observed+2," failures=",failures)
	quit(int(failures>0))

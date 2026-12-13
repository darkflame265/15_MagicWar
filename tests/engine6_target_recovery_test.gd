extends SceneTree
const ROLE=BattalionBattle.Role
var checks:=0
var failures:=0
var arena
func _initialize():run.call_deferred()
func check(ok: bool,label: String) -> bool:
	checks+=1
	if not ok:
		failures+=1
		printerr("FAIL ",label)
	return ok
func tick(h: IndependentBattleHost,n: int) -> void:
	for i in n:
		h.request_tick()
		h.campaign_sync()
func make_host(points: PackedVector2Array,roles: Array,teams: Array,field: Rect2,edges: PackedVector2Array,enabled: bool=true,radius: float=14.0,hp: float=100.0) -> IndependentBattleHost:
	var h:=IndependentBattleHost.new()
	var ids:=PackedInt64Array()
	var faces:=PackedVector2Array()
	var meta:=PackedFloat64Array()
	for i in points.size():
		ids.append(i+1)
		faces.append(Vector2.RIGHT if teams[i]==0 else Vector2.LEFT)
		meta.append_array(PackedFloat64Array([teams[i],roles[i],i,0,int(teams[i]==0),hp,radius,hp,1,1]))
	check(h.setup(ids,points,faces,meta,field,false,false,true,true),"native fixture setup")
	if not enabled:check(h.configure_director_recovery(false),"explicit pre-tick historical mode")
	check(h.configure_terrain(edges,true,true,true),"terrain retained")
	h.campaign_player_init(field.position+Vector2(30,30),10000,14)
	h.campaign_sync()
	return h
func village_close(edges: PackedVector2Array,enabled: bool) -> Dictionary:
	var h:=make_host(PackedVector2Array([Vector2(486.66,383.0008),Vector2(486.66,410)]),[ROLE.SKELETON,ROLE.TRAVELER],[0,1],Rect2(0,0,1920,1080),edges,enabled)
	check(h.campaign_external_hit(2,1,1.5,Vector2(486.66,383.0008),Vector2.UP),"civilian contact accepted")
	var first_hit:=-1
	for i in 180:
		tick(h,1)
		if first_hit<0 and h.campaign_unit(2)[4]<100:first_hit=i+1
	var stats:=h.statistics()
	var result={"target":h.campaign_melee_state(1)[0],"hp":h.campaign_unit(2)[4],"incoming":h.campaign_unit(1)[4],"first_hit_tick":first_hit,"anchors":stats.recovery_anchors,"attachments":stats.recovery_attachments,"queries":stats.recovery_queries}
	h.shutdown()
	return result
func corridor() -> PackedVector2Array:
	var edges:=PackedVector2Array([Vector2(0,88),Vector2(480,88),Vector2(0,104),Vector2(480,104)])
	for x in [96,192,288,384]:
		edges.append_array(PackedVector2Array([Vector2(x,0),Vector2(x,88),Vector2(x,104),Vector2(x,192)]))
	return edges
func local_threat() -> void:
	var points:=PackedVector2Array([Vector2(191,96),Vector2(201,96),Vector2(208,96)])
	var h:=make_host(points,[ROLE.SKELETON,ROLE.TRAVELER,ROLE.TRAVELER],[0,1,1],Rect2(0,0,480,192),corridor(),true,5)
	check(h.campaign_external_hit(3,1,1,points[0],Vector2.LEFT),"hostile source")
	tick(h,1)
	var s:=h.statistics()
	print("RECOVERY_THREAT ",JSON.stringify({"target":h.campaign_melee_state(1)[0],"queries":s.recovery_queries,"threats":s.recovery_threats,"anchors":s.recovery_anchors}))
	check(s.recovery_queries>0 and s.recovery_threats>0,"local query prioritized valid attacker")
	check(h.campaign_melee_state(1)[0]==3,"attacker selected over nearer civilian")
	tick(h,120)
	check(h.campaign_unit(3)[4]<100,"attacker damaged by ordinary attack")
	check(not h.configure_director_recovery(false),"cannot change recovery after ticking")
	h.shutdown()
	# A nearby hostile across a real wall must not be hit.
	h=make_host(PackedVector2Array([Vector2(230,96),Vector2(250,96)]),[ROLE.SKELETON,ROLE.TRAVELER],[0,1],Rect2(0,0,480,192),PackedVector2Array([Vector2(240,0),Vector2(240,192)]),true,5)
	tick(h,180)
	check(h.campaign_unit(2)[4]==100 and h.campaign_unit(1)[1].x<240,"wall prevents false retaliation")
	h.shutdown()
func stress() -> Dictionary:
	var points:=PackedVector2Array()
	var roles: Array=[]
	var teams: Array=[]
	var types: Array=[ROLE.SKELETON,ROLE.RANGED,ROLE.MAGE,ROLE.SHIELD,ROLE.CLERIC,ROLE.KNIGHT,ROLE.GIANT_SKELETON,ROLE.TRAVELER]
	for team in 2:
		for i in 256:
			var x:=150.0+float(i%16)*43.0 if team==0 else 1770.0-float(i%16)*43.0
			points.append(Vector2(x,180.0+float(i/16)*45.0))
			roles.append(types[i%types.size()] if team==1 else types[i%7])
			teams.append(team)
	var h:=make_host(points,roles,teams,Rect2(0,0,1920,1080),PackedVector2Array([Vector2(960,0),Vector2(960,440),Vector2(960,640),Vector2(960,1080)]),true,14,1000)
	var crossings:=0
	var finite:=true
	var last:=points.duplicate()
	for i in 240:
		tick(h,1)
		var roster:=h.campaign_roster()
		for j in roster.size():
			var p: Vector2=roster[j][1]
			finite=finite and p.is_finite()
			if (last[j].x-960)*(p.x-960)<0:
				var y: float=lerpf(last[j].y,p.y,(960-last[j].x)/(p.x-last[j].x))
				if y<440 or y>640:crossings+=1
			last[j]=p
	var s:=h.statistics()
	check(s.completed==240 and h.campaign_roster().size()==512,"512 units / 240 native ticks")
	check(finite and crossings==0,"finite movement no wall crossing")
	check(s.event_counts[1]>0 or s.event_counts[5]>0,"combat executed")
	var result={"checksum":s.checksum,"damage":s.event_counts[1],"shots":s.event_counts[5],"queries":s.recovery_queries,"candidates":s.recovery_candidates,"targets":s.recovery_targets,"projection_rays":s.recovery_projection_rays,"anchors":s.recovery_anchors,"geometry_checks":s.recovery_geometry_checks,"replans":s.recovery_replans,"director_commands":s.director_commands,"crossings":crossings}
	h.shutdown()
	return result
func blocked_approach() -> void:
	# Shared 20px route fits the doorway, but this oversized 35px body
	# cannot use it. Replanning must not teleport or attack through walls.
	var h:=make_host(PackedVector2Array([Vector2(200,144),Vector2(500,144)]),[ROLE.GIANT_SKELETON,ROLE.TRAVELER],[0,1],Rect2(0,0,600,384),PackedVector2Array([Vector2(288,0),Vector2(288,115),Vector2(288,173),Vector2(288,384)]),true,35)
	tick(h,300)
	var s:=h.statistics()
	print("RECOVERY_BLOCKED ",JSON.stringify({"position":str(h.campaign_unit(1)[1]),"replans":s.recovery_replans,"target":h.campaign_melee_state(1)[0],"hp":h.campaign_unit(2)[4]}))
	check(s.recovery_replans>0,"stalled movement triggers bounded replan")
	check(h.campaign_unit(1)[1].x<288 and h.campaign_unit(2)[4]==100,"replan preserves body clearance")
	h.shutdown()
func dense_local() -> Dictionary:
	# Sixteen isolated narrow lanes. Actual bodies fit; coarse 20px
	# navigation cannot enter them. This forces nearby search at 512 bodies.
	var edges:=PackedVector2Array()
	var points:=PackedVector2Array()
	var roles: Array=[]
	var teams: Array=[]
	for lane in range(1,17):
		var y:=float(lane)*96.0
		edges.append_array(PackedVector2Array([Vector2(0,y-18),Vector2(480,y-18),Vector2(0,y+18),Vector2(480,y+18)]))
		for x in [96,192,288,384]:
			var from_y: float=0.0 if lane==1 else y-96.0+18.0
			edges.append_array(PackedVector2Array([Vector2(x,from_y),Vector2(x,y-18)]))
			if lane==16:edges.append_array(PackedVector2Array([Vector2(x,y+18),Vector2(x,1632)]))
		for team in 2:
			for j in 16:
				points.append(Vector2(105+team*96+(j%8)*10, y+float(j/8)*10))
				roles.append(ROLE.SKELETON if team==0 else ROLE.TRAVELER)
				teams.append(team)
	var h:=make_host(points,roles,teams,Rect2(0,0,480,1632),edges,true,5,1000)
	tick(h,120)
	var s:=h.statistics()
	check(s.completed==120 and s.recovery_queries>0 and s.recovery_targets>0,"dense local recovery actually exercised")
	check(s.event_counts[1]>0,"dense recovery ordinary attacks")
	var result={"checksum":s.checksum,"queries":s.recovery_queries,"candidates":s.recovery_candidates,"targets":s.recovery_targets,"los_checks":s.recovery_los_checks,"cells":s.recovery_cells,"pruned_cells":s.recovery_pruned_cells,"damage":s.event_counts[1],"replans":s.recovery_replans,"director_commands":s.director_commands}
	h.shutdown()
	return result

func run():
	if DisplayServer.get_name()!="headless":quit(2);return
	arena=load("res://battlefield/arena.tscn").instantiate()
	root.add_child(arena)
	arena.set_process(false)
	arena.set_physics_process(false)
	arena.unlocks.saves_enabled=false
	arena._start_development_map(DevelopmentMapMenu.Location.VILLAGE_A)
	if not check(arena.village is VillageA and not arena.village is VillageEntrance,"actual village geometry"):quit(1);return
	var edges:=PackedVector2Array()
	for wall in arena.battle.cover.ruins:edges.append_array(wall.points)
	var old:=village_close(edges,false)
	var now:=village_close(edges,true)
	check(old.target==-1 and old.hp==100 and old.incoming==98,"historical failure reproduced")
	check(now.target==2 and now.hp==97 and now.incoming==98 and now.first_hit_tick<=20,"same geometry valid retaliation")
	check(now.anchors>0 and now.attachments>0,"safe anchor path used")
	print("RECOVERY_CLOSE ",JSON.stringify({"old":old,"new":now}))
	local_threat()
	blocked_approach()
	var dense:=dense_local()
	check(dense==dense_local(),"dense local exact repeated output")
	print("RECOVERY_DENSE ",JSON.stringify(dense))
	var first:=stress()
	var second:=stress()
	check(first==second,"512-unit exact deterministic repeat")
	print("RECOVERY_STRESS ",JSON.stringify(first))
	arena.free()
	await process_frame
	print("TARGET_RECOVERY checks=",checks," failures=",failures)
	quit(int(failures>0))

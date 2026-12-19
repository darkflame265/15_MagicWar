extends SceneTree
# Offline snapshot only. Use the same map selection, installed edges and bullet field as practice.
const Stage=preload("res://battlefield/expedition_prototype.gd")
const FIELD=Stage.BOUNDS

func _initialize()->void:
	run.call_deferred()

func shot(a, start:Vector2, direction:Vector2, team:int, owned:bool)->bool:
	var bullets:BulletField=a.bullets
	bullets.clear()
	bullets.spawn(start,direction*800,team,2,2,0,owned)
	var bodies:=PackedVector2Array([Vector2(-200,-200),Vector2(-300,-300)])
	bullets.advance(0.1,a.barriers,bodies,false,PackedVector4Array(),FIELD,FIELD,PackedFloat32Array([10,10]))
	var blocked:=bullets.count==0 and not bullets.impacts.is_empty()
	bullets.clear()
	return blocked

func snapshot(a,key:String)->Dictionary:
	var data:=Stage.Layout.fetch(key)
	if data.is_empty():return {}
	data.erase("_textures")
	var cover:FormationCover=a.battle.cover
	var index:=0
	var edges:=0
	for part in data.parts:
		if part.has("terrain") or part.has("anchor") or not part.get("solid",true):continue
		if index>=cover.solid_footprints.size():return {}
		var poly:=cover.solid_footprints[index]
		if poly!=Stage.Layout.polygon(part):return {}
		part.audit_polygon=[]
		for pt in poly:part.audit_polygon.append([pt.x,pt.y])
		edges+=poly.size()
		index+=1
	if index!=cover.solid_footprints.size() or edges!=cover.ruins.size():return {}
	var tested:=0
	for wall in cover.ruins:
		if wall.background_terrain or not wall.terrain or not a.barriers.walls.has(wall):return {}
		if tested>=3:continue
		var mid:Vector2=wall.points[0].lerp(wall.points[1],0.5)
		if not FIELD.grow(-60).has_point(mid) or wall.points[0].distance_to(wall.points[1])<30:continue
		var normal:Vector2=wall.points[0].direction_to(wall.points[1]).orthogonal()
		for dir:Vector2 in [normal,-normal]:
			var start:=mid-dir*40
			if not cover.clear_travel(start,start+dir,6):continue
			if cover.clear_travel(start,mid+dir*40,6):return {}
			for spec in [[0,true],[0,false],[1,false]]:
				if not shot(a,start,dir,spec[0],spec[1]):return {}
			tested+=1
			break
	data.shots=tested*3
	data.edges=edges
	data.start=[a.village.entry_point.x,a.village.entry_point.y]
	data.exit=[a.village.exit_point.x,a.village.exit_point.y]
	data.radius=FormationCover.BODY_CLEARANCE
	data.large_radius=GiantSkeleton.MOVEMENT_CLEARANCE
	return data

func run()->void:
	var args:=OS.get_cmdline_user_args()
	if args.size()!=3 or not args[2].begins_with("audit-") or not args[2].is_valid_filename():
		quit(1);return
	var loc=Stage.KEYS.find_key(args[1])
	if loc==null:
		quit(1);return
	var a=load("res://tests/engine6_scripted_input_arena.tscn").instantiate()
	root.add_child(a);a.set_process(false);a.set_physics_process(false)
	a._open_development_maps();a._development_maps._select(loc)
	var ok:=false
	if a._practice and not a.unlocks.saves_enabled and not a._engine6_failed and a._campaign_location()==loc:
		var data:=snapshot(a,args[1])
		if not data.is_empty():
			var file:=FileAccess.open("res://performance_reports/ai_dev/"+args[2]+"/layout.json",FileAccess.WRITE)
			if file:
				file.store_string(JSON.stringify(data));file.close();ok=true
	if not ok:push_error("Layout, movement or projectile registration mismatch: "+args[1])
	a.queue_free();await process_frame;quit(0 if ok else 1)

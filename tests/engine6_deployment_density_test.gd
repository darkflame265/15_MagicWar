extends SceneTree
const Deployment=preload("res://battlefield/legion_deployment.gd")
var checks:=0
var failures:=0
func _initialize() -> void:
	run.call_deferred()
func check(ok: bool,label: String) -> void:
	checks+=1
	if not ok:
		failures+=1
		if failures<12: printerr("FAIL ",label)
func run() -> void:
	var cover:=FormationCover.new(BarrierSystem.new(),false,false,false,true)
	var bounds:=Rect2(0,0,400,400)
	var center:=Vector2(200,200)
	var radius:=2.0
	var occupied:=PackedVector3Array([Vector3(center.x,center.y,.1)])
	# Exhaust exactly the authored 65 sample points; free positions remain
	# between them. The alternative sampler must not enlarge the disk.
	for ring in range(1,5):
		for sample in 16:
			var p:=center+Vector2.from_angle(sample*TAU/16)*(ring*16.0)
			occupied.append(Vector3(p.x,p.y,.1))
	var grid:=BattleSpells.LandingGrid.new(occupied)
	check(not BattleSpells.nearby_landing_grid(center,grid,bounds,cover,radius).is_finite(),"original samples blocked")
	var d:=Deployment.new()
	var point:=d._alternate_landing(PackedVector2Array([center]),grid,bounds,cover,radius)
	check(point.is_finite(),"find gap between original samples")
	check(point.distance_to(center)<=64.001 and grid.is_free(point,radius),"unchanged disk and body clearance")
	check(cover.outside_ruins(point,point,18.0).is_equal_approx(point),"terrain clearance")
	# Impossible geometry: no extra range or forced overlap; budget capped.
	grid=BattleSpells.LandingGrid.new(PackedVector3Array([Vector3(center.x,center.y,100.0)]))
	d._alternate_cursor=0
	d._alternate_budget_remaining=96
	check(not d._alternate_landing(PackedVector2Array([center]),grid,bounds,cover,radius).is_finite(),"cannot force blocked landing")
	check(d._alternate_cursor==96 and d._alternate_budget_remaining==0,"incremental budget")
	check(not d._alternate_landing(PackedVector2Array([center]),grid,bounds,cover,radius).is_finite() and d._alternate_cursor==96,"no extra work same tick")
	d._alternate_budget_remaining=96
	d._alternate_landing(PackedVector2Array([center]),grid,bounds,cover,radius)
	check(d._alternate_cursor==192,"resumes next candidate")
	check(not d._alternate_landing(PackedVector2Array([center]),grid,Rect2(0,0,2,2),cover,14.0).is_finite(),"tiny field rejected")
	# Real deployment fixture on fixed 2400x1440 field. No moving units
	# artificially free the portal neighborhoods during this measurement.
	var a=load("res://battlefield/arena.tscn").instantiate()
	root.add_child(a)
	a.set_process(false)
	a.set_physics_process(false)
	a.unlocks.saves_enabled=false
	var one:=PackedVector2Array([Vector2(240,720)])
	var three:=PackedVector2Array([Vector2(240,440),Vector2(240,720),Vector2(240,1000)])
	var before:=placement_case(one,false)
	var after:=placement_case(one,true)
	check(after>before,"other authored lanes rescue a blocked queue")
	var three_before:=placement_case(three,false)
	var three_after:=placement_case(three,true)
	check(three_after>=three_before,"distributed portals do not lose capacity")
	a.free()
	await process_frame
	print("DEPLOYMENT_DENSITY checks=",checks," failures=",failures)
	quit(int(failures>0))

func placement_case(portals: PackedVector2Array, enabled: bool) -> int:
	var b:=BattalionBattle.new()
	b.setup_gate_room(Rect2(0,0,2400,1440),BarrierSystem.new(),BattleSpells.new())
	b.squads.clear()
	b.counts=Vector2i.ZERO
	var roles: Array[BattalionBattle.Role]=[BattalionBattle.Role.SKELETON,BattalionBattle.Role.SHIELD,BattalionBattle.Role.RANGED,BattalionBattle.Role.MAGE,BattalionBattle.Role.CLERIC]
	for role in roles:
		for i in (10 if role==BattalionBattle.Role.CLERIC else 6):
			b._add_squad(0,role,Vector2(320,720),Vector2.ZERO,3 if role==BattalionBattle.Role.CLERIC else 5,true)
	var dep:=Deployment.new()
	var entry:=Vector2(200,720)
	dep.use_alternate_landing=enabled
	dep.stage(b,entry,portals)
	check(dep.pending()==150,"150 troops queued")
	dep.start(0.0)
	for tick in 720:
		dep.advance(b,entry,tick/60.0)
		if dep.pending()==0:break
	var placed:=0
	var actual:=BattleSpells.LandingGrid.new(PackedVector3Array([Vector3(entry.x,entry.y,CombatTarget.DEFAULT_HIT_RADIUS)]))
	for squad in b.squads:
		for u in squad.soldiers:
			if u.deployment_pending:continue
			var r: float=u.hit_radius
			check(b.field.grow(-(r+3)).has_point(u.position),"deployment bounds")
			check(actual.is_free(u.position,r),"no deployed body overlap")
			check(b.cover.outside_ruins(u.position,u.position,maxf(18.0,r)).is_equal_approx(u.position),"deployment terrain")
			actual.add(u.position,r)
			placed+=1
	print("DEPLOYMENT_DENSITY enabled=",enabled," portals=",portals.size()," placed=",placed," pending=",dep.pending()," alternate=",dep.alternate_landings)
	check(placed+dep.pending()==150,"roster conserved")
	# Full placement is not assumed when there is no legal space; pending
	# units remain queued, never discarded or forced onto another body.
	return placed

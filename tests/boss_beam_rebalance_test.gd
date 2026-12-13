extends SceneTree
const Mage = preload("res://battlefield/encounters/lord_mage.gd")
const Paths = preload("res://battlefield/encounters/lord_beam_paths.gd")
const DT := 1.0/60.0
var checks := 0
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL ",message)
	else:
		print("PASS ",message)

func edge(point: Vector2, bounds: Rect2) -> bool:
	return bounds.grow(0.01).has_point(point) and minf(minf(absf(point.x-bounds.position.x),absf(point.x-bounds.end.x)),minf(absf(point.y-bounds.position.y),absf(point.y-bounds.end.y)))<0.01

func geometry() -> void:
	var bounds := Rect2(120,70,1000,700)
	var origin := bounds.get_center()
	var aim := Vector2(1,0.35).normalized()
	for phase in [1,2]:
		var t: Dictionary = Mage.Patterns.profile(phase)
		check(is_equal_approx(float(t.aimed[3]),326.4 if phase==1 else 408.0),"phase %d aimed speed"%phase)
		check(is_equal_approx(float(t.ring[3]),191.2 if phase==1 else 240.0),"phase %d ring speed"%phase)
		check(int(t.convergence[1])==(3 if phase==1 else 5) and is_equal_approx(float(t.convergence[4]),420.0 if phase==1 else 546.0),"phase %d convergence balance"%phase)
		check(is_equal_approx(float(t.blade.speed),610.0 if phase==1 else 1014.0),"phase %d blade speed"%phase)
		check(t.beam[0]==3 and is_equal_approx(float(t.beam[2]),0.95 if phase==1 else 1.2),"phase %d beam count and warning"%phase)
		var paths := Paths.build(origin,aim,bounds,3,phase==2)
		check(paths.size()==3 and Paths.segments(paths).size()==(6 if phase==1 else 12),"phase %d exactly three cached rays"%phase)
		for ray in paths:
			check(ray.size()==(2 if phase==1 else 3) and ray[0]==origin and edge(ray[1],bounds),"phase %d first wall contact"%phase)
			if phase==2:
				var incoming := ray[0].direction_to(ray[1])
				var outgoing := ray[1].direction_to(ray[2])
				var normal := Vector2.RIGHT if absf(ray[1].x-bounds.end.x)<0.01 or absf(ray[1].x-bounds.position.x)<0.01 else Vector2.DOWN
				check(edge(ray[2],bounds) and outgoing.is_equal_approx(incoming-2.0*incoming.dot(normal)*normal),"one specular reflection and second wall termination")
	var corner := Paths.boundary_hit(Vector2(500,500),Vector2(1,1).normalized(),Rect2(0,0,1000,1000))
	check(corner.point.is_equal_approx(Vector2(1000,1000)) and corner.direction.is_equal_approx(Vector2(-1,-1).normalized()),"corner reflects both components once")
	var flat := Paths.segments(Paths.build(origin,aim,bounds,3,true))
	var middle := flat[0].lerp(flat[1],0.55)
	var goal := Paths.escape_goal(middle,14.0,56.0,flat,bounds)
	check(goal.is_finite() and bounds.has_point(goal) and not Paths.touches(goal,54.0,flat),"escape goal safe against all six segments")
	var crossing := PackedVector2Array([Vector2(0,100),Vector2(100,100),Vector2(100,0),Vector2(100,200)])
	check(Paths.crosses_other_ray(Vector2(60,100),Vector2(150,140),10.0,crossing),"detect travel through another ray")

func contact() -> void:
	var boss := Mage.new(Vector2(400,250),0.0)
	boss.phase=2
	boss.tuning=Mage.Patterns.PHASE_TWO
	boss.arena_field=Rect2(0,0,1000,700)
	boss.aim=Vector2(1,0.25).normalized()
	boss.spell=Mage.Spell.BEAM
	boss.aiming=true
	boss._prepare_beam()
	var warning := boss.beam_warning_segments.duplicate()
	var main := boss.beam_paths[0]
	var reflected := main[1].lerp(main[2],0.55)
	check(boss.beam_hazard_active(0.0) and boss.beam_live_segments.is_empty(),"warning paths exist before damage")
	check(boss.beam_damage_at(reflected,3.0,DT,33)==0.0,"warning alone does not hurt")
	var barriers := BarrierSystem.new()
	barriers.clock=2.0
	boss.aiming=false
	boss.beam_started=1.6
	boss.beam_until=3.0
	boss._trace_beam(Vector2(1,1),barriers,DT)
	check(boss.beam_live_segments.size()==12 and boss.beam_live_segments==warning,"all three reflected live paths exactly match warning")
	check(boss.beam_damage_at(reflected,3.0,DT,34)==5.0 and boss.beam_damage_at(reflected,3.0,DT,34)==0.0,"reflected leg damage and target cooldown")
	# Isolate one ray for exact first- and second-leg barrier behavior.
	boss.beam_paths=[main]
	boss.beam_warning_segments=Paths.segments(boss.beam_paths)
	var incoming := main[0].lerp(main[1],0.4)
	var normal := main[0].direction_to(main[1]).orthogonal()*45.0
	var wall := barriers._add_wall(0,PackedVector2Array([incoming-normal,incoming+normal]),20.0,0.0,10.0)
	boss._beam_wall_ready.clear()
	boss._trace_beam(Vector2(1,1),barriers,DT)
	check(boss.beam_live_segments.size()==2 and boss.beam_live_segments[1].distance_to(incoming)<0.01,"first-leg barrier truncates the full ray")
	check(wall.hp<20.0 and boss.beam_damage_at(reflected,3.0,DT,35)==0.0,"blocked first leg prevents reflected damage")
	barriers.walls.clear()
	var block := main[1].lerp(main[2],0.3)
	normal=main[1].direction_to(main[2]).orthogonal()*45.0
	wall=barriers._add_wall(0,PackedVector2Array([block-normal,block+normal]),20.0,0.0,10.0)
	boss._trace_beam(Vector2(1,1),barriers,DT)
	check(boss.beam_live_segments.size()==4 and boss.beam_live_segments[3].distance_to(block)<0.01,"second-leg barrier truncates reflected leg")
	check(wall.hp<20.0 and boss.beam_damage_at(reflected,3.0,DT,36)==0.0,"reflected barrier protects beyond contact")
	check(boss.beam_damage_at(main[0].lerp(main[1],0.2),3.0,DT,37)==5.0,"unblocked incoming prefix remains dangerous")
	boss.active=true
	boss.hit_lightning(barriers.clock)
	check(boss.beam_warning_segments.is_empty() and boss.beam_live_segments.is_empty() and not boss.beam_hazard_active(barriers.clock),"stun clears warning, live route and escape")

func native_practice() -> void:
	var arena = load("res://battlefield/arena.tscn").instantiate()
	root.add_child(arena)
	arena.set_process(false)
	arena.set_physics_process(false)
	arena._start_development_map(DevelopmentMapMenu.Location.LORD_DUEL)
	arena._begin_entry_combat()
	for i in 600:
		if is_instance_valid(arena._engine6) or arena._engine6_failed:
			break
		arena._physics_process(DT)
	check(is_instance_valid(arena._engine6) and arena._practice,"real practice native duel imported")
	if not is_instance_valid(arena._engine6):
		arena.free()
		return
	var core = arena._engine6
	var boss: Mage = arena.field_boss
	var unit: BattalionBattle.Soldier
	for soldier in core.records:
		if soldier.team==0 and soldier.active and soldier.hp>0.0 and arena.battle.field.grow(-100).has_point(soldier.position):
			unit=soldier
			break
	check(unit!=null,"live ally available")
	if unit==null:
		arena.free()
		return
	boss.active=true
	boss.phase=2
	boss.tuning=Mage.Patterns.PHASE_TWO
	boss.hp=300.0
	boss.awakening=false
	boss.stun_until=-INF
	boss.arena_field=arena.battle.field
	boss.spell=Mage.Spell.BEAM
	boss.aiming=true
	boss.beam_until=-INF
	boss.aim=boss.position.direction_to(unit.position)
	boss._prepare_beam()
	var before := unit.position
	var goal := boss.beam_escape_goal(before,unit.hit_radius,arena.battle.clock,arena.battle.cover)
	check(goal.is_finite() and not Paths.touches(goal,28.0+unit.hit_radius+12.0,boss.beam_warning_segments),"actual ally receives safe goal")
	var count: int=core.duel_escape_intents
	var ok := true
	for i in 30:
		if not arena._advance_engine6_duel_ai():
			ok=false
			break
	check(ok and core.duel_escape_intents>count and core.statistics().legacy_ai_ticks==0,"native escape commands without script army fallback")
	check(goal.is_finite() and unit.position.distance_to(goal)<before.distance_to(goal),"native ally moves toward safe goal")
	check(not core._duel_beam_goals.is_empty(),"escape destinations retained through the cast")
	boss.aiming=false
	boss.beam_until=-INF
	check(arena._advance_engine6_duel_ai() and core._duel_beam_goals.is_empty(),"escape cache released when attack ends")
	arena._restart_lord_duel()
	check(arena.field_boss.beam_warning_segments.is_empty() and arena.field_boss.beam_live_segments.is_empty(),"R retry starts with no stale ray")
	arena.free()

func run() -> void:
	geometry()
	contact()
	native_practice()
	print("BOSS_BEAM_REBALANCE checks=",checks," failures=",failures)
	quit(int(failures>0))

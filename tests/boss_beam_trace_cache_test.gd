extends SceneTree
const Mage=preload("res://battlefield/encounters/lord_mage.gd")
const DT:=1.0/60.0
var checks:=0
var failures:=0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool,label: String) -> void:
	checks+=1
	if not ok:
		failures+=1
		printerr("FAIL ",label)

func make_boss(phase: int, reuse: bool) -> Mage:
	var boss:=Mage.new(Vector2(400,250),0.0)
	boss.phase=phase
	boss.tuning=Mage.Patterns.profile(phase)
	boss.arena_field=Rect2(0,0,1000,700)
	boss.aim=Vector2(1,.25).normalized()
	boss.active=true
	boss.spell=Mage.Spell.BEAM
	boss.beam_started=0.0
	boss.beam_until=4.0
	boss.reuse_full_beam_trace=reuse
	boss._prepare_beam()
	return boss

func packet(boss: Mage) -> Array:
	var rows: Array=[]
	for segment in boss._beam_draw_segments:
		rows.append([segment.a,segment.b,segment.age,segment.blocked])
	return rows

func pair(phase: int) -> void:
	var original:=make_boss(phase,false)
	var candidate:=make_boss(phase,true)
	var old:=BarrierSystem.new()
	var new:=BarrierSystem.new()
	var ray:=original.beam_paths[0]
	var incoming:=ray[0].lerp(ray[1],.4)
	var incoming_normal:=ray[0].direction_to(ray[1]).orthogonal()*50.0
	var target:=ray[0].lerp(ray[1],.7)
	if phase==2:target=ray[1].lerp(ray[2],.7)
	var walls: Array[BarrierSystem.Wall]=[]
	for tick in range(210):
		var time:=tick*DT
		old.clock=time
		new.clock=time
		if tick==42:
			for barriers in [old,new]:
				walls.append(barriers._add_wall(0,PackedVector2Array([incoming-incoming_normal,incoming+incoming_normal]),20.0,.15,4.0))
		if tick==95:
			old.walls.clear()
			new.walls.clear()
			walls.clear()
		if tick==120 and phase==2:
			var at:=ray[1].lerp(ray[2],.3)
			var normal:=ray[1].direction_to(ray[2]).orthogonal()*50.0
			for barriers in [old,new]:
				walls.append(barriers._add_wall(0,PackedVector2Array([at-normal,at+normal]),20.0,0.0,4.0))
		if tick==165:
			old.walls.clear()
			new.walls.clear()
			walls.clear()
		original._trace_beam(target,old,DT)
		candidate._trace_beam(target,new,DT)
		check(original.beam_live_segments==candidate.beam_live_segments and packet(original)==packet(candidate),"phase %d tick %d exact geometry and visual packet"%[phase,tick])
		check(original.beam_damage==candidate.beam_damage and original.beam_damage_at(target,14.0,DT,91)==candidate.beam_damage_at(target,14.0,DT,91),"phase %d tick %d exact damage cooldown"%[phase,tick])
		if not walls.is_empty():
			check(walls[0].hp==walls[1].hp,"phase %d tick %d exact barrier damage"%[phase,tick])
	check(candidate.beam_full_trace_hits>0 and candidate.beam_full_trace_builds>=2,"phase %d cache hit and rebuild after barrier"%phase)
	candidate.hit_lightning(new.clock)
	check(not candidate._beam_full_ready and candidate.beam_live_segments.is_empty() and candidate._beam_draw_segments.is_empty(),"phase %d interrupt invalidates"%phase)
	candidate.aim=Vector2(-1,.4).normalized()
	candidate._prepare_beam()
	candidate.beam_started=new.clock-.5
	candidate.beam_until=new.clock+1.0
	candidate._trace_beam(Vector2.INF,new,DT)
	check(candidate.beam_live_segments==candidate.beam_warning_segments and candidate._beam_full_ready,"phase %d new cast rebuilds"%phase)

func run() -> void:
	pair(1)
	pair(2)
	print("BOSS_BEAM_TRACE_CACHE checks=",checks," failures=",failures)
	quit(int(failures>0))

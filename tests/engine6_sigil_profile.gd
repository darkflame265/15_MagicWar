extends "res://tests/engine6_boss_overlay_profile.gd"
const Mage=preload("res://battlefield/encounters/lord_mage.gd")
const Pattern=preload("res://battlefield/encounters/boss_pattern_field.gd")
func configure(enabled: bool) -> void:
	super.configure(true)
	a._perf_retain_lord_sigil=enabled
	if a.field_boss is Mage:
		a.field_boss.pattern_field.reuse_cross_pairs=enabled

func setup_normal(location: int,phase: int) -> bool:
	var ok:=super.setup_normal(location,phase)
	if ok and a.field_boss is Mage:a.field_boss.pattern_field.reuse_cross_pairs=a._perf_retain_lord_sigil
	return ok

func check_cross_pairs() -> void:
	var pattern=Pattern.new()
	var t:=10.0
	pattern.add_line(Vector2(0,5),Vector2(100,5),20,t,.6,1,Color.WHITE)
	pattern.add_line(Vector2(30,0),Vector2(30,100),20,t+.0005,.6,1,Color.WHITE)
	pattern.add_line(Vector2(70,0),Vector2(70,100),20,t,.6,1,Color.WHITE)
	var pairs: Array=pattern.cross_pairs()
	check(pairs.size()==1 and pairs[0][0]==Vector2(30,5),"first vertical order and tolerance")
	var builds: int=pattern.cross_rebuilds
	for i in 40:pattern.cross_pairs()
	check(pattern.cross_rebuilds==builds,"cross cached between topology changes")
	pattern.add_line(Vector2(0,7),Vector2(100,7),20,t,.6,1,Color.WHITE)
	check(pattern.cross_pairs().size()==2,"new horizontal invalidates")
	pattern.advance(12.0,Vector2(10,10),2.0)
	check(pattern.cross_pairs().is_empty(),"expired pair removed")
	pattern.add_line(Vector2.ZERO,Vector2.ZERO,20,t,.6,1,Color.WHITE)
	check(pattern.cross_pairs().size()==1,"degenerate original behavior")
	pattern.clear()
	check(pattern.cross_pairs().is_empty(),"clear invalidates")

func verify_pair(phase: int) -> void:
	check_cross_pairs()
	if not check(setup_normal(LOC.LORD_DUEL,phase),"sigil setup"):return
	var boss: Mage=a.field_boss
	CombatEffects.pause_clock()
	a._perf_render_fraction_override=.5
	a._hud_metrics_at=Time.get_ticks_usec()+100000000
	var t: float=a.barriers.clock
	var p: Vector2=boss.position
	boss.pattern_field.clear()
	boss.aiming=false
	boss.wave=0
	boss.release_at=-INF
	boss.beam_until=-INF
	for tag in ["idle","cast","release"]:
		if tag=="cast":
			boss.aiming=true
			boss.spell=Mage.Spell.BEAM
			boss.aim=Vector2.RIGHT.rotated(.4)
			boss.cast_at=t-.2
			boss.cast_duration=.6
			boss._prepare_beam()
			boss.pattern_field.add_line(p-Vector2(300,0),p+Vector2(300,0),25,t-.2,.6,1,Color.WHITE)
			boss.pattern_field.add_line(p-Vector2(0,300),p+Vector2(0,300),25,t-.2,.6,1,Color.WHITE)
		elif tag=="release":
			boss.aiming=false
			boss.release_at=t-.08
			boss.beam_until=t+.2
			boss.beam_started=t-.2
			boss._trace_beam(a.bodies[0],a.barriers,0.0)
		for mode in [false,true]:
			configure(mode)
			a._lord_layer_owner=0
			for i in 5:
				a._process(0.0)
				await drawn()
			await capture("sigil%d_%s_%s"%[phase,tag,str(mode)])
			if mode and tag=="cast":
				var before: Array=[a._lord_sigil_draws,a._lord_cue_draws,boss.pattern_field.cross_rebuilds]
				a.barriers.clock=t+.01
				a._process(0.0)
				await drawn()
				check(before==[a._lord_sigil_draws,a._lord_cue_draws,boss.pattern_field.cross_rebuilds],"unchanged geometry across clock tick")
				a.barriers.clock=t
	CombatEffects.resume_clock()
	a._hud_metrics_at=0
	a._perf_render_fraction_override=-1.0
	a._stop_engine6()
	await drawn()

func run_sample(spec: Array) -> void:
	# Parent setup creates a new boss. The switch persists in arena;
	# cross topology cache is independently checked on explicit fixtures.
	configure(spec[4])
	var before: Array=[a._lord_sigil_draws,a._lord_sigil_effect_draws,a._lord_cue_draws,a._lord_layer_draws]
	await super.run_sample(spec)
	var after: Array=[a._lord_sigil_draws,a._lord_sigil_effect_draws,a._lord_cue_draws,a._lord_layer_draws]
	var counts: Array=[]
	for i in before.size():counts.append(after[i]-before[i])
	pairs.append({"label":spec[0]+"_sigil","counts":counts})
	print("SIGIL_COUNTS ",spec[0]," ",counts)

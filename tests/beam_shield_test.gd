extends "res://tests/engine6_campaign_practice_parity_test.gd"
const Mage=preload("res://battlefield/encounters/lord_mage.gd")
const Pattern=preload("res://battlefield/encounters/boss_pattern_field.gd")
const DT=1.0/60.0

func boss_rays() -> void:
	var boss:=Mage.new(Vector2.ZERO,0.0)
	var barriers:=BarrierSystem.new()
	var guard:=PlayerShield.new()
	var center:=Vector2(300,100)
	boss.player_beam_guard=guard
	boss.phase=2
	boss.tuning=Mage.Patterns.PHASE_TWO
	var path:=PackedVector2Array([Vector2(0,100),Vector2(600,100),Vector2(600,500)])
	boss.beam_paths=[path,path.duplicate()]
	boss.beam_started=0.0
	boss.beam_until=2.0
	barriers.clock=0.4
	barriers.mana[0]=30.0
	guard.press(30.0)
	boss._trace_beam(center,barriers,DT)
	check(boss.beam_live_segments.size()==4 and boss.beam_live_segments[1].is_equal_approx(Vector2(204,100)),"both rays clipped to ring; reflections removed")
	check(barriers.mana[0]==25.0 and boss.beam_damage==0.0,"same tick two rays cost one pulse")
	check(boss.beam_damage_at(Vector2(220,100),3,DT,11)==0.0 and boss.beam_damage_at(Vector2(100,100),3,DT,12)==5.0,"behind tip safe, prefix dangerous")
	barriers.clock=0.5
	boss._trace_beam(center+Vector2(10,0),barriers,DT)
	check(barriers.mana[0]==25.0 and boss.beam_live_segments[1].is_equal_approx(Vector2(214,100)),"moving tip updates without extra charge")
	barriers.clock=0.91
	barriers.mana[0]=5.0
	boss._trace_beam(center,barriers,DT)
	check(barriers.mana[0]==0.0 and not guard.active and boss.beam_damage==0.0 and boss.beam_live_segments.size()==4,"exact last pulse blocked for both rays")
	barriers.clock=0.93
	boss._trace_beam(center,barriers,DT)
	check(boss.beam_live_segments.size()==8 and boss.beam_damage==5.0,"next tick full route and damage resume")
	guard.press(2.0)
	barriers.mana[0]=2.0
	barriers.clock=1.5
	boss._trace_beam(center,barriers,DT)
	check(not guard.active and barriers.mana[0]==0.0 and boss.beam_live_segments.size()==8 and boss.beam_damage==5.0,"insufficient mana passes pulse")
	var field:=Pattern.new()
	field.add_line(Vector2(0,100),Vector2(600,100),30.0,0,1,3,Color.WHITE)
	field.add_line(Vector2(300,-200),Vector2(300,500),30.0,0,1.25,3,Color.WHITE)
	guard.press(20.0)
	barriers.mana[0]=20.0
	check(field.beam_threat(center,3.0,0.95) and field.beam_threat_cost(center,3.0,0.95)==3.0,"cross imminent threat uses actual cost")
	check(field.advance(0.95,center,3.0,guard,barriers)==0 and barriers.mana[0]==20.0,"warning free")
	field.advance(1.02,center,3.0,guard,barriers)
	check(field.hazards[0].blocked and field.hazards[0].live_end.is_equal_approx(Vector2(204,100)),"cross visible prefix during extension")
	check(field.advance(1.06,center,3.0,guard,barriers)==0 and barriers.mana[0]==17.0 and field.shield_blocks==1,"cross single pulse and feedback event")
	check(field.damage_at(Vector2(220,100),3.0)==0.0 and field.damage_at(Vector2(100,100),3.0)==3.0,"cross uses same cutoff for allies")
	field.advance(1.10,center+Vector2(10,0),3.0,guard,barriers)
	check(barriers.mana[0]==17.0 and field.hazards[0].live_end.is_equal_approx(Vector2(204,100)) and field.shield_blocks==0,"cross retains paid collision, no repeated pulse or cue")
	guard.release()
	field.advance(1.12,center,3.0,guard,barriers)
	check(field.hazards[0].blocked and field.hazards[0].live_end.is_equal_approx(Vector2(204,100)) and field.fired_hazards.is_empty(),"released shield retains blocked afterimage; no retroactive hit")
	check(is_equal_approx(float(field.hazards[0].end)-float(field.hazards[0].fire),0.50),"cross 0.50s visual life")
	check(Pattern.cross_opacity(0.05)>Pattern.cross_opacity(0.20) and Pattern.cross_opacity(0.30)>0.5 and Pattern.cross_opacity(0.50)==0.0,"bright pulse, dim hold, fade by 0.50s")
	guard.press(3.0)
	barriers.mana[0]=3.0
	check(field.advance(1.31,center,3.0,guard,barriers)==0 and not guard.active and barriers.mana[0]==0.0,"vertical cross exact depletion")
	field.advance(1.49,center,3.0,guard,barriers)
	check(field.hazards.size()==2 and field.fired_hazards.is_empty(),"cross retained past old 0.28s with no damage")
	field.advance(1.51,center,3.0,guard,barriers)
	check(field.hazards.size()==1 and field.fired_hazards.is_empty(),"cross expires at 0.50s")
	check(PlayerShield.beam_contact(Vector2(0,200),Vector2(600,200),center,96,10)<INF,"wide grazing beam")
	check(PlayerShield.beam_contact(center,center+Vector2.RIGHT*300,center,96,10)==0.0,"inside-origin blocked")
	field.clear()
	var diagonal:=Vector2(1,1).normalized()
	field.add_line(center-diagonal*400,center+diagonal*400,35.0,0,1,4,Color.WHITE)
	guard.press(4.0)
	barriers.mana[0]=4.0
	check(field.beam_threat_cost(center,3.0,0.95)==4.0,"phase two diagonal actual threat cost")
	check(field.advance(1.06,center,3.0,guard,barriers)==0 and barriers.mana[0]==0.0 and field.shield_blocks==1,"diagonal exact block")
	check(field.hazards[0].live_end.distance_to(center-diagonal*96.0)<0.01,"diagonal visual clipped at ring")
	field.clear()
	field.add_line(center-diagonal*400,center+diagonal*400,35.0,0,1,4,Color.WHITE)
	guard.press(3.0)
	barriers.mana[0]=3.0
	check(field.advance(1.06,center,3.0,guard,barriers)==4.0 and barriers.mana[0]==0.0 and field.shield_blocks==0 and not field.hazards[0].blocked,"insufficient diagonal mana allows hit and no success cue")
	check(field.advance(1.31,center,3.0,guard,barriers)==0.0 and field.fired_hazards.is_empty(),"diagonal afterimage harmless")

func player_ray(a,label: String) -> void:
	var boss: FieldBoss=a.field_boss
	boss.active=true
	var center: Vector2=boss.attack_center()
	var origin:=center-Vector2(300,0)
	var w:BattleWeapons=a.weapons
	var guard=boss.personal_shield
	a.battle.collect_bodies(a.bodies[0],boss,3.0)
	a.barriers.walls.clear()
	a.bullets.damage_by_body.resize(a.battle.collision_positions.size())
	a.bullets.damage_by_body.fill(0.0)
	a.bullets.player_damage_by_body.resize(a.battle.collision_positions.size())
	a.bullets.player_damage_by_body.fill(0.0)
	w.beam_boss_guard=guard
	w.beam_boss_center=center
	guard.mana=20.0
	guard.react_to_beam(1.0,1)
	check(guard.shield.active,label+" boss reacts to beam")
	var contact:=w.trace_arcane_beam(origin,Vector2.RIGHT,500,23,5,a.battle,a.barriers,a.bullets,{}, {},{},1.0)
	check(contact.y==-2 and is_equal_approx(contact.x,204.0) and guard.mana==15.0,label+" boss ring stops player beam")
	check(a.bullets.damage_by_body[a.battle.boss_body]==0.0,label+" no boss HP damage")
	contact=w.trace_arcane_beam(origin,Vector2.RIGHT,500,23,5,a.battle,a.barriers,a.bullets,{}, {},{},1.0)
	check(contact.y==-2 and guard.mana==15.0,label+" same pulse dedup")
	guard.mana=5.0
	contact=w.trace_arcane_beam(origin,Vector2.RIGHT,500,23,5,a.battle,a.barriers,a.bullets,{}, {},{},1.09)
	check(contact.y==-2 and guard.mana==0.0 and not guard.shield.active,label+" exact boss shield depletion")
	contact=w.trace_arcane_beam(origin,Vector2.RIGHT,500,23,5,a.battle,a.barriers,a.bullets,{}, {},{},1.18)
	check(contact.y==a.battle.boss_body and a.bullets.damage_by_body[a.battle.boss_body]==5.0,label+" next pulse hits boss")
	guard.react_to_beam(1.2,1)
	check(not guard.shield.active,label+" boss cooldown respected")
	guard.reset()
	w.beam.clear()
	w.beam.fire(4,origin,center,PackedVector2Array([origin]),2.0,600)
	a.barriers.clock=2.01
	check(w.beam_threat_to_boss(a.battle,a.barriers,center,boss.attack_radius()),label+" actual active beam threat")
	guard.react_to_beam(2.01,1)
	w.beam.advance(2.05,a.battle,a.barriers,a.bullets,0.0,w.trace_arcane_beam,w.beam_guard_preview)
	check(w.beam._active[0]._shield_contacts[0]==1 and guard.mana==15.0,label+" actual beam pulse and clipped visual")
	guard.shield.release()
	w.beam.advance(2.06,a.battle,a.barriers,a.bullets,0.0,w.trace_arcane_beam,w.beam_guard_preview)
	check(w.beam._active[0]._shield_contacts[0]==0 and w.beam._active[0]._lengths[0]>204.0,label+" visual reextends between pulses")
	w.beam.clear()
	guard.reset()
	a.run_items.acquire("auto_shield")
	a.barriers.mana[0]=20.0
	a._update_duel_auto_shield(DT,false,true)
	check(a.player_shield.automatic and a.player_shield.active,label+" Guardian Ring reacts to beam")
	a.player_shield.reset()
	a.barriers.mana[0]=3.5
	a._update_duel_auto_shield(DT,false,true,3.0)
	check(a.player_shield.automatic and a.player_shield.active and is_equal_approx(a.barriers.mana[0],3.3),label+" exact cross cost threshold and one upkeep")
	a.player_shield.reset()

func run() -> void:
	boss_rays()
	var a=load("res://tests/engine6_scripted_input_arena.tscn").instantiate()
	root.add_child(a)
	a.set_process(false)
	a.set_physics_process(false)
	a._campaign_unlocks=BattleUnlocks.new()
	a._campaign_unlocks.saves_enabled=false
	for practice in [false,true]:
		setup_mode(a,LOC.LORD_DUEL,practice)
		player_ray(a,str(practice))
	a.free()
	print("BEAM_SHIELD checks=",checks," failures=",failures)
	quit(int(failures>0))

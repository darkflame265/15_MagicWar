extends "res://tests/engine6_campaign_practice_parity_test.gd"

func host_fixture() -> IndependentBattleHost:
	var h:=IndependentBattleHost.new()
	var field:=Rect2(0,0,1600,900)
	var meta:=PackedFloat64Array([0,ROLE.SKELETON,0,0,1,100,14,100,1,1,1,ROLE.MAGE,1,0,0,100,14,100,1,1])
	check(h.setup(PackedInt64Array([1,2]),PackedVector2Array([Vector2(400,400),Vector2(700,400)]),PackedVector2Array([Vector2.RIGHT,Vector2.LEFT]),meta,field,false,false,true,true),"native fixture")
	h.campaign_player_init(Vector2(100,100),200,14)
	h.campaign_set_mage_projectiles(true)
	return h

func step(h: IndependentBattleHost) -> bool:
	if not h.request_tick():return false
	h.campaign_sync()
	return true

func run() -> void:
	var a:=host_fixture()
	var b:=host_fixture()
	check(b.campaign_navigation_select(1),"select navigation")
	var matched:=true
	var moved:=false
	var melee:=false
	var mage:=false
	var beam:=false
	for i in 240:
		if i==0:
			for h in [a,b]:
				h.campaign_arcane_beam(1,PackedVector2Array([Vector2(600,400)]),Vector2(950,400),2,1000,false,Rect2(0,0,1600,900),false,0)
		if not step(a) or not step(b):
			check(false,"native tick");break
		matched=matched and a.statistics().checksum==b.statistics().checksum
		var row:=b.campaign_navigation_debug(1)
		moved=moved or (row.size()==5 and row[0] and (row[1] as Vector2).is_finite() and (row[2] as Vector2).is_finite())
		for ev in b.campaign_events():
			if ev[0]==1 and ev.size()>8:
				melee=melee or ev[8]==1
				mage=mage or ev[8]==2
				beam=beam or absi(ev[8])>=100
		a.campaign_events()
	check(matched,"debug selection preserves all simulation checksums")
	check(moved,"real requested goal and movement waypoint recorded")
	check(a.campaign_navigation_debug(1).is_empty(),"disabled has no selected telemetry")
	# A mage may evade a skeleton indefinitely. Isolate a real melee contact.
	var close:=IndependentBattleHost.new()
	check(close.setup(PackedInt64Array([1,2]),PackedVector2Array([Vector2(400,400),Vector2(430,400)]),PackedVector2Array([Vector2.RIGHT,Vector2.LEFT]),PackedFloat64Array([0,ROLE.SKELETON,0,0,1,100,14,100,1,1,1,ROLE.SKELETON,1,0,0,100,14,100,1,1]),Rect2(0,0,1600,900),false,false,true,true),"melee contact fixture")
	close.campaign_player_init(Vector2(100,100),200,14)
	for i in 120:
		if not step(close):break
		for ev in close.campaign_events():
			if ev[0]==1 and ev.size()>8 and ev[8]==1:melee=true
		if melee:break
	close.shutdown()
	check(melee,"actual melee damage carries effect metadata")
	check(mage,"actual mage damage carries effect metadata")
	check(beam,"actual arcane beam damage carries effect metadata")
	check(b.campaign_navigation_select(0),"clear selection")
	step(b)
	check(b.campaign_navigation_debug(1).is_empty(),"clear removes packet")
	a.shutdown()
	b.shutdown()
	var arena=load("res://tests/engine6_scripted_input_arena.tscn").instantiate()
	root.add_child(arena)
	arena.set_process(false)
	arena.set_physics_process(false)
	arena._campaign_unlocks=BattleUnlocks.new()
	arena._campaign_unlocks.saves_enabled=false
	for practice in [false,true]:
		setup_mode(arena,LOC.LORD_HALL,practice)
		arena._begin_entry_combat()
		for i in 720:
			if is_instance_valid(arena._engine6) or arena._engine6_failed:break
			ticks(arena,1)
		check(is_instance_valid(arena._engine6),"real native hall owner")
		if not is_instance_valid(arena._engine6):continue
		var id:=0
		for u in arena._engine6.records:
			if u.team==1 and u.field_role==ROLE.MAGE:
				id=arena._engine6.ids_by_unit[u]
				break
		var pose: Array=arena._engine6.host.campaign_unit(id)
		if pose.is_empty():
			check(false,"real mage pose");continue
		arena.camera.position=pose[1]
		arena.camera.force_update_scroll()
		arena.show_battle_debug=true
		arena._update_inspection(arena.get_canvas_transform()*pose[1],1.0,true)
		check(arena._navigation_debug_id==id and not arena._inspection_visible and arena._inspected_target==null,"opt-in debug dispatch without combat tooltip")
		ticks(arena,1)
		check(not arena._engine6.host.campaign_navigation_debug(id).is_empty(),"shared snapshot telemetry")
		arena._clear_inspection_input()
		ticks(arena,1)
		check(arena._engine6.host.campaign_navigation_debug(id).is_empty(),"cleared shared selection")
	arena.free()
	print("ENGINE6_NAVIGATION_IMPACT checks=",checks," failures=",failures)
	quit(int(failures>0))

extends "res://tests/engine6_fixed_trace_profile.gd"
func mirror_state()->Array:
	var result:Array=[]
	for u in a._engine6.records:
		result.append([u.position,u.previous,u.velocity,u.attack_direction,u.hp,u.active,u.support.shield,u.support.shield_until,u.support.power_until,u.stun_until,u.slowed_until,u.guard_facing,u.last_damage_at,u.hit_at])
	return result
func run()->void:
	a=load("res://battlefield/arena.tscn").instantiate()
	root.add_child(a)
	a.set_process(false)
	a.set_physics_process(false)
	a.set_process_input(false)
	a.set_process_unhandled_input(false)
	a.unlocks.saves_enabled=false
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_NO_FOCUS,true)
	await process_frame
	a._close_development_maps()
	var results:Array=[]
	for phase in [1,2]:
		CombatEffects._profile_clock_usec=100000000
		if not check(setup_normal(LOC.LORD_DUEL,phase),"setup duel"):break
		var bridge=a._engine6
		var times:Array=[PackedFloat64Array(),PackedFloat64Array()]
		for tick in 120:
			ticks(1)
			var checksum:String=bridge.host.statistics().checksum
			var expected:Array=[]
			for k in 2:
				var mode:int=(tick+k)%2
				bridge.use_packed_mirror=mode==1
				var start:=Time.get_ticks_usec()
				check(bridge.mirror_specialist(a.battle),"mirror")
				times[mode].append((Time.get_ticks_usec()-start)/1000.0)
				var state:=mirror_state()
				if k==0:expected=state
				else:check(state==expected,"exact mirror state")
				check(bridge.host.statistics().checksum==checksum,"native unchanged")
		bridge.use_packed_mirror=true
		var row:Dictionary={"phase":phase,"reference":distribution(times[0]),"candidate":distribution(times[1])}
		results.append(row)
		print("MIRROR_PROFILE ",JSON.stringify(row))
		a._stop_engine6()
	CombatEffects._profile_clock_usec=-1
	a.free()
	print("MIRROR_PROFILE_DONE checks=",checks," failed=",failed)
	quit(int(failed or results.size()!=2))

extends "res://tests/engine6_b_validation.gd"
# No detailed frame log. Headless 60 simulated seconds per cycle, not
# GPU/working-set or wall-clock endurance certification.
var results: Array=[]
func run() -> void:
	a=load("res://battlefield/arena.tscn").instantiate()
	root.add_child(a)
	a.set_process(false)
	a.set_physics_process(false)
	a.set_process_input(false)
	a.set_process_unhandled_input(false)
	a.unlocks.saves_enabled=false
	await process_frame
	if a._development_maps!=null:a._close_development_maps()
	for cycle in 2:
		if not check(setup_roster(5000),"5000 setup "+str(cycle)):break
		a._combat_profile.enabled=false
		a._combat_profile.frame_rows.clear()
		a._combat_profile.samples.clear()
		a._combat_profile.ai_tick_samples.clear()
		var ids: Array[int]=[]
		var target:=Vector2.INF
		for u in a._engine6.records:
			if u.team==1 and not target.is_finite():
				target=a._engine6.host.campaign_unit(a._engine6.ids_by_unit[u])[1]
			if u.team==0 and u.undead and ids.size()<40:
				ids.append(a._engine6.ids_by_unit[u])
		var initial: String=a._engine6.statistics().checksum
		memory_sample("cycle_%d_start"%cycle)
		for i in 3600:
			if i==140:
				for id in ids:a._engine6.host.queue_command(1,id,100000,Vector2.RIGHT)
			if i==175:a._engine6_raise()
			if i%360==195:a.player_shield.press(a.barriers.mana[0])
			if i%360==255:a.player_shield.release()
			if target.is_finite() and i%36==0 and a.barriers.clock>=a.fire_at:
				a.weapons.selected=BattleWeapons.Weapon.LASER
				a._engine6_fire_weapon(a.bodies[0].direction_to(target))
			ticks(1)
			a._process(DT)
			if i%30==0:await process_frame
			if (i+1)%600==0:
				memory_sample("cycle_%d_tick_%d"%[cycle,i+1])
			if not is_instance_valid(a._engine6):
				check(false,"native owner lost")
				break
		if failed:break
		var stats: Dictionary=a._engine6.statistics()
		check(stats.legacy_ai_ticks==0,"native ticks only")
		check(a._combat_profile.frame_rows.is_empty() and a._combat_profile.samples.is_empty(),"no accumulated profiler data")
		results.append({"cycle":cycle,"initial_checksum":initial,"final_checksum":stats.checksum,"legacy_ticks":stats.legacy_ai_ticks,"event_counts":stats.event_counts})
		var refs: Array[WeakRef]=[weakref(a.battle),weakref(a._engine6),weakref(a._engine6.host)]
		a._reset_forest()
		a._process(DT)
		for i in 8:await process_frame
		check(refs.all(func(r):return r.get_ref()==null),"reset releases old battle")
		memory_sample("cycle_%d_reset"%cycle)
	a.free()
	await process_frame
	memory_sample("arena_free")
	var f:=FileAccess.open("user://engine6_no_profile_memory.json",FileAccess.WRITE)
	if f!=null:
		f.store_string(JSON.stringify({"results":results,"memory":memory,"checks":checks,"failed":failed},"  "))
		f.close()
	else:failed=true
	print("NO_PROFILE_MEMORY checks=",checks," failed=",failed," cycles=",results.size())
	quit(int(failed or results.size()!=2))

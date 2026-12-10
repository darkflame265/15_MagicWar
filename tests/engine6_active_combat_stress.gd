extends SceneTree
# Real courtyard geometry and mixed roster, scripted native skill workload.
# Durable HP keeps the workload stable; not an actual rendered FPS benchmark.
const DT := 1.0/60.0
var failed := false

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var a=load("res://battlefield/arena.tscn").instantiate()
	root.add_child(a)
	a.set_process(false)
	a.set_physics_process(false)
	a.unlocks.saves_enabled=false
	var results: Array=[]
	for count in [1000,2000]:
		a._start_campaign_profile("courtyard",PackedStringArray(["--campaign-mode=engine6","--campaign-count="+str(count),"--campaign-durable-roster","--campaign-headless"]))
		a.set_process(false)
		a.set_physics_process(false)
		a._combat_profile.enabled=false
		a._physics_process(DT)
		if not is_instance_valid(a._engine6):
			failed=true
			break
		var h: IndependentBattleHost=a._engine6.host
		var enemy := Vector2.INF
		var graves := 0
		for unit in a._engine6.records:
			if unit.team==1 and not enemy.is_finite():
				enemy=unit.position
			if unit.team==0 and unit.undead and graves<40:
				h.queue_command(1,a._engine6.ids_by_unit[unit],100000,Vector2.RIGHT)
				graves+=1
		var peak_bullets := 0
		var samples := PackedFloat64Array()
		var present := PackedFloat64Array()
		var min_allies: int = count/2
		var raised := false
		var q_casts := 0
		var shots := 0
		for tick in 360:
			if tick==35:
				a._engine6_raise()
			if tick==60:
				a.player_shield.press(a.barriers.mana[0])
			if tick==140:
				a.player_shield.release()
			if tick==80:
				a._engine6_lightning_input(true,enemy)
				q_casts+=1
			if tick%9==0:
				var origin: Vector2=a.bodies[0]
				var axis := origin.direction_to(enemy)
				a._engine6.weapon(1,origin+axis*24,axis,2.0,1280.0,1.5)
				shots+=1
			if tick%60==20:
				h.campaign_lightning_field(enemy)
			var started := Time.get_ticks_usec()
			a._physics_process(DT)
			samples.append((Time.get_ticks_usec()-started)/1000.0)
			if not is_instance_valid(a._engine6):
				failed=true
				break
			peak_bullets=maxi(peak_bullets,a._engine6.bullet_count)
			min_allies=mini(min_allies,a._engine6.counts.x)
			if tick>35 and a._engine6.counts.x>min_allies:
				raised=true
			started=Time.get_ticks_usec()
			a._engine6.present(0.5)
			present.append((Time.get_ticks_usec()-started)/1000.0)
		if not is_instance_valid(a._engine6):
			break
		samples.sort()
		present.sort()
		var stats: Dictionary=a._engine6.statistics()
		var n:=samples.size()
		var result: Dictionary={"units":count,"ticks":n,"physics_mean_ms":sum_samples(samples)/n,"physics_p99_ms":samples[ceili(n*.99)-1],"physics_max_ms":samples[-1],"present_mean_ms":sum_samples(present)/n,"present_max_ms":present[-1],"peak_bullets":peak_bullets,"graves":graves,"min_allies":min_allies,"raised":raised,"shots_requested":shots,"q_requested":q_casts,"legacy_ai_ticks":stats.legacy_ai_ticks}
		print("ACTIVE_STRESS "+JSON.stringify(result))
		results.append(result)
		failed=failed or stats.legacy_ai_ticks!=0 or not raised or n!=360
		a._stop_engine6()
	a.free()
	var f:=FileAccess.open("user://engine6_active_combat_stress.json",FileAccess.WRITE)
	if f!=null:
		f.store_string(JSON.stringify(results,"  "))
		f.close()
	else:
		failed=true
	print("ENGINE6_ACTIVE_STRESS failed=",failed)
	quit(int(failed))

func sum_samples(values: PackedFloat64Array) -> float:
	var total:=0.0
	for v in values:
		total+=v
	return total

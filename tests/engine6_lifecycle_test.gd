extends SceneTree
# Real map switch and restart paths, with explicit weak-reference lifetime checks.
const DT:=1.0/60.0
const LOC=DevelopmentMapMenu.Location
var checks:=0
var failures:=0
var a
var observations: Array=[]

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool,label: String) -> void:
	checks+=1
	if not ok:
		failures+=1
		printerr("FAIL ",label)

func tick(n: int) -> void:
	for i in n:
		a._physics_process(DT)

func start(location: int) -> bool:
	a._development_maps._campaign_ai.select(5)
	a._development_maps._campaign_record.button_pressed=false
	a._start_development_map(location)
	a.set_process(false)
	a.set_physics_process(false)
	a.unlocks.saves_enabled=false
	a.player_hp=10000.0
	a.player_target.max_hp=10000.0
	a._begin_entry_combat()
	for i in 720:
		if is_instance_valid(a._engine6) or a._engine6_failed:
			break
		tick(1)
	check(is_instance_valid(a._engine6),"native setup "+str(location))
	if not is_instance_valid(a._engine6):
		return false
	tick(60)
	check(a._engine6.statistics().legacy_ai_ticks==0,"no duplicate AI")
	return true

func refs() -> Array[WeakRef]:
	return [weakref(a.battle),weakref(a._active_map()),weakref(a._engine6),weakref(a._engine6.host),weakref(a.bullets),weakref(a.field_boss)]

func released(old: Array[WeakRef],label: String) -> void:
	# queue_free and retained HUD callbacks must finish before inspecting.
	await process_frame
	await process_frame
	var live: Array[int]=[]
	for i in old.size():
		var object=old[i].get_ref()
		if object==null:
			continue
		# Reset intentionally reuses the current BulletField for forest,
		# then hides it when entering a development destination.
		if i==4 and is_instance_valid(a) and a.forest!=null and a.forest.area.bullets==object and not object.visible:
			continue
		live.append(i)
	observations.append({"label":label,"retained":live,"objects":Performance.get_monitor(Performance.OBJECT_COUNT),"resources":Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT),"nodes":Performance.get_monitor(Performance.OBJECT_NODE_COUNT)})
	print("LIFECYCLE ",JSON.stringify(observations.back()))
	check(live.is_empty(),label+" released battle/map/host/node/boss "+str(live))

func run() -> void:
	a=load("res://battlefield/arena.tscn").instantiate()
	root.add_child(a)
	a.set_process(false)
	a.set_physics_process(false)
	a.unlocks.saves_enabled=false
	var previous: Array[WeakRef]=[]
	for cycle in 3:
		for location in [LOC.LORD_COURTYARD,LOC.LORD_HALL,LOC.LORD_DUEL]:
			if not start(location):
				a.free()
				quit(1)
				return
			if not previous.is_empty():
				# Force a HUD refresh as the live game would do.
				a._process(DT)
				await released(previous,"switch %d/%d"%[cycle,location])
			if location==LOC.LORD_DUEL:
				var old:=refs()
				a._restart_lord_duel()
				check(a._entry_preparing() and not a.field_boss.active,"boss restart prepares")
				a._begin_entry_combat()
				a.set_process(false)
				a.set_physics_process(false)
				for i in 720:
					if is_instance_valid(a._engine6) or a._engine6_failed:
						break
					tick(1)
				check(is_instance_valid(a._engine6),"boss restart native")
				tick(30)
				a._process(DT)
				await released(old,"duel restart %d"%cycle)
			previous=refs()
	a.free()
	await released(previous,"arena free")
	var file:=FileAccess.open("user://engine6_lifecycle_test.json",FileAccess.WRITE)
	if file!=null:
		file.store_string(JSON.stringify({"checks":checks,"failures":failures,"observations":observations},"  "))
		file.close()
	print("ENGINE6_LIFECYCLE checks=",checks," failures=",failures)
	quit(int(failures>0))

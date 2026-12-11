extends SceneTree
var checks:=0
var failures:=0
func check(ok: bool,label: String) -> void:
	checks+=1
	if not ok:
		failures+=1
		printerr("FAIL ",label)
func _initialize() -> void:
	run.call_deferred()
func run() -> void:
	var a=load("res://tests/engine6_scripted_input_arena.tscn").instantiate()
	root.add_child(a)
	a.set_process(false)
	a.set_physics_process(false)
	a.unlocks.saves_enabled=false
	var rollback: bool="--legacy-campaign" in OS.get_cmdline_user_args()
	check(a.forest_start and a._engine6_selected!=rollback,"explicit owner choice")
	var dt:=1.0/60.0
	for i in 30:a._physics_process(dt)
	check(a.shared_preparation_ticks==30 and a.script_army_ticks==0,"shared preparation owns tick")
	a._begin_entry_combat()
	for i in 120:a._physics_process(dt)
	check(is_instance_valid(a._engine6)!=rollback,"active owner selected")
	check(a.script_army_ticks>0 if rollback else a.script_army_ticks==0,"script army owner only rollback")
	check(a.script_ticks_with_native==0,"no duplicate owner")
	# Exercise the actual connected focus signal, not OS-level focus.
	a.player_shield.press(a.barriers.mana[0])
	a.lightning_aiming=true
	a.pending_path.append(a.bodies[0])
	a.get_window().focus_exited.emit()
	check(not a.player_shield.active and not a.lightning_aiming and a.pending_path.is_empty(),"focus callback clears held actions")
	a._reset_forest()
	for i in 10:a._physics_process(dt)
	check(a.shared_preparation_ticks==40 and not is_instance_valid(a._engine6),"reset returns to shared preparation")
	a.free()
	await process_frame
	print("OWNER_BOUNDARY rollback=",rollback," checks=",checks," failures=",failures)
	quit(int(failures>0))

extends SceneTree

var failures := 0

# Mimic the arena's typed method through the same dynamic dispatch as prepare().
class TypedSliceProbe:
	extends RefCounted
	func _collect_troop_draw_slices(frame_fraction: float, depths: Array[float]) -> Dictionary:
		return {"slices": [frame_fraction == 0.5 and depths.is_empty()]}

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)
	else:
		print("PASS ",message)

func _run() -> void:
	var retained_layer = preload("res://ui/combat/retained_battle_layer.gd").new()
	retained_layer._arena = TypedSliceProbe.new()
	_check(retained_layer._collect_single_slice(0.5) == true,"typed empty depth array through dynamic arena call")
	retained_layer.free()
	var world := BattleWorld.new()
	var keys := PackedInt64Array([1,2,3])
	var points := PackedVector2Array([Vector2(10,0),Vector2(-10,0),Vector2(100,0)])
	var motions := PackedVector2Array([Vector2.ZERO,Vector2.ZERO,Vector2.ZERO])
	var state := PackedVector4Array([Vector4(5,10,2,0),Vector4(5,10,2,0),Vector4(20,0,0,0)])
	_check(world.sync_team(1,keys,points,motions,state,PackedInt32Array([6,6,6])),"native roster")
	var result := world.plan_targets(1,PackedVector2Array([Vector2.ZERO,Vector2(100,0),Vector2(100,0)]),PackedVector2Array([Vector2(0,0),Vector2(0,0),Vector2(1,480)]),1)
	_check(result == PackedInt32Array([0,2,0]),"melee order and live personal target")
	var battle := BattalionBattle.new()
	battle.setup_gate_room(Rect2(0,0,1000,1000),BarrierSystem.new(),null)
	battle._add_squad(0,BattalionBattle.Role.SKELETON,Vector2(100,100),Vector2.ZERO,3,true)
	battle._add_squad(1,BattalionBattle.Role.SHIELD,Vector2(800,100),Vector2.ZERO,2)
	var order := battle.squads[0]
	var enemy := battle.squads[1].soldiers[0]
	battle.clock = 1.0
	for i in order.soldiers.size():
		var unit := order.soldiers[i]
		unit.position = Vector2(100+10*i,100)
		unit.previous = unit.position
		unit.skeleton._target = weakref(enemy)
		unit.skeleton._next_plan = 2.0
		unit.skeleton._goal = Vector2(700,100)
	battle.native_world.motion_enabled = true
	battle.native_world.motion_shadow = true
	_check(battle.native_world.advance_squad(battle,order,1.0/60.0),"native movement phase")
	_check(battle.native_world.motion_comparisons == 3 and battle.native_world.motion_mismatches == 0,"movement shadow parity")
	var renderer := RetainedTroopRenderer.new()
	var soldier := order.soldiers[0]
	for direction in 8:
		soldier.skeleton.facing = Vector2.from_angle(direction*PI/4.0)
		for pose_index in 5:
			soldier.skeleton.swing_at = 1.1 if pose_index == 1 else -INF
			soldier.skeleton.strike_until = 1.16 if pose_index == 2 else (1.09 if pose_index == 3 else (1.03 if pose_index == 4 else -INF))
			soldier.velocity = Vector2(100,0)
			var legacy := SkeletonPose.live_frame(soldier,Vector2.ZERO,1.0,0.0)
			var native := renderer.skeleton_pose_packet(soldier.skeleton.facing,true,soldier.formation_index,soldier.skeleton.swing_at,soldier.skeleton.strike_until,1.0)
			var a: Transform2D = legacy[0]
			var b: Transform2D = native[0]
			_check(a.is_equal_approx(b) and legacy[1] == native[1],"native sprite parity %d/%d" % [direction,pose_index])
	var canvas := Node2D.new()
	root.add_child(canvas)
	var parents := [canvas.get_canvas_item()]
	var textures := [SkeletonPose.ATLAS.get_rid()]
	var body := PackedVector4Array([Vector4(-20.5,-25,41,41)])
	var cells := PackedVector4Array([Vector4(0,0,128,128)])
	var axes := PackedVector4Array([Vector4(1,0,0,1)])
	var origins := PackedVector2Array([Vector2(20,20)])
	var colors := PackedColorArray([Color.WHITE])
	var facings := PackedVector2Array([Vector2.RIGHT])
	var animation := PackedFloat64Array([1,-INF,-INF,0,0])
	var previous := PackedVector2Array([Vector2(10,20)])
	var current := PackedVector2Array([Vector2(30,20)])
	_check(renderer.submit(PackedInt64Array([1]),parents,textures,body,cells,axes,origins,colors,facings,animation,1.0,previous,current,0.5),"retained canvas initial submit")
	var stats := renderer.statistics()
	_check(stats["created"] == 1 and stats["command_updates"] == 1,"one retained command")
	_check(renderer.interpolate(0.75),"native interpolation")
	_check(renderer.statistics()["command_updates"] == 1 and renderer.statistics()["transforms"] == 2,"interpolation keeps texture commands")
	_check(renderer.submit(PackedInt64Array([1]),parents,textures,body,cells,axes,origins,colors,facings,animation,1.0,previous,current,0.5),"second submit")
	_check(renderer.statistics()["created"] == 1 and renderer.statistics()["command_updates"] == 1,"same RID and texture command retained")
	renderer.clear()
	_check(renderer.statistics()["resident"] == 0,"RID cleanup")
	canvas.queue_free()
	print("ENGINE 2.0 FAILURES: ",failures)
	quit(failures)

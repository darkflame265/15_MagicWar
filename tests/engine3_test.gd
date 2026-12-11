extends SceneTree

# Godot-side test, intentionally run only by the local user/Codex.
const LAYER := preload("res://ui/combat/unified_troop_layer.gd")
class ShieldProbe:
	var active := false
class ArenaProbe extends Node2D:
	var player_shield := ShieldProbe.new()

var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)
	else:
		print("PASS ",message)

func _run() -> void:
	var arena := ArenaProbe.new()
	root.add_child(arena)
	var layer = LAYER.new()
	layer.attach(arena)
	var battle := BattalionBattle.new()
	battle.setup_gate_room(Rect2(0,0,1000,1000),BarrierSystem.new(),null)
	var roles := [BattalionBattle.Role.SKELETON,BattalionBattle.Role.SHIELD,BattalionBattle.Role.RANGED,BattalionBattle.Role.MAGE,BattalionBattle.Role.CLERIC]
	for team in 2:
		for role: BattalionBattle.Role in roles:
			# The authored cleric formation has three slots. Keep the
			# four-body sprite coverage using two valid cleric squads.
			if role==BattalionBattle.Role.CLERIC:
				battle._add_squad(team,role,Vector2(200+team*400,200),Vector2.ZERO,3,team==0)
				battle._add_squad(team,role,Vector2(200+team*400,300),Vector2.ZERO,1,team==0)
			else:
				battle._add_squad(team,role,Vector2(200+team*400,200),Vector2.ZERO,4,team==0)
	_check(battle.counts==Vector2i(20,20),"complete five-role fixture")
	var clock := 1.0
	var now := 1.0
	var fraction := 0.4
	var refs: Array[Array] = []
	var index := 0
	for squad in battle.squads:
		for unit in squad.soldiers:
			unit.previous = Vector2(100+index*2,120)
			unit.position = unit.previous + Vector2(4,6)
			unit.velocity = Vector2.from_angle((index%8)*PI/4.0)*100.0
			unit.hit_at = now-0.06 if index%3==0 else -INF
			unit.hit_direction = Vector2.RIGHT
			unit.shield_hit = index%2==0
			unit.pursuit_heading = unit.velocity.normalized()
			if unit.skeleton != null:
				unit.skeleton.facing = unit.pursuit_heading
			if squad.role == BattalionBattle.Role.MAGE and index%2==0:
				unit.ward_points.clear()
				unit.ward_points.append(Vector2(450,300))
				unit.ward_points.append(Vector2(460,300))
				unit.ward_points.append(Vector2(470,300))
			var slot = layer._ensure_slot(unit)
			slot.point = unit.previous.lerp(unit.position,fraction)
			slot.native = true
			layer._pack(slot,squad,index,clock)
			refs.append(TroopPose.capture_plain_body(squad,unit,slot.point,clock,now))
			index += 1
	_check(layer._unified.sync(layer._ids,layer._parents,layer._previous,layer._current,layer._vel,layer._front,layer._locked,layer._target,layer._hit_direction,layer._meta,layer._flags,clock),"unified snapshot")
	_check(layer._unified.render(fraction,now,false),"unified render")
	for i in refs.size():
		var expected := refs[i]
		var actual: Array = layer._unified.pose_packet(i)
		var same := expected.size()==5 and actual.size()==5
		if same:
			var transform: Transform2D = expected[3]
			var color: Color = expected[4]
			same = expected[0]==LAYER.ATLASES[int(actual[0])] and expected[1]==actual[1] and expected[2]==actual[2] and transform.is_equal_approx(actual[3]) and color.is_equal_approx(actual[4])
		_check(same,"native body parity %d" % i)
	_check(layer._unified.render(0.75,now+0.01,false),"native-only interpolation/flash")
	_check(layer._unified.render(0.75,now+0.2,true),"ordered native batches")
	var stats: Dictionary = layer._unified.statistics()
	_check(stats["created"]==refs.size() and stats["reparents"]==0 and stats["submits"]==1 and stats["render_frames"]==3,"persistent parents and native-only frames")
	_check(stats["batch_draws"]>0 and stats["batch_sprites"]>0,"direct native batch path")
	var world := BattleWorld.new()
	var ids := PackedInt64Array([1,2,3])
	var positions := PackedVector2Array([Vector2(10,0),Vector2(-10,0),Vector2(100,0)])
	var velocity := PackedVector2Array([Vector2.ZERO,Vector2.ZERO,Vector2.ZERO])
	var state := PackedVector4Array([Vector4(5,10,2,0),Vector4(5,10,2,0),Vector4(20,0,0,0)])
	_check(world.sync_team(1,ids,positions,velocity,state,PackedInt32Array([6,6,6])),"worker roster")
	var origins := PackedVector2Array([Vector2.ZERO,Vector2(100,0),Vector2(100,0)])
	var requests := PackedVector2Array([Vector2(0,0),Vector2(0,0),Vector2(1,480)])
	var target_reference := world.plan_targets(1,origins,requests,1)
	_check(world.begin_plan_targets(1,origins,requests),"worker dispatch")
	_check(world.finish_plan_targets()==target_reference,"worker target parity")
	layer.shutdown()
	arena.queue_free()
	print("ENGINE 3.0 FAILURES: ",failures)
	quit(failures)

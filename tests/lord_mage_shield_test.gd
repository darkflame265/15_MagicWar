extends SceneTree
const Guard = preload("res://battlefield/encounters/lord_mage_shield.gd")
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	print(("PASS " if ok else "FAIL ")+label)
	if not ok:
		failures += 1

func run() -> void:
	var field := BulletField.new()
	root.add_child(field)
	var guard := Guard.new()
	var barriers := BarrierSystem.new()
	var center := Vector2(500,500)
	var player := Vector2(100,100)
	var bodies := PackedVector2Array([player,center])
	var teams := PackedVector4Array([Vector4.ZERO,Vector4(1,0,0,0)])
	var bounds := Rect2(0,0,1000,1000)
	field.spawn(center+Vector2(130,0),Vector2.LEFT*500,0,2.0,2.0,0,true)
	guard.tick(0.0,0.0,center,57.0,1,field,1)
	check(guard.shield.active,"one player-owned projectile triggers guard")
	field.advance(0.3,barriers,bodies,false,teams,bounds,bounds,PackedFloat32Array([14,57]),null,player,Callable(),PackedInt64Array(),PackedInt32Array(),guard,center,center)
	check(field.count==0 and field.damage_by_body[1]==0.0 and is_equal_approx(guard.mana,18.0),"player-owned projectile intercepted")
	guard.finish(0.3,center,false)
	check(is_equal_approx(guard.mana,18.0) and is_equal_approx(guard.ready_at,2.3),"ordinary release retains mana and two-second cooldown")
	guard.tick(1.0,0.7,center,57.0,1,field,1)
	check(not guard.shield.active and is_equal_approx(guard.mana,20.0),"mana regenerates during cooldown")
	guard.reset()
	field.clear()
	for i in 2:
		field.spawn(center+Vector2(130+i,0),Vector2.LEFT*500,0,1.0,2.0)
	guard.tick(0.0,0.0,center,57.0,1,field,1)
	check(not guard.shield.active,"two soldier projectiles do not trigger guard")
	field.spawn(center+Vector2(140,0),Vector2.LEFT*500,0,1.0,2.0)
	guard.tick(0.11,0.11,center,57.0,1,field,1)
	check(guard.shield.active,"three soldier projectiles trigger guard")
	field.clear()
	guard.resolve_mana(0.0,0.2,center)
	check(not guard.shield.active and guard.mana==0.0,"depleted guard breaks")
	guard.tick(1.2,1.0,center,57.0,1,field,1)
	check(is_equal_approx(guard.mana,15.0),"broken guard regenerates")
	guard.reset()
	field.spawn(center+Vector2(130,0),Vector2.LEFT*500,0,1.0,2.0,0,true)
	guard.tick(0.0,1.0,center,57.0,1,field,2)
	check(guard.shield.active and guard.mana==30.0,"phase two capacity")
	guard.finish(0.2,center,false)
	check(is_equal_approx(guard.ready_at,1.2),"phase two one-second cooldown")
	field.free()
	quit(int(failures>0))

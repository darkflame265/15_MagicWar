extends SceneTree
var failures := 0
func _initialize() -> void:
	run.call_deferred()
func check(ok: bool, label: String) -> void:
	print(("PASS " if ok else "FAIL ") + label)
	if not ok:
		failures += 1
func run() -> void:
	var field := BulletField.new()
	root.add_child(field)
	var shield := PlayerShield.new()
	var barriers := BarrierSystem.new()
	var center := Vector2(500,500)
	var bodies := PackedVector2Array([center,Vector2(540,540),Vector2(750,500)])
	var teams := PackedVector4Array([Vector4.ZERO,Vector4.ZERO,Vector4(1,0,0,0)])
	var bounds := Rect2(0,0,1200,1000)
	# Existing shot before activation, plus a shot born directly at the center.
	field.spawn(center+Vector2(20,0),Vector2.LEFT*500,1,2.0,2.0)
	shield.press(100.0)
	field.spawn(center,Vector2.ZERO,1,1.0,2.0)
	field.spawn(center+Vector2(40,0),Vector2.RIGHT*500,1,1.0,2.0)
	field.advance(0.1,barriers,bodies,false,teams,bounds,Rect2(),PackedFloat32Array(),shield,center)
	check(field.count == 0 and field.damage_by_body[0] == 0.0, "existing, newly spawned and outgoing interior bullets removed")
	check(is_equal_approx(barriers.mana[0],96.0), "interior absorption uses normal mana costs")
	var inner_fx := false
	for i in range(0,field.impacts.size(),6):
		if int(field.impacts[i+4]) == CombatEffects.PLAYER_SHIELD:
			inner_fx = inner_fx or (int(field.impacts[i+5]) == CombatEffects.SHIELD_INTERIOR_CONTACT and Vector2(field.impacts[i],field.impacts[i+1]).distance_to(center) < 96.0)
	check(inner_fx,"interior impact occurs at projectile position")
	field.spawn(center+Vector2(140,0),Vector2.LEFT*1000,1,2.0,2.0)
	field.spawn(center+Vector2(5,0),Vector2.RIGHT*1000,0,2.0,2.0)
	field.advance(0.1,barriers,bodies,false,teams,bounds,Rect2(),PackedFloat32Array(),shield,center)
	check(field.count == 1 and is_equal_approx(barriers.mana[0],94.0),"outside shot blocked and friendly shot passes")
	field.clear()
	field.spawn(Vector2(540,540),Vector2.ZERO,1,1.0,2.0)
	field.advance(0.1,barriers,bodies,false,teams,bounds,Rect2(),PackedFloat32Array(),shield,center)
	check(field.damage_by_body[1] == 0 and field.count == 0,"interior ally protected")
	barriers.mana[0] = 1.5
	field.spawn(center+Vector2(20,0),Vector2.ZERO,1,1.0,2.0)
	field.spawn(center,Vector2.ZERO,1,2.0,2.0)
	field.advance(0.1,barriers,bodies,false,teams,bounds,Rect2(),PackedFloat32Array(),shield,center)
	check(not shield.active and barriers.mana[0] == 0 and field.damage_by_body[0] == 2.0,"insufficient mana collapses shield without free absorption")
	field.clear()
	field.spawn(center,Vector2.ZERO,1,1.0,2.0)
	field.advance(0.1,barriers,bodies,false,teams,bounds,Rect2(),PackedFloat32Array(),shield,center)
	check(field.damage_by_body[0] == 1.0,"inactive shield does not absorb")
	field.clear()
	barriers.mana[0] = 100
	shield.press(100)
	bodies[0] = Vector2(520,500)
	field.spawn(Vector2(610,500),Vector2.ZERO,1,1.0,2.0)
	field.advance(0.1,barriers,bodies,false,teams,bounds,Rect2(),PackedFloat32Array(),shield,Vector2(450,500))
	check(field.count == 0 and is_equal_approx(barriers.mana[0],99.0),"moving shield sweep retained")
	var now := CombatEffects.now()
	shield.record_purge(center+Vector2(20,0),Vector2.RIGHT,now)
	check(shield._purges.size() == 1 and Vector2(shield._purges[0].x,shield._purges[0].y) == center+Vector2(20,0),"purge stores exact world position")
	for i in 40:
		shield.record_purge(center+Vector2(i,0),Vector2.RIGHT,now)
	check(shield._purges.size() == PlayerShield.MAX_PURGE_EFFECTS,"purge visuals bounded")
	shield.release()
	check(shield._purges.size() == PlayerShield.MAX_PURGE_EFFECTS,"release preserves fading effects")
	shield.record_purge(center,Vector2.UP,now+PlayerShield.PURGE_LIFE+0.01)
	check(shield._purges.size() == 1,"expired visuals recycled")
	shield.reset()
	check(shield._purges.is_empty(),"map reset clears visuals")
	field.free()
	print("SHIELD AREA FAILURES: ", failures)
	quit(int(failures>0))

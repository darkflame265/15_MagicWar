extends SceneTree

const Role = BattalionBattle.Role
var failures := 0

func check(value: bool, label: String) -> void:
	if not value:
		push_error(label)
		failures += 1

func _initialize() -> void:
	var fx := CombatEffects.new()
	var source := BattalionBattle.Soldier.new()
	var target := BattalionBattle.Soldier.new()
	target.field_role = Role.SKELETON
	target.undead = true
	source.field_role = Role.SKELETON
	source.undead = true
	var point := Vector2(120, 90)
	check(fx.emit_troop_impact(point, Vector2.RIGHT, fx.BODY, false, 1, target, source, 1.0), "claw")
	check(fx._contacts[0].claw and fx.sparks[0].ink == Color("#f6e2bd"), "bone")
	check(not fx.emit_troop_impact(point, Vector2.RIGHT, fx.BODY, false, 1, target, source, 1.02), "duplicate")
	target.field_role = Role.SHIELD
	source.field_role = Role.KNIGHT
	check(fx.emit_troop_impact(point, Vector2.LEFT, fx.SHIELD, true, 1, target, source, 1.03), "block priority")
	check(fx._contacts[1].heavy and fx._contacts[1].point.x > point.x, "incoming side")
	for role in [Role.GIANT_SKELETON, Role.RESERVED_BOSS_PROXY]:
		source.field_role = role
		fx.emit_troop_impact(point, Vector2.RIGHT, fx.BODY, false, 1, target, source, 2.0)
		check(fx._contact_head == 2, "excluded attacker")
		target.field_role = role
		fx.emit_troop_impact(point, Vector2.RIGHT, fx.BODY, false, 1, target, null, 2.1)
		check(fx._contact_head == 2, "excluded target")
	target.field_role = Role.RANGED
	for i in 64:
		check(fx.emit_troop_impact(point, Vector2.ZERO, fx.BODY, false, i % 4, target, null, 3.0 + i * 0.1), "pool")
	check(fx._contacts.size() == 24 and fx._contact_head == 18, "bounded")
	fx.reset(point)
	check(not fx.may_draw_impacts(0.0) and fx._contact_until < 0.0, "reset")
	print("TROOP_CONTACT failures=", failures)
	quit(int(failures > 0))

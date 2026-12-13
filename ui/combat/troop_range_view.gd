class_name TroopRangeView
extends RefCounted

const ATTACK_COLOR := Color("#ffbd75")
const SUPPORT_COLOR := Color("#8ceaff")
const GUARD_COLOR := Color("#e8d68b")

static func label(role: int, undead := false, wards_enabled := false) -> String:
	match role:
		BattalionBattle.Role.RANGED:
			return "Attack %d" % BattalionBattle.RANGED_ATTACK_REACH
		BattalionBattle.Role.MAGE:
			if wards_enabled:
				return "Attack %d  ·  Ward %d" % [BattalionBattle.RANGED_ATTACK_REACH, WardPlanner.CAST_REACH]
			return "Attack %d" % BattalionBattle.RANGED_ATTACK_REACH
		BattalionBattle.Role.CLERIC:
			if undead:
				return "소생 %d" % GravePriest.CAST_RANGE
			return "Heal %d" % ClericAi.HEAL_RANGE
		BattalionBattle.Role.KNIGHT:
			return "Whirl %d" % BattleKnight.WHIRL_RANGE
		BattalionBattle.Role.SHIELD:
			return "Directional guard"
	return ""

static func draw(canvas: CanvasItem, squad: BattalionBattle.Squad, soldier: BattalionBattle.Soldier, center: Vector2, wards_enabled := false) -> void:
	match squad.role:
		BattalionBattle.Role.RANGED, BattalionBattle.Role.MAGE:
			_draw_attack(canvas, center, BattalionBattle.RANGED_ATTACK_REACH)
			if wards_enabled and squad.role == BattalionBattle.Role.MAGE:
				_draw_support(canvas, center, WardPlanner.CAST_REACH)
		BattalionBattle.Role.CLERIC:
			_draw_support(canvas, center, GravePriest.CAST_RANGE if soldier.undead else ClericAi.HEAL_RANGE)
		BattalionBattle.Role.KNIGHT:
			_draw_attack(canvas, center, BattleKnight.WHIRL_RANGE)
		BattalionBattle.Role.SHIELD:
			var forward := soldier.guard_facing if soldier.guard_facing != Vector2.ZERO else squad.facing
			_draw_guard(canvas, center, forward)

static func draw_native(canvas: CanvasItem, soldier: BattalionBattle.Soldier, center: Vector2, facing: Vector2) -> void:
	match soldier.field_role:
		BattalionBattle.Role.RANGED, BattalionBattle.Role.MAGE:
			_draw_attack(canvas,center,BattalionBattle.RANGED_ATTACK_REACH)
		BattalionBattle.Role.CLERIC:
			_draw_support(canvas,center,GravePriest.CAST_RANGE if soldier.undead else ClericAi.HEAL_RANGE)
		BattalionBattle.Role.KNIGHT:
			_draw_attack(canvas,center,BattleKnight.WHIRL_RANGE)
		BattalionBattle.Role.SHIELD:
			_draw_guard(canvas,center,facing)

static func _draw_attack(canvas: CanvasItem, center: Vector2, reach: float) -> void:
	canvas.draw_arc(center, reach, 0.0, TAU, 96, Color(ATTACK_COLOR, 0.72), 2.0, true)

static func _draw_support(canvas: CanvasItem, center: Vector2, reach: float) -> void:
	var lines := PackedVector2Array()
	var count := clampi(ceili(reach / 9.0), 22, 72)
	for i in count:
		lines.append(center + Vector2.from_angle(i * TAU / count) * reach)
		lines.append(center + Vector2.from_angle((i + 0.58) * TAU / count) * reach)
	canvas.draw_multiline(lines, Color(SUPPORT_COLOR, 0.72), 2.0, true)

static func _draw_guard(canvas: CanvasItem, center: Vector2, forward: Vector2) -> void:
	var half_angle := acos(BattalionBattle.SHIELD_FACING_DOT)
	var facing := forward.angle()
	var fan := PackedVector2Array([center])
	for i in 17:
		fan.append(center + Vector2.from_angle(facing + lerpf(-half_angle, half_angle, i / 16.0)) * 32.0)
	canvas.draw_colored_polygon(fan, Color(GUARD_COLOR, 0.22))
	fan.append(center)
	canvas.draw_polyline(fan, Color(GUARD_COLOR, 0.75), 1.6, true)

class_name BattleMelee
extends RefCounted

static func is_guarding(battle: BattalionBattle, target: CombatTarget, direction: Vector2) -> bool:
	var guard := target as BattalionBattle.Soldier
	if guard == null or guard.field_role != BattalionBattle.Role.SHIELD:
		return false
	var facing := guard.guard_facing if guard.guard_facing != Vector2.ZERO else battle.squads[guard.squad_index].facing
	return facing.dot(-direction) > BattalionBattle.SHIELD_FACING_DOT

static func apply_contact(battle: BattalionBattle, attacker: BattalionBattle.Soldier, target: CombatTarget,
		power: float, contact: Vector2, direction: Vector2, guarded: bool) -> void:
	var damage := power * attacker.support.attack_multiplier(battle.clock)
	if target == battle.player_target:
		battle.charge_damage += damage
		battle.charge_direction = direction
		return
	battle.melee_impacts.append(Vector4(contact.x, contact.y, direction.x, direction.y))
	battle.melee_blocks.append(1 if guarded else 0)
	var soldier := target as BattalionBattle.Soldier
	if soldier == null:
		target.take_damage(damage, battle.clock)
		return
	if guarded:
		damage *= 1.0 - BattalionBattle.SHIELD_REDUCTION
	soldier.take_damage(soldier.support.remaining_damage(damage, battle.clock), battle.clock)
	battle._mark_hit(soldier, direction, guarded, CombatEffects.now())

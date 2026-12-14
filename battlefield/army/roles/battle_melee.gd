class_name BattleMelee
extends RefCounted

static func is_guarding(battle: BattalionBattle, target: CombatTarget, direction: Vector2) -> bool:
	var guard := target as BattalionBattle.Soldier
	if guard == null or guard.field_role != BattalionBattle.Role.SHIELD:
		return false
	var facing := guard.guard_facing if guard.guard_facing != Vector2.ZERO else battle.squads[guard.squad_index].facing
	return facing.dot(-direction) > BattalionBattle.SHIELD_FACING_DOT

# Shared outgoing damage, before target-dependent absorption and guard.
static func attack_power(battle: BattalionBattle, attacker: BattalionBattle.Soldier, power: float) -> float:
	return (BattalionBattle.unit_base_power(power,attacker.team,attacker.undead,attacker.field_role,attacker.army_rank) + attacker.support.attack_bonus(battle.clock))

static func apply_contact(battle: BattalionBattle, attacker: BattalionBattle.Soldier, target: CombatTarget,
		power: float, contact: Vector2, direction: Vector2, guarded: bool) -> void:
	var damage := attack_power(battle,attacker,power)
	if battle.native_civilian_hit.is_valid() and attacker.field_role==BattalionBattle.Role.TRAVELER:
		battle.native_civilian_hit.call(attacker,target,damage,contact,direction)
		return
	if target == battle.player_target:
		battle.charge_damage = maxf(battle.charge_damage,damage)
		battle.charge_direction = direction
		return
	battle.melee_impacts.append(Vector4(contact.x, contact.y, direction.x, direction.y))
	battle.melee_blocks.append(1 if guarded else 0)
	var previous_hp := target.hp
	var soldier := target as BattalionBattle.Soldier
	if soldier == null:
		target.take_damage(damage, battle.clock)
	elif guarded:
		damage = maxf(1.0,roundf(damage * (1.0 - BattalionBattle.SHIELD_REDUCTION))) if damage > 0.0 else 0.0
	if soldier != null:
		soldier.take_damage(soldier.support.remaining_damage(damage, battle.clock), battle.clock)
		battle._mark_hit(soldier, direction, guarded, CombatEffects.now())
	if attacker.team == 0 and attacker.undead and target.hp < previous_hp:
		match attacker.field_role:
			BattalionBattle.Role.SKELETON:
				battle.army_participation |= 1 << ArmyFormation.WEAK
			BattalionBattle.Role.GIANT_SKELETON:
				battle.army_participation |= 1 << ArmyFormation.GIANT

class_name CivilianMelee
extends RefCounted

# Civilian attacks use the same contact resolution as trained melee units.
var strike_at := INF
var recover_until := -INF
var started_at := -INF
var hit_at := -INF
var facing := Vector2.RIGHT
var windup := 0.32
var recovery := 0.20
var hand_reach := 12.0
var power := 1.5
# Attack permission is independent of the civilian base stat.
var attack_enabled := true
var interval := 1.6
var legacy_windup := 0.48
var target_player := true
var _target: WeakRef

func configure(damage: float, cooldown: float, prep: float, follow: float, reach: float, old_prep := 0.48) -> void:
	power = damage
	interval = cooldown
	windup = prep
	recovery = follow
	hand_reach = reach
	legacy_windup = old_prep

func busy(clock: float) -> bool:
	return is_finite(strike_at) or clock < recover_until

func cancel() -> void:
	strike_at = INF
	recover_until = -INF
	started_at = -INF
	hit_at = -INF
	_target = null

func reach(unit: CombatTarget, target: CombatTarget) -> float:
	return unit.hit_radius + (target.hit_radius if target != null else CombatTarget.DEFAULT_HIT_RADIUS) + hand_reach

func can_touch(battle: BattalionBattle, unit: BattalionBattle.Soldier, point: Vector2, target: CombatTarget) -> bool:
	return unit.position.distance_squared_to(point) <= reach(unit, target) ** 2 and not battle.cover.screened(unit.position, point, 1 - unit.team) and battle.cover.firing_obstacle(unit.position, point) < 0

func begin(battle: BattalionBattle, unit: BattalionBattle.Soldier, point: Vector2, target: CombatTarget, player: bool) -> bool:
	if not attack_enabled or power <= 0.0 or busy(battle.clock) or battle.clock < unit.shot_ready_at or unit.hp <= 0.0 or not unit.active:
		return false
	if battle.clock < maxf(unit.stun_until, unit.blink_until) or not can_touch(battle, unit, point, target):
		return false
	if target != null and not target.can_be_targeted_by(unit.team):
		return false
	facing = unit.position.direction_to(point)
	if facing == Vector2.ZERO:
		facing = unit.attack_direction if unit.attack_direction != Vector2.ZERO else Vector2.RIGHT
	unit.attack_direction = facing
	unit.velocity = Vector2.ZERO
	started_at = battle.clock
	strike_at = battle.clock + windup
	# Retain original start-to-start cadence, not a faster DPS from a shorter windup.
	unit.shot_ready_at = battle.clock + legacy_windup + interval
	target_player = player
	_target = weakref(target) if target != null and not player else null
	return true

# Returns damage only for stand-alone simulations without a player CombatTarget.
# Live games use BattleMelee's charge_damage channel, never both channels.
func advance(battle: BattalionBattle, unit: BattalionBattle.Soldier, player: Vector2) -> float:
	if unit.hp <= 0.0 or not unit.active or battle.clock < maxf(unit.stun_until, unit.blink_until):
		cancel()
		return 0.0
	unit.velocity = Vector2.ZERO
	unit.attack_direction = facing
	if not is_finite(strike_at) or battle.clock < strike_at:
		return 0.0
	strike_at = INF
	hit_at = battle.clock
	recover_until = battle.clock + recovery
	var target: CombatTarget = battle.player_target if target_player else (_target.get_ref() as CombatTarget if _target != null else null)
	if not target_player and target == null:
		return 0.0
	if target != null and not target.can_be_targeted_by(unit.team):
		return 0.0
	var point := player if target_player else target.position
	var axis := unit.position.direction_to(point)
	if axis == Vector2.ZERO:
		axis = facing
	if facing.dot(axis) < 0.72 or not can_touch(battle, unit, point, target):
		return 0.0
	if target == null:
		return power
	var contact := point - axis * target.hit_radius
	BattleMelee.apply_contact(battle, unit, target, power, contact, axis, BattleMelee.is_guarding(battle, target, axis))
	var soldier := target as BattalionBattle.Soldier
	if soldier != null and soldier.hp <= 0.0:
		battle.cover.release(soldier.cover_slot, soldier.get_instance_id())
	return 0.0

# Three dedicated frames: windup, impact and recovery.
func pose(clock: float) -> int:
	if is_finite(strike_at):
		return 0
	if clock < recover_until:
		return 1 if clock - hit_at < recovery * 0.43 else 2
	return -1

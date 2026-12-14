class_name CombatTarget
extends RefCounted

const DEFAULT_HIT_RADIUS := 14.0
const PLAYER_STARTING_HP := 20.0
const HP_EPSILON := 0.0001
const SLOW_FACTOR := 0.85
const SLOW_TIME := 0.35

static var targetability_revision := 0
static var wounded_revision := 0

var team := 0:
	set(value):
		if team != value:
			targetability_revision += 1
		team = value
var position := Vector2.ZERO
var hp := 0.0:
	set(value):
		if (hp > 0.0) != (value > 0.0):
			targetability_revision += 1
		if (hp > 0.0 and hp < max_hp) != (value > 0.0 and value < max_hp):
			wounded_revision += 1
		hp = value
var max_hp := 0.0:
	set(value):
		if (hp > 0.0 and hp < max_hp) != (hp > 0.0 and hp < value):
			wounded_revision += 1
		max_hp = value
var active := true:
	set(value):
		if active != value:
			targetability_revision += 1
		active = value
var hit_radius := DEFAULT_HIT_RADIUS
var last_damage_at := -INF
var slowed_until := -INF
var danger_until := -INF
var _burst_start := -INF
var _burst_loss := 0.0

# Clear encounter-local damage and debuff history without touching stats.
func clear_transient_status() -> void:
	last_damage_at = -INF
	slowed_until = -INF
	danger_until = -INF
	_burst_start = -INF
	_burst_loss = 0.0

func attack_center() -> Vector2:
	return position

func attack_radius() -> float:
	return hit_radius

func can_be_targeted_by(attacker_team: int) -> bool:
	return active and hp > 0.0 and team != attacker_team

func apply_arcane_slow(clock: float) -> void:
	slowed_until = clock + SLOW_TIME

func movement_factor(clock: float) -> float:
	return SLOW_FACTOR if clock < slowed_until else 1.0

static func health_after_hit(health: float, damage: float) -> float:
	var remaining := roundf(health) - maxf(0.0,roundf(damage))
	return remaining if remaining > HP_EPSILON else 0.0

func take_damage(amount: float, clock: float) -> void:
	if amount <= 0.0 or hp <= 0.0:
		return
	var before := hp
	hp = health_after_hit(hp, amount)
	last_damage_at = clock
	if team != 0 or max_hp <= 0.0:
		return
	if clock - _burst_start > 0.35:
		_burst_start = clock
		_burst_loss = 0.0
	_burst_loss += before - hp
	if _burst_loss >= max_hp * 0.20 or (before > max_hp * 0.25 and hp <= max_hp * 0.25):
		danger_until = clock + 0.65

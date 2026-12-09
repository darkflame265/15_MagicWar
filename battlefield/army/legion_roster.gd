class_name LegionRoster
extends RefCounted
## Run-only inventory and desired deployment. No permanent profile writes.
const COSTS := [1,4,1,2,2]
const START_CAP := 5
const BASE_MAX_CAP := 10
const MAX_CAP := 25
const CLEAR_GAIN := 1
const UPGRADE_GAIN := 3
const UPGRADE_COSTS := [20,30,45,60,80]
var base_capacity := START_CAP
var upgrade_rank := 0
var capacity: int = START_CAP
var owned := PackedInt32Array([0,0,0,0,0])
var assigned := PackedInt32Array([0,0,0,0,0])

func used() -> int:
	var total := 0
	for i in COSTS.size():
		total += assigned[i] * int(COSTS[i])
	return total

func maximum(role: int) -> int:
	if role < 0 or role >= COSTS.size():
		return 0
	return mini(owned[role], assigned[role] + floori(float(maxi(0, capacity - used())) / float(COSTS[role])))

func set_count(role: int, count: int) -> bool:
	if role < 0 or role >= COSTS.size():
		return false
	var next := clampi(count, 0, maximum(role))
	if next == assigned[role]:
		return false
	assigned[role] = next
	return true

func credit(role: int, count: int = 1) -> void:
	if role >= 0 and role < owned.size():
		owned[role] += maxi(0, count)

func advance_clear() -> void:
	base_capacity = mini(BASE_MAX_CAP, base_capacity + CLEAR_GAIN)
	_refresh_capacity()

func _refresh_capacity() -> void:
	capacity = mini(MAX_CAP, base_capacity + upgrade_rank * UPGRADE_GAIN)

func next_cost() -> int:
	return int(UPGRADE_COSTS[upgrade_rank]) if upgrade_rank < UPGRADE_COSTS.size() else 0

func can_upgrade(souls: SoulEconomy) -> bool:
	return souls != null and next_cost() > 0 and souls.balance >= next_cost() and capacity < MAX_CAP

func upgrade(souls: SoulEconomy) -> bool:
	if not can_upgrade(souls) or not souls.pay(next_cost()):
		return false
	upgrade_rank += 1
	_refresh_capacity()
	return true

func fill_available() -> void:
	for role in COSTS.size():
		set_count(role, maximum(role))

static func role_index(role: int) -> int:
	var index := ArmyFormation.BATTLE_ROLES.find(role)
	# Captured knights become basic skeletons; clerics become mages.
	if role == BattalionBattle.Role.CLERIC:
		return ArmyFormation.MAGE
	return index if index >= 0 else ArmyFormation.WEAK

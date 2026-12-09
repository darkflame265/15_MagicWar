class_name SoulEconomy
extends RefCounted

const KILL_CAP := 30
const CLEAR_REWARD := 10
const ELITE_CLEAR_REWARD := 20
const BOSS_REWARD := 50
var item_rate := 1.0
var item_clear_bonus := 0
var balance := 0
var earned := 0
var spent := 0

class StageLedger:
	var kill_fraction := 0.0
	var kill_earned := 0
	var clear_reward := 0
	var boss_paid := false
	var claimed_slots: Dictionary[Vector2i, bool] = {}

func grant(amount: int) -> int:
	var gain := maxi(0, amount)
	balance += gain
	earned += gain
	return gain

func award_kill(ledger: StageLedger, value: int) -> int:
	ledger.kill_fraction += maxi(0,value)*item_rate
	var whole := floori(ledger.kill_fraction + 0.00001)
	ledger.kill_fraction -= whole
	var gain := mini(whole,maxi(0,roundi(KILL_CAP*item_rate)-ledger.kill_earned))
	ledger.kill_earned += gain
	return grant(gain)

func award_enemy(value: int, slot: Vector2i, ledger: StageLedger) -> int:
	if ledger.claimed_slots.has(slot):
		return 0
	ledger.claimed_slots[slot] = true
	return award_kill(ledger,value)

func award_clear(ledger: StageLedger, elite := false) -> int:
	if ledger.clear_reward > 0:
		return 0
	ledger.clear_reward = (ELITE_CLEAR_REWARD if elite else CLEAR_REWARD)+item_clear_bonus
	return grant(ledger.clear_reward)

func award_boss(ledger: StageLedger) -> int:
	if ledger.boss_paid:
		return 0
	ledger.boss_paid = true
	return grant(BOSS_REWARD)

func pay(cost: int) -> bool:
	if cost <= 0 or balance < cost:
		return false
	balance -= cost
	spent += cost
	return true

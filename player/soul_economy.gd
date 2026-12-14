class_name SoulEconomy
extends RefCounted

const KILL_CAP := 30
const CLEAR_REWARD := 10
const BOSS_REWARD := 50
var balance := 0
var earned := 0
var spent := 0

class StageLedger:
	var kill_fraction := 0.0
	var kill_earned := 0
	var clear_reward := 0
	var boss_paid := false
	var claimed_slots: Dictionary[Vector2i, bool] = {}

	func copy() -> StageLedger:
		var result:=StageLedger.new()
		result.kill_fraction=kill_fraction
		result.kill_earned=kill_earned
		result.clear_reward=clear_reward
		result.boss_paid=boss_paid
		result.claimed_slots.assign(claimed_slots)
		return result


func grant(amount: int) -> int:
	var gain := maxi(0, amount)
	balance += gain
	earned += gain
	return gain

func award_kill(ledger: StageLedger, value: int) -> int:
	ledger.kill_fraction += maxi(0,value)
	var whole := floori(ledger.kill_fraction + 0.00001)
	ledger.kill_fraction -= whole
	var gain := mini(whole,maxi(0,KILL_CAP-ledger.kill_earned))
	ledger.kill_earned += gain
	return grant(gain)

func award_enemy(value: int, slot: Vector2i, ledger: StageLedger) -> int:
	if ledger.claimed_slots.has(slot):
		return 0
	ledger.claimed_slots[slot] = true
	return award_kill(ledger,value)

func award_clear(ledger: StageLedger) -> int:
	if ledger.clear_reward > 0:
		return 0
	ledger.clear_reward = CLEAR_REWARD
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

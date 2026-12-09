extends SceneTree

const LootCarrier = preload("res://battlefield/loot_carrier.gd")
const ROLE := BattalionBattle.Role
var checks := 0
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL ", label)

func fixture() -> BattalionBattle:
	var battle := BattalionBattle.new()
	battle.setup_gate_room(Rect2(0,0,1600,1200), BarrierSystem.new(), BattleSpells.new())
	battle._add_squad(0, ROLE.SHIELD, Vector2(100,400), Vector2.ZERO, 2, true)
	battle._add_squad(1, ROLE.SHIELD, Vector2(600,400), Vector2.ZERO, 5)
	battle._add_squad(1, ROLE.RANGED, Vector2(900,400), Vector2.ZERO, 4)
	battle.spawn_traveler(Vector2(900,800))
	battle._add_squad(1, ROLE.SKELETON, Vector2(1200,400), Vector2.ZERO, 2, true)
	return battle

func run() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 815
	var counts := PackedInt32Array([0,0,0])
	for i in 100000:
		counts[LootCarrier.roll_count(rng)] += 1
	check(absf(counts[0]/100000.0-0.95)<0.004,"95% no carrier")
	check(absf(counts[1]/100000.0-0.045)<0.004,"4.5% single carrier")
	check(absf(counts[2]/100000.0-0.005)<0.002,"0.5% double carrier")
	print("DISTRIBUTION ", counts)
	var loot := LootCarrier.new()
	var battle := fixture()
	check(LootCarrier.eligible(battle).size()==9,"exclude allies, civilians and undead")
	loot.bind("none",battle,rng,0)
	check(loot.carriers.is_empty(),"forced zero")
	loot.bind("none",battle,rng,2)
	check(loot.carriers.is_empty(),"zero roll cannot reroll")
	loot.bind("one",battle,rng,1)
	check(loot.carriers.size()==1,"forced one")
	loot.bind("two",battle,rng,2)
	check(loot.carriers.size()==2 and loot.carriers[0]!=loot.carriers[1],"two unique soldiers")
	var keys := loot.keys.duplicate()
	var ordinals: PackedInt32Array = loot.rolls["two"]
	var first := loot.carriers[0]
	first.take_damage(100000.0,0.0)
	check(loot.poll(0.0)==1 and loot.pending.size()==1,"damage death triggers once")
	check(loot.poll(0.0)==0 and loot.pending.size()==1,"no repeated reward")
	loot.pending.clear()
	var replacement := fixture()
	loot.bind("two",replacement,rng,0)
	check(loot.rolls["two"]==ordinals and loot.keys.size()==1 and loot.keys[0]==keys[1],"rebuild preserves unclaimed ordinal, never rerolls")
	loot.carriers[0].hp=0.0
	check(loot.poll(1.0)==1,"direct native-style HP transition detected")
	loot.pending.clear()
	loot.bind("two",fixture(),rng,2)
	check(loot.carriers.is_empty(),"claimed carriers never respawn")
	loot.bind("double",fixture(),rng,2)
	for soldier in loot.carriers:
		soldier.hp=0.0
	check(loot.poll(2.0)==2 and loot.pending.size()==2,"simultaneous kills queue both")
	loot.reset()
	check(loot.pending.is_empty() and loot.rolls.is_empty() and loot.claimed.is_empty(),"new run resets all claims")

	var arena = load("res://battlefield/arena.tscn").instantiate()
	root.add_child(arena)
	arena.set_process(false)
	arena.set_physics_process(false)
	arena.unlocks.saves_enabled=false
	arena._loot_force_count=2
	arena._activate_village_from(arena.forest.area,LordGate.new(),LordGate.APPROACH_START)
	check(arena._loot_carriers.carriers.size()==2,"campaign entry binds two real guards")
	var map = arena._active_map()
	for soldier in arena._loot_carriers.carriers:
		soldier.take_damage(100000.0,arena.barriers.clock)
	arena._physics_process(1.0/60.0)
	check(arena._artifact_reward.visible and paused and arena._loot_reward_open,"real arena immediately pauses and opens item reward")
	check(not arena._artifact_drop.active and not map.cleared,"no soul crystal and no premature clear")
	check(arena._items.pending.size()==3 and arena._loot_carriers.pending.size()==1,"three choices and second reward waiting")
	if not arena._items.pending.is_empty():
		arena._choose_artifact(arena._items.pending[0])
	check(arena._items.owned.size()==1 and paused and arena._artifact_reward.visible and arena._loot_reward_open,"second selection opens without unpausing")
	if not arena._items.pending.is_empty():
		arena._choose_artifact(arena._items.pending[0])
	check(arena._items.owned.size()==2 and not paused and not arena._artifact_reward.visible,"both choices applied then resume")
	check(not arena._check_loot_carriers(),"no duplicate after selection")
	arena._item_stage_clear()
	check(arena._items.pending.is_empty() and not arena._artifact_drop.active,"ordinary clear no guaranteed item")
	arena._loot_carriers.pending.append("test/full")
	arena._items.owned.assign([0,1,2,3,4,5])
	check(arena._open_next_loot_reward(),"full inventory reward opens")
	if not arena._items.pending.is_empty():
		var next: int=arena._items.pending[0]
		arena._artifact_reward.replace_slot=0
		arena._choose_artifact(next)
		check(arena._items.owned.size()==6 and arena._items.owned[0]==next and not paused,"replace old item and resume")
	arena._loot_carriers.pending.append("test/skip")
	check(arena._open_next_loot_reward(),"skip fixture opens")
	arena._dismiss_artifact_reward()
	check(arena._items.pending.is_empty() and not paused and not arena._artifact_reward.visible,"dismiss discards and resumes")
	arena._offer_items("treasure_test",1)
	check(arena._artifact_drop.active and arena._artifact_drop.is_item and not arena._items.pending.is_empty(),"treasure crystal preserved")
	arena.free()
	print("LOOT CARRIER: ",checks-failures,"/",checks," passed")
	quit(0 if failures==0 else 1)

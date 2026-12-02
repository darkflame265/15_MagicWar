extends SceneTree

var village: VillageA
var battle: BattalionBattle
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, label: String) -> void:
	if ok:
		print("PASS ", label)
	else:
		failures += 1
		printerr("FAIL ", label)

func create_village() -> void:
	village = VillageA.new()
	var map := BattleStage.new()
	map.battle = BattalionBattle.new()
	map.barriers = BarrierSystem.new()
	map.spells = BattleSpells.new()
	village.setup(map)
	battle = map.battle

func _run() -> void:
	create_village()
	check(battle.counts.y == 20, "20 civilians")
	var all_civilians := true
	for squad in battle.squads:
		all_civilians = all_civilians and squad.role == BattalionBattle.Role.TRAVELER
	check(all_civilians, "no soldiers")
	village.advance(Vector2(230, 365), 1.0/60.0)
	var alerted := 0
	for person in village.civilians:
		if person.state != VillageA.State.WORK:
			alerted += 1
	check(alerted > 0 and alerted < 20, "local alert: %d/20" % alerted)
	# Force all six residents to detect danger, with the player fixed on the left.
	for person in village.civilians:
		person.state = VillageA.State.STARTLED
		person.notice_at = -1.0
	var escaped := false
	var overdue := false
	for i in 1800:
		battle.clock += 1.0/60.0
		village.advance(Vector2(120, 520), 1.0/60.0)
		for person in village.civilians:
			if person.state in [VillageA.State.RETREAT, VillageA.State.EVACUATE, VillageA.State.SHELTER]:
				if person.body.position.x > 1822.0 or person.body.position.y > 982.0 or person.body.position.x < 98.0 or person.body.position.y < 98.0:
					escaped = true
			if person.state == VillageA.State.RETREAT and battle.clock > person.retreat_until + 0.03:
				overdue = true
	var slots := {}
	var residents := 0
	var resist := 0
	var shelter_min_gap := INF
	for person in village.civilians:
		if person.job == VillageA.Job.RESIDENT:
			print("resident ", person.shelter_slot, " state=", person.state, " pos=", person.body.position, " goal=", person.goal)
			if person.state == VillageA.State.SHELTER:
				residents += 1
			slots[person.shelter_slot] = true
			for other in village.civilians:
				if other != person and other.job == VillageA.Job.RESIDENT:
					shelter_min_gap = minf(shelter_min_gap, person.body.position.distance_to(other.body.position))
		elif person.state == VillageA.State.RESIST:
			resist += 1
	check(slots.size() == 6 and not slots.has(-1), "six unique shelter slots")
	check(residents == 6, "all six residents arrive: %d" % residents)
	check(shelter_min_gap >= 44.0, "shelter min gap: %.2f" % shelter_min_gap)
	check(resist == 14 and not overdue, "14 resist, retreat terminates")
	check(not escaped, "evacuation remains inside safe field")
	# Force a nearby skeleton to be the closest threat and test a completed attack.
	create_village()
	var farmer := village.civilians[0]
	battle._add_squad(0, BattalionBattle.Role.SKELETON, farmer.body.position + Vector2(42,0), Vector2.ZERO, 1, true)
	var skeleton := battle.squads[-1].soldiers[0]
	var hp := skeleton.hp
	farmer.state = VillageA.State.RESIST
	farmer.notice_at = -1.0
	village.alerted = true
	var allies: Array[BattalionBattle.Soldier] = [skeleton]
	for i in 65:
		battle.clock += 1.0/60.0
		village._resist(farmer, Vector2(1700, 900), allies, 1.0/60.0)
	check(skeleton.hp < hp, "civilian attacks skeleton: %.2f -> %.2f" % [hp, skeleton.hp])
	quit(1 if failures > 0 else 0)

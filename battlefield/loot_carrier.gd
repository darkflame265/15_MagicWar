extends RefCounted
## Run-local loot rolls. Store enemy ordinals, not object IDs, so rebuilt maps cannot reroll.
const STAGE_CHANCE := 0.05
const SECOND_CHANCE := 0.10
const MAX_CARRIERS := 2
const GOLD := Color("#ffe08a")
var rolls: Dictionary = {}
var claimed: Dictionary[String, bool] = {}
var carriers: Array[BattalionBattle.Soldier] = []
var keys: Array[String] = []
var pending: Array[String] = []
var bursts: Array[Vector3] = []

func reset() -> void:
	rolls.clear()
	claimed.clear()
	pending.clear()
	unbind()

func unbind() -> void:
	carriers.clear()
	keys.clear()
	bursts.clear()

static func roll_count(rng: RandomNumberGenerator) -> int:
	if rng.randf() >= STAGE_CHANCE:
		return 0
	return 2 if rng.randf() < SECOND_CHANCE else 1

func bind(stage_key: String, battle: BattalionBattle, rng: RandomNumberGenerator, forced := -1) -> void:
	unbind()
	if battle == null:
		return
	if not rolls.has(stage_key):
		var count := roll_count(rng) if forced < 0 else clampi(forced, 0, MAX_CARRIERS)
		var chosen := PackedInt32Array()
		if count > 0:
			var candidates := eligible(battle)
			var available := PackedInt32Array()
			for i in candidates.size():
				available.append(i)
			for i in mini(count, available.size()):
				var slot := rng.randi_range(0, available.size()-1)
				chosen.append(available[slot])
				available.remove_at(slot)
		rolls[stage_key] = chosen
	var ordinals: PackedInt32Array = rolls[stage_key]
	if ordinals.is_empty():
		return
	var candidates := eligible(battle)
	for ordinal in ordinals:
		var key := "%s/loot/%d" % [stage_key, ordinal]
		if ordinal < candidates.size() and not claimed.has(key):
			var soldier := candidates[ordinal]
			if soldier.hp > 0.0:
				carriers.append(soldier)
				keys.append(key)

static func eligible(battle: BattalionBattle) -> Array[BattalionBattle.Soldier]:
	var result: Array[BattalionBattle.Soldier] = []
	for squad in battle.squads:
		if squad.team != 1:
			continue
		for soldier in squad.soldiers:
			if soldier.team == 1 and not soldier.undead and soldier.field_role != BattalionBattle.Role.TRAVELER and soldier.recruitable_after_defeat:
				result.append(soldier)
	return result

## Poll at most two references after all damage pathways have completed, including native melee.
func poll(clock: float) -> int:
	var deaths := 0
	for i in range(carriers.size()-1, -1, -1):
		var soldier := carriers[i]
		if soldier.hp > 0.0:
			continue
		var key := keys[i]
		if not claimed.has(key):
			claimed[key] = true
			pending.append(key)
			bursts.append(Vector3(soldier.position.x, soldier.position.y, clock))
			deaths += 1
		carriers.remove_at(i)
		keys.remove_at(i)
	for i in range(bursts.size()-1, -1, -1):
		if clock-bursts[i].z >= 0.65:
			bursts.remove_at(i)
	return deaths

func draw_world(canvas: CanvasItem, fraction: float, clock: float) -> void:
	for soldier in carriers:
		if soldier.hp <= 0.0 or not soldier.active or soldier.team != 1:
			continue
		var point := soldier.previous.lerp(soldier.position, fraction)
		var radius := maxf(16.0, soldier.hit_radius)
		var pulse := 0.5+0.5*sin(clock*4.0)
		var foot := point+Vector2(0, radius*0.45)
		var ring := PackedVector2Array()
		for i in 33:
			var angle := TAU*float(i)/32.0
			ring.append(foot+Vector2(cos(angle), sin(angle)*0.48)*(radius+5.0))
		canvas.draw_polyline(ring, Color(GOLD,0.75+0.25*pulse), 2.5, true)
		var head := point+Vector2(0,-maxf(36.0,radius*2.0)-5.0*sin(clock*3.0))
		var diamond := PackedVector2Array([head+Vector2(0,-8),head+Vector2(6,0),head+Vector2(0,8),head+Vector2(-6,0)])
		canvas.draw_colored_polygon(diamond, Color("#b77a28"))
		diamond.append(diamond[0])
		canvas.draw_polyline(diamond,GOLD,2.0,true)
		for i in 4:
			var angle := clock*1.5+TAU*float(i)/4.0
			var spark := point+Vector2(cos(angle)*(radius+10.0),sin(angle)*(radius+5.0)-12.0)
			var size := 2.0+2.0*pulse
			canvas.draw_line(spark-Vector2(size,0),spark+Vector2(size,0),GOLD,1.5,true)
			canvas.draw_line(spark-Vector2(0,size),spark+Vector2(0,size),GOLD,1.5,true)
	for burst in bursts:
		var age := clampf((clock-burst.z)/0.65,0.0,1.0)
		var center := Vector2(burst.x,burst.y)
		for i in 10:
			var angle := TAU*float(i)/10.0
			var point := center+Vector2.from_angle(angle)*(12.0+42.0*age)
			canvas.draw_circle(point,3.0*(1.0-age)+0.5,Color(GOLD,1.0-age))

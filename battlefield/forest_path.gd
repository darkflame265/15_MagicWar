class_name ForestPath
extends RefCounted

const FIELD := Rect2(0, 0, 1280, 720)
const START := Vector2(195, 420)
const WAKE_GRAVE := Vector2(147, 382)
const GATEWAY := Vector2(1160, 300)
const CART := Vector2(740, 347)
const CART_BODY := [Vector2(719, 320), Vector2(763, 296)]
const TREE_TRUNK := [Vector2(818, 246), Vector2(832, 238)]
const CART_DEPTH := 321.0
const TREE_DEPTH := 247.0
const FOOT_OFFSET := 10.0
const RECRUIT_COUNT := 5
const NOTICE_RADIUS := 295.0
const NOTICE_HOLD := 0.23
const NOTICE_DURATION := 0.51
const WORK_IMPACT_PHASE := 0.56
const CHOP_POINT := Vector2(817, 236)
const ATLAS := preload("res://art/environment/forest_path/travelers.webp")
const WORK_ATLAS := preload("res://art/environment/forest_path/forest_work.webp")
const CELL := Vector2(128, 128)
const WORK_CELL := Vector2(160, 160)
const BODIES := Rect2(-24, -30, 48, 48)

enum Trade { MERCHANT, PORTER, GUIDE, WOODCUTTER }

class Traveler:
	var body: BattalionBattle.Soldier
	var trade: Trade
	var station: Vector2
	var work_offset := 0.0
	var work_cycle := -1
	var work_hit_at := -INF
	var notice_at := INF
	var melee := CivilianMelee.new()

var area: BattleStage
var travelers: Array[Traveler] = []
var alerted := false
var recruited := false
var recruited_at := -INF
var tree_hit_at := -INF
var tree_station: Workstation
var travel_conversation := PreparationConversation.new()

static func at_gateway(point: Vector2) -> bool:
	return point.distance_squared_to(GATEWAY) <= 120.0 ** 2

func deploy_travelers(battle: BattalionBattle) -> void:
	for edge in [CART_BODY, TREE_TRUNK]:
		var a: Vector2 = edge[0]
		var b: Vector2 = edge[1]
		var offset := a.direction_to(b).orthogonal() * (8.0 if edge == CART_BODY else 5.0)
		battle.cover.add_footprint(PackedVector2Array([a + offset, b + offset, b - offset, a - offset]))
	var stations := [CART + Vector2(53, 12), Vector2(582, 475), Vector2(663, 482), Vector2(855, 362), Vector2(786, 236)]
	var trades: Array[Trade] = [Trade.MERCHANT, Trade.PORTER, Trade.PORTER, Trade.GUIDE, Trade.WOODCUTTER]
	for index in stations.size():
		var traveler := Traveler.new()
		traveler.trade = trades[index]
		traveler.melee.configure(0.0 if traveler.trade == Trade.MERCHANT else 2.0, 1.10,
			0.35 if traveler.trade == Trade.WOODCUTTER else 0.32, 0.24 if traveler.trade == Trade.WOODCUTTER else 0.20,
			14.0 if traveler.trade in [Trade.GUIDE, Trade.WOODCUTTER] else 12.0, 0.50)
		traveler.station = stations[index]
		traveler.work_offset = index * 0.46
		traveler.body = battle.spawn_traveler(traveler.station)
		traveler.body.attack_direction = Vector2.LEFT if traveler.trade == Trade.MERCHANT else Vector2.RIGHT
		travelers.append(traveler)
		if traveler.trade == Trade.WOODCUTTER:
			tree_station = Workstation.new()
			tree_station.configure(Workstation.Kind.TREE,CHOP_POINT,traveler.station,CHOP_POINT,traveler.body.get_instance_id(),traveler.work_offset)
			tree_station.period = _work_period(traveler.trade)
			tree_station.impact_phase = WORK_IMPACT_PHASE
	travel_conversation.begin([travelers[0].body,travelers[3].body],battle.clock)

func advance_preparation(battle: BattalionBattle, delta: float) -> void:
	for traveler in travelers:
		if traveler.body.hp <= 0.0 or not traveler.body.active or battle.clock < maxf(traveler.body.stun_until,traveler.body.blink_until):
			if traveler.trade == Trade.WOODCUTTER and tree_station != null:
				tree_station.stop(battle.clock)
			continue
		traveler.body.previous = traveler.body.position
		if traveler.trade not in [Trade.MERCHANT,Trade.GUIDE]:
			_work(battle, traveler, delta)
		else:
			traveler.body.velocity = Vector2.ZERO
	travel_conversation.advance(battle.clock,area == null or not area.combat_started)

func advance(battle: BattalionBattle, player: Vector2, delta: float) -> float:
	if recruited:
		_follow_player(battle, player, delta)
		return 0.0
	if not alerted:
		_notice_player(battle.clock, player)
	var damage := 0.0
	for traveler in travelers:
		var unit := traveler.body
		if unit.hp <= 0.0 or not unit.active:
			traveler.melee.cancel()
			continue
		unit.previous = unit.position
		if battle.clock < maxf(unit.stun_until, unit.blink_until):
			unit.velocity = Vector2.ZERO
			traveler.melee.cancel()
			continue
		if battle.clock < traveler.notice_at:
			unit.velocity = Vector2.ZERO
			if area == null or not area.combat_started:
				_work(battle, traveler, delta)
			continue
		if battle.clock - traveler.notice_at < NOTICE_HOLD:
			unit.velocity = Vector2.ZERO
			unit.attack_direction = unit.position.direction_to(player)
			continue
		if traveler.trade == Trade.MERCHANT:
			_move(battle, unit, CART + Vector2(142, -40), 100.0, delta)
			continue
		if traveler.melee.busy(battle.clock):
			damage += traveler.melee.advance(battle, unit, player)
			continue
		if traveler.melee.can_touch(battle, unit, player, battle.player_target):
			unit.velocity = Vector2.ZERO
			unit.attack_direction = unit.position.direction_to(player)
			traveler.melee.begin(battle, unit, player, battle.player_target, true)
		else:
			_move(battle, unit, player, 119.0, delta)
	return damage

func _notice_player(clock: float, player: Vector2) -> void:
	var witness: Traveler
	var first_hit: Traveler
	var nearest := NOTICE_RADIUS ** 2
	for traveler in travelers:
		var unit := traveler.body
		if unit.hp < unit.max_hp and (first_hit == null or unit.last_damage_at < first_hit.body.last_damage_at):
			first_hit = traveler
		var gap := unit.position.distance_squared_to(player)
		if unit.hp > 0.0 and gap <= nearest:
			nearest = gap
			witness = traveler
	if first_hit != null:
		if first_hit.body.hp > 0.0:
			witness = first_hit
		else:
			nearest = INF
			for traveler in travelers:
				var gap := traveler.body.position.distance_squared_to(first_hit.body.position)
				if traveler.body.hp > 0.0 and gap < nearest:
					nearest = gap
					witness = traveler
	if witness == null:
		return
	alerted = true
	witness.notice_at = clock
	var delay := 0.20
	for traveler in travelers:
		if traveler == witness or traveler.body.hp <= 0.0:
			continue
		traveler.notice_at = clock + delay
		delay += 0.06

func _work(battle: BattalionBattle, traveler: Traveler, delta: float) -> void:
	var unit := traveler.body
	if traveler.trade == Trade.GUIDE:
		var patrol := (1.0 - cos(battle.clock * 0.71)) * 0.5
		_move(battle, unit, traveler.station + Vector2(107, -32) * patrol, 48.0, delta)
		return
	unit.velocity = Vector2.ZERO
	if traveler.trade == Trade.MERCHANT:
		return
	if traveler.trade == Trade.WOODCUTTER and tree_station != null:
		var before := tree_station.impact_count
		tree_station.advance(battle.clock,true)
		if tree_station.impact_count != before:
			traveler.work_hit_at = battle.clock
			tree_hit_at = battle.clock
		return
	var period := _work_period(traveler.trade)
	var index := Workstation.cycle_at(battle.clock,traveler.work_offset,period)
	var phase := Workstation.phase_at(battle.clock,traveler.work_offset,period)
	if phase >= WORK_IMPACT_PHASE and phase < WORK_IMPACT_PHASE + 0.15 and traveler.work_cycle != index:
		traveler.work_cycle = index
		traveler.work_hit_at = battle.clock
		if traveler.trade == Trade.WOODCUTTER:
			tree_hit_at = battle.clock

static func _work_period(trade: Trade) -> float:
	return 1.78 if trade == Trade.PORTER else 2.12

func stop_workstations() -> void:
	travel_conversation.stop(area.battle.clock)
	if tree_station != null:
		tree_station.stop(area.battle.clock)

func tree_sway(clock: float) -> float:
	if (area != null and area.combat_started) or (tree_station != null and not tree_station.active):
		return 0.0
	var age := clock - tree_hit_at
	if age < 0.0 or age >= 0.44:
		return 0.0
	return sin(age * 35.0) * (1.0 - age / 0.44) * 0.037

func _move(battle: BattalionBattle, unit: BattalionBattle.Soldier, goal: Vector2, speed: float, delta: float) -> void:
	battle._steer_soldier(unit, goal, speed, delta)
	var step := unit.position - unit.previous
	if step.length_squared() > 0.03:
		unit.attack_direction = step.normalized()

func _follow_player(battle: BattalionBattle, player: Vector2, delta: float) -> void:
	var follower_index := 0
	for squad in battle.squads:
		if squad.team != 0:
			continue
		for unit in squad.soldiers:
			if not unit.active or unit.hp <= 0.0:
				continue
			unit.previous = unit.position
			var offset := Vector2(-78.0 - floori(follower_index / 4.0) * 44.0, (follower_index % 4 - 1.5) * 34.0) if battle.counts.x > 5 else Vector2(-78.0 - floori(follower_index / 2.0) * 44.0, -24.0 if follower_index % 2 == 0 else 24.0)
			follower_index += 1
			_move(battle, unit, battle._within_field(player + offset), 165.0, delta)
			if unit.position.distance_squared_to(unit.previous) > 0.03:
				unit.skeleton.facing = unit.attack_direction

func can_raise() -> bool:
	return not recruited and area.battle.counts.y == 0

func raise_party(player: Vector2) -> Vector2:
	var battle := area.battle
	var occupied := PackedVector3Array([Vector3(player.x, player.y, CombatTarget.DEFAULT_HIT_RADIUS)])
	var landings := PackedVector2Array()
	var center := Vector2.ZERO
	for traveler in travelers:
		var grave := traveler.body.position
		var landing := BattleSpells.nearby_landing(grave, occupied, FIELD, battle.cover, BattalionBattle.INFANTRY_HIT_RADIUS)
		if not landing.is_finite():
			landing = BattleSpells.nearby_landing(START, occupied, FIELD, battle.cover, BattalionBattle.INFANTRY_HIT_RADIUS)
		landings.append(landing)
		occupied.append(Vector3(landing.x, landing.y, BattalionBattle.INFANTRY_HIT_RADIUS))
		center += landing
	battle.raise_forest_party(landings)
	recruited = true
	recruited_at = battle.clock
	return center / landings.size()

func draw_arrival(canvas: CanvasItem, clock: float) -> void:
	if clock < 0.95:
		var progress := clampf(clock / 0.95, 0.0, 1.0)
		ResurrectionFx.draw_rise(canvas, WAKE_GRAVE, progress)
		ResurrectionFx.draw_recovery(canvas, START + Vector2(0, 11), 20.0, progress * ResurrectionFx.RECOVERY_DURATION)

func draw_party(canvas: CanvasItem, clock: float, fraction: float, back: float, front: float) -> void:
	for traveler in travelers:
		var unit := traveler.body
		var point := unit.previous.lerp(unit.position, fraction) if unit.hp > 0.0 else unit.position
		if not in_depth_slice(point, back, front):
			continue
		if unit.hp <= 0.0:
			if not recruited:
				SkeletonPose.draw_grave(canvas, unit.position, can_raise())
			continue
		var facing := unit.attack_direction
		var noticed := clock >= traveler.notice_at
		if noticed:
			TroopPose.draw_team_ring(canvas, point + Vector2(0, 11), unit.hit_radius, false)
		var flash := clampf(1.0 - (CombatEffects.now() - unit.hit_at) / 0.12, 0.0, 1.0)
		if noticed and CivilianPose.draw_attack(canvas, traveler.melee, CivilianPose.FOREST_STYLE[traveler.trade], point, clock, Color.WHITE * (1.0 + flash * 0.42)):
			var notice_age := clock - traveler.notice_at
			if notice_age >= 0.0 and notice_age < NOTICE_DURATION:
				_draw_notice(canvas, point, notice_age)
			continue
		var working := not noticed and (area == null or not area.combat_started) and unit.active and clock >= maxf(unit.stun_until,unit.blink_until)
		if working:
			_draw_work_contact(canvas, traveler, clock)
		var row := 0
		if unit.velocity.length_squared() > 12.0 ** 2:
			row = 1 + int(sin(clock * 11.0 + traveler.work_offset) < 0.0)
		var column := int(traveler.trade) * 2 + int(facing.y < -0.24)
		var atlas := ATLAS
		var cell := CELL
		if working and traveler.trade in [Trade.PORTER, Trade.WOODCUTTER]:
			atlas = WORK_ATLAS
			cell = WORK_CELL
			row = int(traveler.trade == Trade.WOODCUTTER)
			var period := _work_period(traveler.trade)
			var phase := fposmod(clock + traveler.work_offset, period) / period
			if phase >= 0.32 and phase < WORK_IMPACT_PHASE:
				column = 1
			elif phase >= WORK_IMPACT_PHASE and phase < 0.72:
				column = 2
			else:
				column = 3 if phase >= 0.72 and phase < 0.91 else 0
		elif traveler.trade == Trade.WOODCUTTER:
			atlas = WORK_ATLAS
			cell = WORK_CELL
			column = row
			row = 2 + int(facing.y < -0.24)
		var source := Rect2(Vector2(column, row) * cell, cell)
		canvas.draw_set_transform(point, 0.0, Vector2(-1.0 if facing.x < 0.0 else 1.0, 1.0))
		canvas.draw_texture_rect_region(atlas, BODIES, source, Color.WHITE * (1.0 + flash * 0.42))
		canvas.draw_set_transform_matrix(Transform2D.IDENTITY)
		var notice_age := clock - traveler.notice_at
		if notice_age >= 0.0 and notice_age < NOTICE_DURATION:
			_draw_notice(canvas, point, notice_age)

static func in_depth_slice(point: Vector2, back: float, front: float) -> bool:
	var foot := point.y + FOOT_OFFSET
	return foot >= back and foot < front

static func _draw_work_contact(canvas: CanvasItem, traveler: Traveler, clock: float) -> void:
	var age := clock - traveler.work_hit_at
	if age < 0.0 or age >= 0.34:
		return
	var progress := age / 0.34
	var chopping := traveler.trade == Trade.WOODCUTTER
	var contact := CHOP_POINT if chopping else traveler.station + Vector2(13, 12)
	var ink := Color("#efd39f") if chopping else Color("#c1a780")
	for i in 4:
		var direction := Vector2.from_angle(-2.95 + i * 0.72)
		var point := contact + direction * (4.0 + progress * 18.0)
		point.y += progress * progress * 8.0
		if chopping:
			canvas.draw_line(point, point + direction * 3.2, Color(ink, 0.88 * (1.0 - progress)), 2.0, true)
		else:
			canvas.draw_circle(point, 2.0 + progress * 1.8, Color(ink, 0.55 * (1.0 - progress)), true, -1.0, true)

static func _draw_notice(canvas: CanvasItem, point: Vector2, age: float) -> void:
	var opacity := 1.0 - smoothstep(NOTICE_DURATION - 0.16, NOTICE_DURATION, age)
	var rise := 6.0 * smoothstep(0.0, 0.13, age)
	var origin := point + Vector2(-4, -29.0 - rise)
	var font := ThemeDB.fallback_font
	canvas.draw_string_outline(font, origin, "!", HORIZONTAL_ALIGNMENT_LEFT, -1, 25, 7, Color("#331018", opacity))
	canvas.draw_string(font, origin, "!", HORIZONTAL_ALIGNMENT_LEFT, -1, 25, Color("#ff5968", opacity))

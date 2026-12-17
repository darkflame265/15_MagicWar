class_name BattleStage
extends RefCounted

enum Stage { MAP_A, MAP_B }
enum CombatMode { STANDARD, BULLET_HELL }
enum NativeCombatMode { UNSUPPORTED, STANDARD, CIVILIAN, DUEL, PROTOTYPE }
var native_combat_mode := NativeCombatMode.UNSUPPORTED
const PLAYER_PROJECTILE_HIT_RADIUS := 3.0
const BULLET_HELL_HIT_RADIUS := PLAYER_PROJECTILE_HIT_RADIUS
const BULLET_HELL_FOCUS_SPEED := 130.0
var combat_mode := CombatMode.STANDARD

func player_projectile_radius() -> float:
	return PLAYER_PROJECTILE_HIT_RADIUS

# Preserve the former native non-projectile radius in each combat mode.
func player_body_radius() -> float:
	return BULLET_HELL_HIT_RADIUS if combat_mode == CombatMode.BULLET_HELL else CombatTarget.DEFAULT_HIT_RADIUS


const TITLES := ["MAP A", "MAP B"]
const MAP_A_FIELD := Rect2(0, 0, 2400, 1440)
const MAP_A_ALLY_START := Vector2(320, 720)
const MAP_A_STARTING_SKELETONS := 10
const MAP_A_ENEMY_START := Vector2(1970, 720)
const STARTS := [Vector2(150, 585), Vector2(1240, 1000)]
const MAP_B_BOSS_ENTRY := Vector2(2240, 1000)
const MAX_SURVIVAL_GOLD := 6
const LINK_HALF_SPAN := 135.0
const LINK_MARGIN := 72.0
const ARRIVAL_INSET := 200.0
const MAP_B_COVER := [
	Vector4(1390, 820, 1510, 820), Vector4(1690, 1180, 1810, 1180),
	Vector4(1450, 540, 1510, 585), Vector4(1720, 1460, 1790, 1515)]

var battle: BattalionBattle
var barriers: BarrierSystem
var spells: BattleSpells
var bullets: BulletField
var boss: FieldBoss
# Entry preparation is per battlefield and is never restored by returning to the spawn.
const ENTRY_SAFE_SIZE := Vector2(250, 300)
const Deployment = preload("res://battlefield/legion_deployment.gd")
var deployment := Deployment.new()
const BackgroundObstacles = preload("res://battlefield/background_obstacles.gd")
var background_obstacles := BackgroundObstacles.new()
var deployment_portals := PackedVector2Array()
var entry_initialized := false
var combat_started := false
var entry_safe_zone := Rect2()
var entry_shown_at := -INF
var entry_ended_at := -INF
var entry_end_opacity := 0.0

func prepare_entry(point: Vector2) -> void:
	if entry_initialized:
		return
	entry_initialized = true
	entry_shown_at = barriers.clock
	entry_safe_zone = Rect2(point - ENTRY_SAFE_SIZE * 0.5, ENTRY_SAFE_SIZE).intersection(battle.field)
	if not cleared and (battle.counts.y > 0 or boss != null):
		deployment.stage(battle, point, deployment_portals)

func entry_edge_distance(point: Vector2) -> float:
	return maxf(0.0, minf(minf(point.x - entry_safe_zone.position.x, entry_safe_zone.end.x - point.x),
		minf(point.y - entry_safe_zone.position.y, entry_safe_zone.end.y - point.y)))

func entry_opacity(point: Vector2) -> float:
	if not entry_initialized:
		return 0.0
	if combat_started:
		return entry_end_opacity * (1.0 - smoothstep(0.0, 0.5, barriers.clock - entry_ended_at))
	var reveal := 1.0 - smoothstep(1.4, 2.0, barriers.clock - entry_shown_at)
	var proximity := 1.0 - smoothstep(20.0, 80.0, entry_edge_distance(point))
	return maxf(0.12 + 0.76 * proximity, 0.72 * reveal)

func begin_combat(point: Vector2) -> void:
	if combat_started:
		return
	entry_end_opacity = entry_opacity(point)
	entry_ended_at = barriers.clock
	combat_started = true
	deployment.start(battle.clock)

var cleared := false
var cleared_at := -INF
var survival_gold := 0
var army_rewards := 0
var victory_revived := 0
var victory_recruits := 0
var victory_recruit_roles: Dictionary = {}
var victory_recruit_notice := ""
var victory_eligible := 0
var recruitment_seed := 0
var recruitment_history: Dictionary = {}
var recruitment_guaranteed := false
var recruitment_override_percent := -1
var victory_recruit_rate := -1.0

var _recruited_at_victory := false
var souls: SoulEconomy
var soul_ledger := SoulEconomy.StageLedger.new()

func bind_souls(economy: SoulEconomy) -> void:
	souls = economy
	if battle == null:
		return
	battle.soul_defeated = souls.award_enemy.bind(soul_ledger) if souls != null else Callable()
	for squad in battle.squads:
		if squad.team == 1:
			for soldier in squad.soldiers:
				soldier.soul_defeated = battle.soul_defeated

func award_soul_clear() -> void:
	if souls != null and cleared:
		souls.award_clear(soul_ledger)

func award_soul_boss() -> void:
	if souls != null:
		souls.award_boss(soul_ledger)

var deployment_ranks := PackedInt32Array()
var standalone_allies := false
var received_survivors := false
var deployed_roster: Array[BattalionBattle.SurvivorSquad] = []
# Immutable stage-entry checkpoint. Attempts never inherit combat casualties
# or earnings; the transferred roster above is not mutated by deployment.
var retry_entry := Vector2.INF
var retry_souls := Vector3i.ZERO
var retry_soul_ledger: SoulEconomy.StageLedger
var retry_rng_state := 0

var counter_point := Vector2.ZERO
var counter_until := 0.0
var next_counter := 0.0

func recruit_fallen_enemies(player: Vector2) -> Vector2:
	if not cleared or _recruited_at_victory:
		return player
	_recruited_at_victory = true
	award_soul_clear()
	var plan := battle.victory_recruitment_plan(recruitment_seed, recruitment_history, recruitment_guaranteed, recruitment_override_percent)
	victory_eligible = plan.eligible.size()
	var landings := battle.raise_fallen_enemies(player, PackedInt32Array(), plan.selected)
	victory_recruits = landings.size()
	victory_recruit_rate = 100.0 * victory_recruits / victory_eligible if victory_eligible > 0 else -1.0
	victory_recruit_roles = plan.roles
	# Consume every eligible corpse's one opportunity, not just successes.
	for soldier in plan.eligible:
		soldier.recruitment_claimed = true
	for role in victory_recruit_roles:
		recruitment_history[role] = true
	assert(victory_recruits == plan.selected.size(), "Victory recruitment selection/arrival mismatch.")
	var names := {
		BattalionBattle.Role.WARRIOR: "스켈레톤 전사", BattalionBattle.Role.SKELETON: "스켈레톤", BattalionBattle.Role.RANGED: "궁수",
		BattalionBattle.Role.SHIELD: "방패병", BattalionBattle.Role.MAGE: "마법병",
		BattalionBattle.Role.CLERIC: "사제", BattalionBattle.Role.KNIGHT: "기사",
		BattalionBattle.Role.GIANT_SKELETON: "거대 스켈레톤",
	}
	var detail := PackedStringArray()
	for role in victory_recruit_roles:
		detail.append("%s +%d" % [names.get(role, str(role)), victory_recruit_roles[role]])
	if victory_eligible > 0:
		victory_recruit_notice = "승리 / 신규 아군 +%d / %d기 중 %.1f%% 편입" % [victory_recruits, victory_eligible, victory_recruit_rate]
		if not detail.is_empty():
			victory_recruit_notice += " / " + ", ".join(detail)
	else:
		victory_recruit_notice = "승리 / 아군 정비 완료"

	if landings.is_empty():
		return player
	var center := Vector2.ZERO
	for landing in landings:
		center += landing
	return center / victory_recruits

static func exit_direction(stage: Stage) -> Vector2:
	return Vector2.RIGHT if stage == Stage.MAP_A else Vector2.LEFT

static func link_center(stage: Stage, field: Rect2) -> Vector2:
	return _edge_point(field, exit_direction(stage), LINK_MARGIN)

static func arrival(direction: Vector2, field: Rect2, lane_offset: float) -> Vector2:
	var offset := clampf(lane_offset, -LINK_HALF_SPAN + 35.0, LINK_HALF_SPAN - 35.0)
	return _edge_point(field, -direction, ARRIVAL_INSET) + lane_axis(direction) * offset

static func lane_axis(direction: Vector2) -> Vector2:
	return Vector2(-direction.y, direction.x)

static func _edge_point(field: Rect2, side: Vector2, inset: float) -> Vector2:
	var half_size := field.size * 0.5
	return field.get_center() + side * (half_size - Vector2.ONE * inset)

static func crossed_link(direction: Vector2, field: Rect2, from: Vector2, to: Vector2) -> bool:
	var center := _edge_point(field, direction, LINK_MARGIN)
	var from_depth := (from - center).dot(direction)
	var to_depth := (to - center).dot(direction)
	if to_depth < 0.0:
		return false
	var across := lane_axis(direction)
	var from_lane := (from - center).dot(across)
	var to_lane := (to - center).dot(across)
	if from_depth >= 0.0:
		return absf(to_lane) <= LINK_HALF_SPAN and (absf(from_lane) > LINK_HALF_SPAN or to_depth > from_depth)
	return absf(lerpf(from_lane, to_lane, -from_depth / (to_depth - from_depth))) <= LINK_HALF_SPAN

class_name BattalionBattle
extends RefCounted

const PRIEST_ESCAPE_COOLDOWN := 10.0
const PRIEST_SELF_REVIVE_DELAY := 3.0
const PRIEST_ESCAPE_RECOVERY := 0.35
const PRIEST_ESCAPE_MIN := 180.0
const PRIEST_ESCAPE_MAX := 360.0
const PRIEST_ESCAPE_SAFE := 110.0

const FIELD := Rect2(0, 0, 3200, 2000)
const DURATION := 75.0
const ALLY_COLOR := Color("#71dba8")
const ENEMY_COLOR := Color("#ff748a")
const GRID_SIZE := 72.0
const STEERING_GROUPS := 8
# Cosmetic spacing only; never changes hit radius or terrain clearance.
const PERSONAL_SPACE := [21.0,19.0,20.0,20.0,23.0,21.0,16.0,30.0,16.0,16.0,19.0]
const CROWD_BUCKET_BUDGET := 8
const CROWD_QUERY_BUDGET := 24
const CROWD_POST_CELL := 40.0
const CROWD_POST_LEASE := 0.55
const CROWD_PUSH_LIMIT := 36.0
const CROWD_NEIGHBOR_CELLS := [Vector2i.ZERO,Vector2i.LEFT,Vector2i.RIGHT,Vector2i.UP,Vector2i.DOWN,Vector2i(-1,-1),Vector2i(1,-1),Vector2i(-1,1),Vector2i(1,1)]
const TARGET_GROUPS := 12
const RANGED_ATTACK_REACH := 690.0
const SHIELD_FACING_DOT := 0.58
const SHIELD_REDUCTION := 0.82
const WARRIOR_POWER := 3.0
const INFANTRY_HIT_RADIUS := 16.0
const SHIELD_HIT_RADIUS := 17.0
const SHIELD_SLOT_SPACING := 31.0
const UPPER_FORMATION_Y := 1000.0 - SHIELD_SLOT_SPACING * 5.0
const LOWER_FORMATION_Y := 1000.0 + SHIELD_SLOT_SPACING * 5.0
const COVER_PICK_RADIUS := 29.0
const VOLLEY_REACH := 875.0
const LOCAL_VOLLEY_HALF_WIDTH := 50.0
const EVASION_STEP := 58.0
const REAR_REPOSITION_REACH := 112.0
const ARCHER_PEEK_LEAD := 0.72
const RALLY_REACH := 550.0
const FALLBACK_DISTANCE := 180.0
const FALLBACK_TIMEOUT := 4.0
const SUPPORT_PUSH_GAP := 320.0
const LINE_REJOIN_REACH := 420.0
const VICTORY_BRAKE_TIME := 0.38
const VICTORY_GATHER_SPEED := 220.0
const VICTORY_GATHER_ACCEL := 720.0
const VICTORY_GATHER_GAP := 10.0
const VICTORY_GATHER_ARRIVAL := 3.0
enum Role { SHIELD, RANGED, MAGE, CLERIC, KNIGHT, RETIRED_SLOT_5, SKELETON, GIANT_SKELETON, TRAVELER, RESERVED_BOSS_PROXY, WARRIOR }
const CIVILIAN_HEALTH := 1.0
const CIVILIAN_ATTACK := 1.0
const RECRUITED_ROLES := {
	Role.SHIELD: Role.SHIELD,
	Role.RANGED: Role.RANGED,
	Role.MAGE: Role.MAGE,
	Role.CLERIC: Role.CLERIC,
	Role.KNIGHT: Role.KNIGHT,
	Role.SKELETON: Role.SKELETON,
	Role.WARRIOR: Role.WARRIOR,
	Role.GIANT_SKELETON: Role.GIANT_SKELETON,
	Role.TRAVELER: Role.SKELETON,
}

enum State { ADVANCE, AIM, FIRE, FALL_BACK, WATCH }

# Native Specialty IDs are independent of recruitment and animation roles.
enum Specialty { REGULAR, TRACKER, WEAVER, LANCER }

class Soldier extends CombatTarget:
	var field_role: Role
	var specialty := Specialty.REGULAR
	var company_name := ""
	func take_damage(amount: float, now: float) -> void:
		if amount <= 0.0 or hp <= 0.0:
			return
		super.take_damage(amount, now)
		if team == 1 and hp <= 0.0 and not soul_paid:
			soul_paid = true
			if soul_defeated.is_valid():
				var value := 1
				match field_role:
					Role.TRAVELER: value = 1
					Role.SHIELD, Role.MAGE, Role.CLERIC: value = 3
					Role.KNIGHT, Role.GIANT_SKELETON: value = 3
				soul_defeated.call(value, Vector2i(squad_index,formation_index))

	var soul_paid := false
	var soul_defeated: Callable
	var recruitment_claimed := false
	var recruitable_after_defeat := true
	var undead := false
	var deployment_pending := false
	var exit_axis := Vector2.ZERO
	var exit_until := -INF
	var resurrection_pending := false
	var army_rank := 0
	var movement_clearance := FormationCover.BODY_CLEARANCE
	var rise_until := -INF
	var player_raised := false
	var victory_healed_at := -INF
	var skeleton: SkeletonInfantry
	var personal_target: WeakRef
	var personal_plan_at := 0.0
	var personal_goal := Vector2.INF
	var rear_blocked_since := -INF
	var rear_post := Vector2.INF
	var rear_post_target := -1
	var rear_post_retry := -INF
	var rear_failed_post := Vector2.INF
	var rear_failed_until := -INF
	var rear_no_route_since := -INF
	var support_failed_id := -1
	var support_failed_until := -INF
	var personal_move_bounds := Rect2()
	var personal_fallback := Vector2.INF
	var personal_fallback_until := -INF
	var squad_index := -1
	var cleric_heal_at := -10.0
	var heal_ready := 0.0
	var _heal_patient: WeakRef
	var heal_patient: CombatTarget:
		get:
			return _heal_patient.get_ref() as CombatTarget if _heal_patient != null else null
		set(value):
			_heal_patient = weakref(value) if value != null else null
	var heal_at := -1.0
	var _grave_target: WeakRef
	var grave_target: Soldier:
		get:
			return _grave_target.get_ref() as Soldier if _grave_target != null else null
		set(value):
			_grave_target = weakref(value) if value != null else null
	var priest_escape_ready := -INF
	var priest_recover_until := -INF
	var grave_ready := 0.0
	var grave_cast_at := INF
	var grave_plan_at := 0.0
	var grave_post := Vector2.ZERO
	var grave_approach_until := 0.0
	var heal_last_tick := 0.0
	var heal_reconnect_until := -1.0
	var heal_had_effect := false
	var heal_following := false
	var heal_approach_until := 0.0
	var heal_position := Vector2.ZERO
	var heal_plan_at := 0.0
	var ward_ready := 0.0
	var ward_status := WardPlanner.Status.READY
	var ward_points := PackedVector2Array()
	var ward_target: WeakRef
	var ward_target_origin := Vector2.ZERO
	var ward_cast_at := 0.0
	var ward_cast_origin := Vector2.ZERO
	var ward_deploy_at := 0.0
	var previous := Vector2.ZERO
	var slot := Vector2.ZERO
	var support := SupportStatus.new()
	var velocity := Vector2.ZERO
	var steering_group := 0
	var push := Vector2.ZERO
	var personal_space := 16.0
	var crowd_post_key := Vector3i.ZERO
	var crowd_post := Vector2.INF
	var crowd_post_until := -INF
	var attack_direction := Vector2.RIGHT
	var ranged_facing := Vector2.ZERO
	var shot_flash_until := 0.0
	var shot_ready_at := 0.0
	var group_fire_started := false
	var peeking := false
	var firing_point := Vector2.ZERO
	var firing_target: WeakRef
	var firing_blocked := false
	var travel := FormationCover.Travel.new()
	var mobile_warning: VolleyWarning
	var close_goal := Vector2.INF
	var close_review_at := -INF
	var close_action_blocked := false
	var hit_at := -10.0
	var hit_direction := Vector2.ZERO
	var shield_hit := false
	var guard_facing := Vector2.ZERO
	var danger := Vector2.ZERO
	var evade_point := Vector2.ZERO
	var close_hazard := Vector2.INF
	var close_escape_until := -INF
	var formation_index := 0
	var cover_slot := -1
	var stun_until := 0.0
	var blink_until := 0.0
	var responding := false
	var pursuit_assigned := false
	var pursuit_heading := Vector2.ZERO
	var response_fire_at := 0.0
	var aim_lock_until := -INF
	var lead_aim := Vector2.INF
	var lead_origin := Vector2.INF

class Squad:
	var team := 0
	var role := Role.SHIELD
	var center := Vector2.ZERO
	var home := Vector2.ZERO
	var defense_anchor := Vector2.INF
	var facing := Vector2.RIGHT
	var side := Vector2.UP
	var velocity := Vector2.ZERO
	var count := 0
	var soldiers: Array[Soldier] = []
	var knight: BattleKnight
	var shelter := Vector2.ZERO
	var target_index := -1
	var waypoint := Vector2.ZERO
	var fallback_point := Vector2.ZERO
	var fallback_until := 0.0
	var state := State.ADVANCE
	var volley_at := 0.0
	var rally_rank := -1
	var aiming_at := Vector2.ZERO
	var escort := -1
	var rear_depth := 92.0
	var danger := Vector2.ZERO
	var warning_until := -1.0
	var incoming_axis := Vector2.ZERO
	var last_origin := Vector2.ZERO
	var last_target := Vector2.ZERO
	var volley_spread := Vector2.ZERO
	var volley_warning: VolleyWarning
	var player_aim: SoldierFire.AimPlan
	var next_plan := 0.0
	var advance_scale := 1.0

class SurvivorSquad:
	var rank := 0
	var role: Role
	var entry: Vector2
	var health := PackedFloat32Array()
	var undead := false

var soul_defeated: Callable
var squads: Array[Squad] = []
var knights: Array[Squad] = []
var counts := Vector2i.ZERO
var allied_deployed := 0
var army_participation := 0
var rally_point := Vector2.ZERO
var rally_count := 0
var _rally_heading := Vector2.RIGHT
var _shield_squads := 0
var boss_body := -1
var boss_army_combat := false
var clock := 0.0
var preparation_time := 0.0
var xp := 0.0
var charge_damage := 0.0
var charge_direction := Vector2.ZERO
var charge_impacts := PackedVector4Array()
var melee_impacts := PackedVector4Array()
var melee_blocks := PackedByteArray()
var _reinforcements := Vector2i.ZERO
var _broken_line := [false, false]
var _stress := false
var _grid := {}
# Candidate feature: the normal arena decides whether the verified variant
# is enabled. Experimental native AI modes retain their original semantics.
var crowd_spacing := false
var _crowd_posts := {}

var skeleton_approaches := SkeletonInfantry.ApproachGrid.new()
var skeleton_exact_skips := false
var director = preload("res://battlefield/army/campaign_director.gd").new()
const LegionMotionBatch = preload("res://battlefield/army/legion_motion_batch.gd")
var campaign_fast_paths := false
var campaign_shared_roster := false
var _campaign_living: Array[Soldier] = []
var use_batched_legion_movement := true
var expanded_legion_movement := false
var distribute_plans := false
var _legion_motion := LegionMotionBatch.new()
var _collect_legion_motion := false
var clerics := ClericAi.new()
var rear_safety := RearSafety.new()
var use_native_steering := false
var use_campaign_native_motion := false
var campaign_native_steps := 0
var campaign_native_open_steps := 0
var campaign_native_stationary_skips := 0
var _campaign_native_open := false
var _motion_queries: RefCounted
var _motion_checked := false
var _campaign_motion_available := false
var _neighbor_points := PackedVector2Array()
var _grid_pool: Array[Array] = []
var _grid_pool_used := 0

var individual := IndividualCombat.new()
var native_world := preload("res://battlefield/army/battle_world_bridge.gd").new()
var native_skeletons := preload("res://battlefield/army/skeleton_runtime_bridge.gd").new()
var director_melee = preload("res://battlefield/army/campaign_melee_bridge.gd").new()
var _tick := 0
var victory_started := false
# Only set by the explicit live-portal post-clear reserve handoff.
var victory_portal_reserve:=false
var _victory_elapsed := 0.0
var _victory_heading := Vector2.RIGHT
var _victory_gather_columns := 0
var _victory_routes: Dictionary[Soldier, PackedVector2Array] = {}
const VICTORY_ROUTE_LIMIT := 4
const VICTORY_ROUTE_BUDGET_USEC := 1100
var _victory_waiting: Array[Soldier] = []
var _victory_slots := PackedVector2Array()
var _victory_posts := BattleSpells.LandingGrid.new()
var _victory_next_slot := 0
var _victory_search: FormationCover.RouteQuery
var rear_response := RearResponse.new()
var pursuit := PursuitDetachment.new()
var pursuit_enabled := false
var range_defense := RangeDefense.new()
var _rear_lure: Squad
var _rear_lure_scan := 0.0
var _player_velocity := Vector2.ZERO
var _body_owners: Array[Soldier] = []
var _body_teams := PackedByteArray()
var collision_positions := PackedVector2Array()
var collision_units := PackedVector4Array()
var collision_radii := PackedFloat32Array()
var collision_defensive_contributions := PackedInt32Array()
var collision_ids := PackedInt64Array()

var cover: FormationCover
var wards := WardPlanner.new()
var grave_priests := GravePriest.new()
var spells: BattleSpells
var player_target: CombatTarget
# Set only while the specialist native adapter is executing civilian intents.
var native_civilian_hit: Callable
var boss_target: FieldBoss
# The authored boss solver owns contact damage in the duel; ordinary maps use Engine 6.
var priest_escape_duel := false
var _previous_golem: CombatTarget
var golem_body := -1
var _map_b := false
var _local_allies := true

var field := FIELD
var _opening := false
var _prologue := false
var resurrection_sealed := false
const ResurrectionQueue = preload("res://battlefield/army/resurrection_queue.gd")
var resurrection_queue := ResurrectionQueue.new()
var _rising: Array[Soldier] = []
var _ai_targets: Array[Array] = [[], []]
var _ai_targets_valid := false
var performance: RefCounted

func setup(stress: bool, system: BarrierSystem = null, battle_spells: BattleSpells = null, map_b := false, local_allies := true, opening := false) -> void:
	spells = battle_spells
	_map_b = map_b and not stress
	_local_allies = local_allies
	_stress = stress
	_opening = opening and not stress and not map_b
	field = BattleStage.MAP_A_FIELD if _opening else FIELD
	if not stress:
		cover = FormationCover.new(system if system != null else BarrierSystem.new(), false, _map_b, _opening)
	if _opening:
		if _local_allies:
			_add_squad(0, Role.SKELETON, BattleStage.MAP_A_ALLY_START, Vector2.ZERO, BattleStage.MAP_A_STARTING_SKELETONS)
		var enemy_start := BattleStage.MAP_A_ENEMY_START
		_add_squad(1, Role.SHIELD, enemy_start, Vector2.ZERO, 2)
		_add_squad(1, Role.RANGED, enemy_start + Vector2(120, 0), Vector2.ZERO, 2)
		_add_squad(1, Role.MAGE, enemy_start + Vector2(210, -70), Vector2.ZERO, 1)
		_add_squad(1, Role.CLERIC, enemy_start + Vector2(210, 70), Vector2.ZERO, 1)
		_add_squad(1, Role.KNIGHT, enemy_start + Vector2(-70, 230), Vector2.ZERO, 1)
		for squad in squads:
			_pair(squad)
		return
	for team in 2:
		if team == 0 and not _local_allies:
			continue
		var direction := 1.0 if team == 0 else -1.0
		var origin := 1200.0 if team == 0 else 2000.0
		if _map_b:
			origin = 1280.0 if team == 0 else 1840.0
		if stress:
			for index in 25:
				var lane := index % 5
				var depth := floori(index / 5.0)
				var role: int = [Role.SHIELD, Role.RANGED, Role.RANGED, Role.RANGED, Role.RANGED][depth]
				_add_squad(team, role, Vector2(origin - direction * depth * 112, 650 + lane * 172), Vector2.ZERO)
		else:
			var line_size := 5 if team == 0 else 10
			_add_squad(team, Role.SHIELD, Vector2(origin, UPPER_FORMATION_Y), Vector2.ZERO, line_size)
			_add_squad(team, Role.SHIELD, Vector2(origin, LOWER_FORMATION_Y), Vector2.ZERO, line_size)
			_add_squad(team, Role.RANGED, Vector2(origin - direction * 90, UPPER_FORMATION_Y), Vector2.ZERO, line_size)
			_add_squad(team, Role.RANGED, Vector2(origin - direction * 90, LOWER_FORMATION_Y), Vector2.ZERO, line_size)
			_add_squad(team, Role.RANGED, Vector2(origin - direction * 165, UPPER_FORMATION_Y), Vector2.ZERO, 2 if team == 0 else 3)
			_add_squad(team, Role.MAGE, Vector2(origin - direction * 165, LOWER_FORMATION_Y), Vector2.ZERO, 2 if team == 0 else 4)
			var reserve_size := 3 if team == 0 else 10
			_add_squad(team, Role.RANGED, Vector2(origin - direction * 218, LOWER_FORMATION_Y), Vector2.ZERO, reserve_size)
	if not stress:
		if _local_allies:
			_add_squad(0, Role.CLERIC, Vector2(1000, UPPER_FORMATION_Y), Vector2.ZERO, 3)
		_add_squad(1, Role.CLERIC, Vector2(2200, UPPER_FORMATION_Y), Vector2.ZERO, 3)
		if _local_allies:
			_add_squad(0, Role.KNIGHT, Vector2(1150, 720), Vector2.ZERO, 1)
		_add_squad(1, Role.KNIGHT, Vector2(1960, 1480) if _map_b else Vector2(2050, 1280), Vector2.ZERO, 1)
		for squad in squads:
			_pair(squad)
			for soldier in squad.soldiers:
				if squad.escort >= 0:
					soldier.position = squad.center + _slot_offset(squad, soldier) if squad.role == Role.CLERIC else _rear_slot(squad, soldier)
					soldier.previous = soldier.position

# Role order follows Role. Transfer records use the unconverted HP scale.
const BASE_HP := [14.0, 9.0, 8.0, 8.0, BattleKnight.MAX_HP, 0.0, SkeletonInfantry.MAX_HP, GiantSkeleton.MAX_HEALTH, CIVILIAN_HEALTH, 0.0, 12.0]
const UNDEAD_HP := [7.0, 4.0, 4.0, 4.0, 48.0, 0.0, 1.0, 40.0, 1.0, 0.0, 6.0]

static func role_health(role: Role, rank := 0) -> float:
	var hp: float = BASE_HP[role]
	match role:
		Role.WARRIOR: return hp + rank
		Role.GIANT_SKELETON: return hp + rank * ArmyFormation.UPGRADE_STEP[ArmyFormation.GIANT]
		Role.SHIELD: return hp + rank * ArmyFormation.UPGRADE_STEP[ArmyFormation.SHIELD]
	return hp

static func unit_max_health(role: Role, team: int, undead: bool, rank := 0) -> float:
	if role == Role.SKELETON and not undead:
		return role_health(Role.WARRIOR,rank)
	if team != 0 or not undead:
		return role_health(role,rank)
	var growth := role_health(role,rank) - role_health(role)
	return UNDEAD_HP[role] + roundf(growth * 0.5)

# Match Core::attack_power. Only rank increments retain the old half-step
# thresholds. Changes to human base damage do not rebalance recruited units.
static func unit_base_power(power: float, team: int, undead: bool, role: Role, rank := 0) -> float:
	if team != 0 or not undead or power <= 0.0:
		return power
	match role:
		Role.WARRIOR: return 2.0 + floorf((rank+1)*0.5)
		Role.SKELETON: return 1.0 + floorf(rank*0.5)
		Role.RANGED: return 1.0 + floorf(maxi(0,rank-1)*0.5)
		Role.MAGE: return 1.0 + floorf(rank*0.5)
		Role.GIANT_SKELETON: return maxf(1.0,2.0 + floorf((power-GiantSkeleton.SWEEP_DAMAGE)*0.5))
		Role.KNIGHT: return 3.0 if power == BattleKnight.WHIRL_POWER else 5.0
	return power

func _add_squad(team: int, role: Role, center: Vector2, waypoint: Vector2, size: int = 10, undead := false) -> void:
	# Preserve numeric role IDs; the retired slot cannot create a unit.
	if role == Role.RETIRED_SLOT_5:
		return
	var squad := Squad.new()
	squad.team = team
	squad.role = role
	if role == Role.KNIGHT:
		squad.knight = BattleKnight.new()
		knights.append(squad)
	squad.center = center
	squad.home = center
	squad.facing = Vector2.RIGHT if team == 0 else Vector2.LEFT
	squad.side = squad.facing.orthogonal()
	squad.waypoint = waypoint
	for index in size:
		var soldier := Soldier.new()
		soldier.team = team
		if team == 1:
			soldier.soul_defeated = soul_defeated
		soldier.field_role = role
		soldier.personal_space = PERSONAL_SPACE[role]
		soldier.undead = undead or role == Role.GIANT_SKELETON or (role == Role.SKELETON and team == 0)
		soldier.personal_plan_at = clock + ((squads.size() * 7 + index) % 13) * 0.015
		soldier.squad_index = squads.size()
		soldier.formation_index = index
		soldier.steering_group = (squads.size() * 10 + index) % STEERING_GROUPS
		var width := 37.0 if _stress else 41.0
		var row_depth := 36.0 if _stress else 40.0
		soldier.slot = Vector2(-float(floori(index / 5.0)) * row_depth, (index % 5 - (mini(size, 5) - 1) * 0.5) * width)
		if role == Role.GIANT_SKELETON:
			soldier.slot *= 1.9
		if not _stress and role == Role.SHIELD:
			soldier.slot = Vector2(0, (index - (size - 1) * 0.5) * SHIELD_SLOT_SPACING)
			soldier.guard_facing = squad.facing
		if role == Role.CLERIC and size > 1:
			var slots := [Vector2(19, 0), Vector2(-17, 24), Vector2(-17, -24)]
			soldier.slot = slots[index]
		soldier.position = center + _slot_offset(squad, soldier)
		soldier.previous = soldier.position
		soldier.hit_radius = INFANTRY_HIT_RADIUS
		if role == Role.SHIELD:
			soldier.hit_radius = SHIELD_HIT_RADIUS
		elif role == Role.KNIGHT:
			soldier.hit_radius = BattleKnight.HIT_RADIUS
		elif role == Role.GIANT_SKELETON:
			soldier.hit_radius = GiantSkeleton.HIT_RADIUS
			soldier.movement_clearance = GiantSkeleton.MOVEMENT_CLEARANCE
		if is_skeleton_melee(role):
			soldier.skeleton = _new_skeleton_brain(role)
			if role == Role.WARRIOR or (role == Role.SKELETON and not soldier.undead):
				soldier.skeleton.speed = 180.0
				soldier.skeleton.windup_time = 0.30
				soldier.skeleton.attack_interval = 1.0
			soldier.skeleton.facing = squad.facing
			soldier.skeleton.mark_native_dirty()
		soldier.max_hp = unit_max_health(role,team,soldier.undead,soldier.army_rank)
		soldier.hp = soldier.max_hp
		squad.soldiers.append(soldier)
		if squad.knight != null:
			rear_safety.register(squad.knight.emit_close_pressure.bind(soldier))
		if soldier.skeleton != null:
			rear_safety.register(SkeletonInfantry.emit_close_pressure.bind(soldier))
	squad.next_plan = clock + (squads.size() % 5) * 0.035
	squad.count = size
	squads.append(squad)
	counts[team] += squad.count
	if team == 0:
		allied_deployed += size

static func is_skeleton_melee(role: Role) -> bool:
	return role in [Role.SKELETON, Role.GIANT_SKELETON, Role.WARRIOR]

static func _new_skeleton_brain(role: Role) -> SkeletonInfantry:
	return GiantSkeleton.new() if role == Role.GIANT_SKELETON else SkeletonInfantry.new()

func setup_prologue(bounds: Rect2, system: BarrierSystem, battle_spells: BattleSpells) -> void:
	field = bounds
	spells = battle_spells
	_opening = true
	_prologue = true
	_local_allies = false
	cover = FormationCover.new(system, false, false, false, true)

func setup_gate_room(bounds: Rect2, system: BarrierSystem, battle_spells: BattleSpells) -> void:
	setup_prologue(bounds, system, battle_spells)
	_prologue = false
	individual.active = true

func spawn_traveler(point: Vector2) -> Soldier:
	_add_squad(1, Role.TRAVELER, point, Vector2.ZERO, 1)
	return squads[-1].soldiers[0]

# One common victory-only rate for every eligible corpse, including future
# recruitable roles. Eligibility and role conversion are separate policies.
const RECRUIT_CHANCE := 40

# -1 selects the common base rate; future effects can override it.
static func recruitment_percent(override_percent := -1) -> int:
	return clampi(RECRUIT_CHANCE if override_percent < 0 else override_percent,0,100)

# One independent Bernoulli trial per eligible corpse. Only the explicit
# first-role guarantee can add a success after the trials.
static func recruitment_rolls(count: int, percent: int, first_role: bool, random: RandomNumberGenerator) -> PackedInt32Array:
	var selected := PackedInt32Array()
	for i in count:
		if percent >= 100 or (percent > 0 and random.randi_range(0,99) < percent):
			selected.append(i)
	if first_role and count > 0 and selected.is_empty():
		selected.append(random.randi_range(0,count-1))
	return selected

func victory_recruitment_plan(stage_seed: int, acquired: Dictionary, guaranteed: bool, override_percent := -1) -> Dictionary:
	var groups: Dictionary = {}
	# Authored/previously carried allies also count as acquired. A role
	# already owned by the player is not a first discovery.
	var known := acquired.duplicate()
	for squad in squads:
		if squad.team == 0 and squad.soldiers.size() > 0:
			known[squad.role] = true
	for squad in squads:
		if squad.team != 1:
			continue
		for soldier in squad.soldiers:
			if soldier.hp > 0.0 or not soldier.recruitable_after_defeat or soldier.recruitment_claimed:
				continue
			var role := recruited_role(soldier.field_role)
			if not groups.has(role):
				groups[role] = []
			groups[role].append(soldier)
	var roles := groups.keys()
	roles.sort()
	var chosen: Dictionary = {}
	var counts_by_role: Dictionary = {}
	var eligible: Array[Soldier] = []
	var percent := 100 if guaranteed else recruitment_percent(override_percent)
	for role in roles:
		var group: Array = groups[role]
		eligible.append_array(group)
		var random := RandomNumberGenerator.new()
		random.seed = hash([stage_seed, int(role)])
		var successes := recruitment_rolls(group.size(),percent,not known.has(role),random)
		for i in successes:
			chosen[group[i]] = true
		if not successes.is_empty():
			counts_by_role[role] = successes.size()
	return {"selected": chosen, "eligible": eligible, "roles": counts_by_role}

func raise_fallen_enemies(player: Vector2, limits := PackedInt32Array(), selected: Variant = null) -> PackedVector2Array:
	var remaining := limits.duplicate()
	var occupied := blink_obstacles()
	occupied.append(Vector3(player.x, player.y, CombatTarget.DEFAULT_HIT_RADIUS))
	var grid := BattleSpells.LandingGrid.new(occupied)
	var arrivals: Dictionary[Role, PackedVector2Array] = {}
	var positions := PackedVector2Array()
	for squad in squads:
		if squad.team != 1:
			continue
		for soldier in squad.soldiers:
			if soldier.hp > 0.0 or not soldier.recruitable_after_defeat or soldier.recruitment_claimed:
				continue
			if selected != null and not selected.has(soldier):
				continue
			var role := recruited_role(soldier.field_role)
			if not remaining.is_empty():
				var index: int = ArmyFormation.BATTLE_ROLES.find(role)
				if role == Role.CLERIC:
					index = ArmyFormation.MAGE
				elif index < 0:
					index = ArmyFormation.WEAK
				if remaining[index] <= 0:
					continue
				remaining[index] -= 1
				role = int(ArmyFormation.BATTLE_ROLES[index]) as Role
			var landing := BattleSpells.nearby_landing_grid(soldier.position, grid, field, cover, soldier.hit_radius)
			if not landing.is_finite():
				landing = BattleSpells.nearby_landing_grid(field.get_center(), grid, field, cover, soldier.hit_radius)
			if not landing.is_finite():
				landing = cover.outside_ruins(_within_field(soldier.position), soldier.position, soldier.movement_clearance)
			soldier.recruitment_claimed = true
			var group := arrivals.get(role, PackedVector2Array()) as PackedVector2Array
			group.append(landing)
			arrivals[role] = group
			positions.append(landing)
			grid.add(landing, soldier.hit_radius)
	for role in arrivals:
		var group := arrivals[role]
		# Knights own their AI per squad, and cleric formations have three slots.
		var squad_size := 1 if role == Role.KNIGHT else (3 if role == Role.CLERIC else group.size())
		for first in range(0, group.size(), squad_size):
			_raise_role_party(role, group.slice(first, first + squad_size))
	return positions

static func recruited_role(role: Role) -> Role:
	assert(RECRUITED_ROLES.has(role), "A new battlefield role needs a recruitment mapping.")
	return RECRUITED_ROLES.get(role, role) as Role

func _raise_role_party(role: Role, landings: PackedVector2Array) -> void:
	_add_squad(0, role, landings[0], Vector2.ZERO, landings.size(), true)
	var squad := squads[-1]
	counts.x -= squad.count
	squad.count = 0
	for index in landings.size():
		_raise_soldier(squad.soldiers[index], landings[index])

func legion_counts() -> PackedInt32Array:
	var result := PackedInt32Array([0,0,0,0,0])
	for squad in squads:
		var role := ArmyFormation.BATTLE_ROLES.find(squad.role)
		if squad.team == 0 and role >= 0:
			for unit in squad.soldiers:
				if unit.undead and unit.hp > 0.0:
					result[role] += 1
	return result

func legion_total_counts() -> PackedInt32Array:
	var result := PackedInt32Array([0,0,0,0,0])
	for squad in squads:
		if squad.team != 0:
			continue
		var role := ArmyFormation.BATTLE_ROLES.find(squad.role)
		if role < 0:
			continue
		for soldier in squad.soldiers:
			if soldier.undead and (soldier.hp > 0.0 or is_finite(soldier.last_damage_at)):
				result[role] += 1
	return result

func send_survivors(destination_entry: Vector2, source_anchor := Vector2.INF, direction := Vector2.RIGHT) -> Array[SurvivorSquad]:
	resurrection_sealed = true
	var roster: Array[SurvivorSquad] = []
	for squad in squads:
		if squad.team != 0 or squad.count == 0:
			continue
		var group := SurvivorSquad.new()
		group.role = squad.role
		group.undead = squad.soldiers[0].undead
		group.rank = squad.soldiers[0].army_rank
		var lead := 280.0 + squad.home.x - BattleStage.MAP_A_ALLY_START.x if _opening else clampf(squad.home.x - 780.0, 170.0, 470.0)
		var lane_offset := squad.home.y - field.get_center().y
		var offset := direction * lead + BattleStage.lane_axis(direction) * lane_offset
		group.entry = destination_entry + (squad.home - source_anchor if source_anchor.is_finite() else offset)
		for soldier in squad.soldiers:
			if soldier.hp > 0.0 and (soldier.active or soldier.deployment_pending or _rising.has(soldier)):
				# Store health in unscaled role-health units (including rank).
				# F10-created rosters use the same representation.
				group.health.append(role_health(group.role,group.rank) * clampf(soldier.hp / maxf(0.01,soldier.max_hp),0.0,1.0))
				soldier.hp = 0.0
				soldier.active = false
		if not group.health.is_empty():
			roster.append(group)
		squad.count = 0
	counts.x = 0
	_rising.clear()
	_victory_routes.clear()
	_clear_victory_route_queue()
	return roster

func deploy_survivors(roster: Array[SurvivorSquad], ranks := PackedInt32Array()) -> void:
	var first := squads.size()
	for group in roster:
		_add_squad(0, group.role, group.entry, Vector2.ZERO, group.health.size(), group.undead)
		var squad := squads[-1]
		var role := ArmyFormation.BATTLE_ROLES.find(group.role)
		var rank := ranks[role] if group.undead and role >= 0 and role < ranks.size() else group.rank
		var original_hp := role_health(group.role, group.rank)
		for index in group.health.size():
			var soldier := squad.soldiers[index]
			soldier.army_rank = rank
			soldier.max_hp = unit_max_health(group.role,soldier.team,soldier.undead,rank)
			# PackedFloat32Array can round a full-health value
			# slightly below the original. Keep full units exactly full.
			var health_ratio := 1.0 if is_equal_approx(group.health[index],original_hp) else clampf(group.health[index] / original_hp,0.0,1.0)
			soldier.hp = soldier.max_hp * health_ratio
	for index in range(first, squads.size()):
		_pair(squads[index])

func apply_army_ranks(ranks: PackedInt32Array) -> void:
	for squad in squads:
		var role := ArmyFormation.BATTLE_ROLES.find(squad.role)
		if squad.team != 0 or role < 0 or role >= ranks.size():
			continue
		for soldier in squad.soldiers:
			if soldier.undead and soldier.army_rank != ranks[role]:
				var health_ratio := soldier.hp / soldier.max_hp
				soldier.army_rank = ranks[role]
				soldier.max_hp = unit_max_health(squad.role,soldier.team,soldier.undead,soldier.army_rank)
				soldier.hp = soldier.max_hp * health_ratio

func preparation_slot(player: Vector2, index: int) -> Vector2:
	var columns := 3 if counts.x <= 6 else 5
	var rows := maxi(1, ceili(float(counts.x) / columns))
	var row := floori(float(index) / columns)
	var in_row := mini(columns, maxi(1, counts.x - row * columns))
	var lane := (index % columns - (in_row - 1) * 0.5) * 38.0
	var facing := 1.0 if player.x < field.get_center().x else -1.0
	var span := minf((rows - 1) * 40.0, maxf(0.0, field.size.x - 60.0))
	var anchor_x := clampf(player.x - facing * 64.0, field.position.x + 30.0 + (span if facing > 0.0 else 0.0), field.end.x - 30.0 - (span if facing < 0.0 else 0.0))
	var anchor_y := clampf(player.y, field.position.y + 105.0, field.end.y - 105.0)
	return _within_field(Vector2(anchor_x - facing * row * 40.0, anchor_y + lane))

func place_preparation_allies(player: Vector2) -> void:
	var index := 0
	for order in squads:
		if order.team != 0:
			continue
		for unit in order.soldiers:
			if unit.hp <= 0.0:
				continue
			var goal := preparation_slot(player, index)
			unit.position = cover.outside_ruins(goal, unit.position, unit.movement_clearance + 2.0)
			unit.previous = unit.position
			unit.velocity = Vector2.ZERO
			index += 1
		if order.count > 0:
			order.center = _live_center(order)

func combat_elapsed() -> float:
	return maxf(0.0, clock - preparation_time)

# The world clock still runs for animation, cooldowns and resurrection.
# No target acquisition, ranged windups, attacks or reinforcements run here.
func advance_preparation(delta: float, player: Vector2, player_body: CombatTarget, follow_allies: bool) -> void:
	clock += delta
	preparation_time += delta
	_finish_resurrections()
	player_target = player_body
	player_target.position = player
	charge_damage = 0.0
	charge_impacts.clear()
	melee_impacts.clear()
	melee_blocks.clear()
	var index := 0
	for order in squads:
		for unit in order.soldiers:
			if unit.hp <= 0.0 or not unit.active:
				continue
			unit.previous = unit.position
			if order.team != 0:
				unit.velocity = Vector2.ZERO
				continue
			if not follow_allies:
				continue
			var goal := preparation_slot(player, index)
			goal = cover.outside_ruins(goal, unit.position, unit.movement_clearance + 2.0)
			_steer_soldier(unit, goal, 150.0, delta)
			if unit.skeleton != null and unit.velocity.length_squared() > 4.0:
				unit.skeleton.facing = unit.velocity.normalized()
				unit.skeleton.mark_native_dirty()
			index += 1
		if order.count > 0:
			order.center = _live_center(order)

func advance(delta: float, bullets: BulletField, player: Vector2, boss: FieldBoss = null, player_hp := CombatTarget.PLAYER_STARTING_HP, player_velocity := Vector2.ZERO, player_body: CombatTarget = null) -> void:
	_advance_army_frame(delta, bullets, player, boss, player_hp, player_velocity, player_body, true)

# Transitional campaign phases still need the shared per-role motion, support,
# boss contact and resurrection semantics. They do not need the old experimental
# combat engines. Do not silently discard an explicitly selected diagnostic.
func can_advance_campaign_transition() -> bool:
	return not _stress and not director.enabled and not director_melee.enabled \
		and not native_world.enabled and not native_world.motion_enabled and not native_skeletons.enabled \
		and not individual.use_native_army and not individual.use_squad_melee and not individual.use_squad_motion \
		and not wards.enabled

func advance_campaign_transition(delta: float, bullets: BulletField, player: Vector2, boss: FieldBoss, player_hp: float, player_velocity: Vector2, player_body: CombatTarget) -> void:
	assert(can_advance_campaign_transition())
	_advance_army_frame(delta, bullets, player, boss, player_hp, player_velocity, player_body, false)

func _advance_army_frame(delta: float, bullets: BulletField, player: Vector2, boss: FieldBoss, player_hp: float, player_velocity: Vector2, player_body: CombatTarget, legacy_extensions: bool) -> void:
	var share_roster := campaign_shared_roster and not _stress and not individual.use_native_army
	var phase_started: int = performance.stamp() if performance != null else 0
	var deep: bool = performance != null and performance.enabled and performance.deep_ai
	if deep:
		performance.begin_ai_tick(phase_started)
	clock += delta
	_campaign_native_open = use_campaign_native_motion and cover!=null and cover.ruins.is_empty() and cover.solid_footprints.is_empty()
	if cover != null:
		cover.begin_shot_queries(clock)
	_finish_resurrections()
	_player_velocity = player_velocity
	player_target = player_body
	boss_target = boss
	if player_target != null:
		player_target.position = player
	var summoned := spells.golem_target if spells != null else null
	if summoned != _previous_golem:
		clerics.release_patient(self, _previous_golem)
		_previous_golem = summoned
	_advance_golem(delta, boss)
	charge_damage = 0.0
	charge_impacts.clear()
	melee_impacts.clear()
	melee_blocks.clear()
	if not _stress:
		_update_reinforcements()
		if pursuit_enabled and player_hp > 0.0:
			pursuit.sync_individual(self)
		elif not pursuit.members.is_empty():
			pursuit.clear()
		if not share_roster:
			individual.prepare(self, player, player_hp)
	if performance != null:
		performance.record("ai_prepare",phase_started)
		phase_started = performance.stamp()
	_rebuild_grid(campaign_fast_paths and not _stress,share_roster)
	if share_roster:
		individual.prepare(self,player,player_hp,_campaign_living)
	if not _stress:
		if not campaign_fast_paths:
			_ai_targets[0] = living_targets(0)
			_ai_targets[1] = living_targets(1)
		_ai_targets_valid = true
	if performance != null:
		performance.record("ai_grid_and_targets",phase_started)
		phase_started = performance.stamp()
	if not _stress:
		_refresh_rear_pressure()
	if rally_count > 0:
		rally_point = player
		var threat := boss.position if boss != null and boss.active else nearest_threat(player)
		var heading := player.direction_to(threat)
		if heading != Vector2.ZERO:
			_rally_heading = Vector2.from_angle(lerp_angle(_rally_heading.angle(), heading.angle(), minf(1.0, 3.5 * delta)))
	if performance != null:
		performance.record("ai_rear_and_rally",phase_started)
	if legacy_extensions and director.enabled:
		var director_started: int = performance.stamp() if performance!=null else 0
		director.prepare(self,bullets)
		if performance!=null:
			performance.record("ai_central_director",director_started)
	if legacy_extensions and director.enabled and director.execution_enabled:
		var execution_started: int=performance.stamp() if performance!=null else 0
		director.begin_execution(self)
		if performance!=null:
			performance.record("ai_director_spacing",execution_started)
	if legacy_extensions and director_melee.enabled:
		var melee_started: int=performance.stamp() if performance!=null else 0
		director_melee.advance(self,delta)
		if performance!=null:
			performance.record("ai_director_native_melee",melee_started)
	var target_group := _tick % TARGET_GROUPS
	if legacy_extensions:
		native_skeletons.begin_tick()
	var profile_roles: Array = Role.keys() if performance != null and performance.enabled and performance.detailed else []
	var phase_team := -1
	var group_team := -1
	if individual.use_group_ai and not director.enabled:
		individual.begin_group_phase(-1)
	for index in squads.size():
		var order := squads[index]
		if order.count <= 0:
			continue
		if individual.use_group_ai and not director.enabled and group_team!=order.team:
			group_team=order.team
			individual.begin_group_phase(group_team)
		if legacy_extensions and native_world.enabled and not _stress and phase_team != order.team:
			phase_team = order.team
			var native_started: int = performance.stamp() if performance != null else 0
			native_world.begin_block(self,index)
			if performance != null:
				performance.record("ai_native_world_phase",native_started)
		if deep:
			var role_name := ("ally_" if order.team==0 else "enemy_")+str(Role.keys()[order.role]).to_lower()
			var alive := 0
			for member in order.soldiers:
				if member.active and member.hp>0.0 and not member.deployment_pending:
					alive+=1
			performance.set_ai_role(role_name,alive)
		var squad_started: int = performance.stamp() if performance != null else 0
		if order.knight != null:
			if not order.soldiers[0].active or order.soldiers[0].deployment_pending:
				continue
			order.knight.advance(self, order, delta, boss, bullets)
			if individual.use_target_grid or individual.use_native_army:
				individual.sync_moved(order.soldiers[0])
			if performance != null:
				performance.record("ai_role_knight",squad_started)
			continue
		if _prologue or order.role == Role.TRAVELER:
			continue
		if legacy_extensions and _stress:
			if index % TARGET_GROUPS == target_group:
				_update_target(order)
			_move_squad(order, delta, bullets, player, boss)
			for soldier in order.soldiers:
				_move_soldier(order, soldier, delta, boss)
			continue
		_collect_legion_motion = not director.enabled and not crowd_spacing and use_batched_legion_movement and (order.role == Role.SKELETON or (expanded_legion_movement and order.role == Role.GIANT_SKELETON)) \
			and order.count >= LegionMotionBatch.MIN_SQUAD_SIZE and (expanded_legion_movement or not cover.solid_footprints.is_empty())
		if _collect_legion_motion:
			_legion_motion.begin(order)
		if legacy_extensions and individual.use_squad_melee:
			individual.prepare_squad_melee(self,order)
		var native_squad_motion := (legacy_extensions and individual.use_squad_motion) or (_campaign_native_open and not crowd_spacing and not _collect_legion_motion and order.soldiers.size()>=12 and (order.role==Role.SKELETON or order.role==Role.GIANT_SKELETON))
		if native_squad_motion:
			individual.prepare_squad_motion(self,order)
		if not legacy_extensions or (not native_skeletons.advance_squad(self,order,delta) and (not native_world.motion_enabled or not native_world.advance_squad(self,order,delta))):
			for soldier in order.soldiers:
				if soldier.deployment_pending or (legacy_extensions and director_melee.enabled and order.role==Role.SKELETON and director_melee.handled.has(soldier)):
					continue
				if soldier.skeleton != null:
					soldier.skeleton.advance(self, soldier, delta)
					if native_squad_motion:
						individual.sync_squad_motion(soldier)
				else:
					individual.advance(self, order, soldier, delta, bullets)
		if native_squad_motion:
			individual.finish_squad_motion()
		if _collect_legion_motion:
			var movement_started: int = performance.stamp() if performance != null else 0
			_legion_motion.finish(self, delta)
			if performance != null:
				performance.record("ai_native_movement",movement_started)
			_collect_legion_motion = false
		if not director.collecting:
			order.center = _live_center(order)
		if not profile_roles.is_empty():
			performance.record("ai_role_"+str(profile_roles[order.role]).to_lower(),squad_started)
	if legacy_extensions and director.enabled and director.execution_enabled:
		var execution_started: int=performance.stamp() if performance!=null else 0
		director.finish_execution(self,delta,bullets)
		if performance!=null:
			performance.record("ai_director_execution",execution_started)
	if individual.use_group_ai and not director.enabled:
		individual.begin_group_phase(-1)
	if legacy_extensions:
		native_skeletons.end_tick()
	if legacy_extensions and native_world.enabled:
		native_world.end_tick()
	if legacy_extensions and individual.use_squad_melee:
		individual.finish_squad_melee()
	if legacy_extensions and individual.use_squad_motion:
		individual.finish_squad_motion()
	if deep:
		performance.set_ai_role("shared",0)
	if legacy_extensions and not _stress and wards.enabled:
		phase_started = performance.stamp() if performance != null else 0
		if boss != null:
			for warning in boss.projectile_warnings:
				wards.watch(warning)
		wards.advance(self, player, player_target.hp if player_target != null else player_hp)
		if performance != null:
			performance.record("ai_wards",phase_started)
	if cover != null:
		cover.end_shot_queries()
	_ai_targets_valid = false
	if deep:
		performance.end_ai_tick()
	_tick += 1

func melee_targets(team: int) -> Array[CombatTarget]:
	if not _ai_targets_valid:
		return living_targets(team)
	var result: Array[CombatTarget] = _ai_targets[team]
	return result

# Grid entries are at their tick-start positions. The extra margin also covers
# the largest normal body and another knight's movement during this tick.
func knight_segment_targets(team: int, from: Vector2, to: Vector2, radius: float, boss: FieldBoss = null) -> Array[CombatTarget]:
	var result: Array[CombatTarget] = []
	if not _ai_targets_valid:
		result = living_targets(1-team,false)
	else:
		var margin := Vector2.ONE*(radius+GRID_SIZE+GiantSkeleton.HIT_RADIUS)
		var low := _cell(from.min(to)-margin)
		var high := _cell(from.max(to)+margin)
		for y in range(low.y,high.y+1):
			for x in range(low.x,high.x+1):
				for soldier: Soldier in _grid.get(Vector2i(x,y),[]):
					if soldier.can_be_targeted_by(team) and not soldier.deployment_pending:
						result.append(soldier)
		if team==1:
			if player_target != null and player_target.can_be_targeted_by(team):
				result.append(player_target)
			if spells != null and spells.hp>0.0 and spells.golem_target.can_be_targeted_by(team):
				result.append(spells.golem_target)
	if boss != null and boss.can_be_targeted_by(team):
		result.append(boss)
	return result

func living_targets(team: int, include_boss := true) -> Array[CombatTarget]:
	var targets: Array[CombatTarget] = []
	for squad in squads:
		if squad.team != team or squad.count == 0:
			continue
		for soldier in squad.soldiers:
			if soldier.active and soldier.hp > 0.0:
				targets.append(soldier)
	if team == 0:
		if player_target != null and player_target.active and player_target.hp > 0.0:
			targets.append(player_target)
		if spells != null and spells.hp > 0.0:
			targets.append(spells.golem_target)
	if include_boss and boss_target != null and boss_target.team == team and boss_target.active and boss_target.hp > 0.0:
		targets.append(boss_target)
	return targets

func release_player() -> void:
	if player_target == null:
		return
	clerics.release_patient(self, player_target)
	for squad in knights:
		if squad.knight.target == player_target:
			squad.knight.interrupt()
			squad.knight.target = null
			squad.knight.next_plan = clock
	player_target = null

func _update_rear_lure() -> void:
	if _map_b or spells == null or spells.hp <= 0.0:
		_rear_lure = null
		_rear_lure_scan = 0.0
		return
	if clock < _rear_lure_scan:
		return
	_rear_lure_scan = clock + RearResponse.RESPONSE_SCAN_INTERVAL
	if _rear_lure != null and _rear_lure.count > 0 and _can_lure_squad(_rear_lure):
		return
	_rear_lure = null
	var nearest := INF
	for squad in squads:
		if squad.team != 1 or squad.count == 0:
			continue
		var distance := squad.center.distance_squared_to(spells.point)
		if distance < nearest and _can_lure_squad(squad):
			_rear_lure = squad
			nearest = distance

func _can_lure_squad(squad: Squad) -> bool:
	return (squad.role == Role.RANGED or squad.role == Role.MAGE) and spells.taunts(squad.center)

func _update_reinforcements() -> void:
	if _opening:
		return
	if combat_elapsed() >= (15.0 if _map_b else 23.0) and _reinforcements.y == 0:
		_reinforcements.y = 1
		_add_squad(1, Role.RANGED, Vector2(2050, 550) if _map_b else Vector2(3000, 570), Vector2(1210, 550) if _map_b else Vector2(1860, 570))
	if _local_allies and combat_elapsed() >= 31.0 and _reinforcements.x == 0:
		_reinforcements.x = 1
		_add_squad(0, Role.SHIELD, Vector2(180, 1430), Vector2(1350, 1430), 5)

func finish_battle(heading := Vector2.RIGHT, gather_columns := 0) -> void:
	invalidate_player_aim()
	grave_priests.clear()
	pursuit.clear()
	range_defense.clear()
	_victory_elapsed = 0.0
	_victory_routes.clear()
	_clear_victory_route_queue()
	victory_started = true
	_victory_heading = heading.normalized() if heading != Vector2.ZERO else Vector2.RIGHT
	_victory_gather_columns = gather_columns
	charge_impacts.clear()
	melee_impacts.clear()
	melee_blocks.clear()
	for squad in squads:
		squad.volley_warning = null
		if squad.team != 0:
			continue
		squad.state = State.ADVANCE
		if squad.knight != null:
			squad.knight.interrupt()
		for soldier in squad.soldiers:
			SoldierFire.cancel_mobile(soldier)
			soldier.previous = soldier.position
			if soldier.hp > 0.0:
				if soldier.skeleton != null:
					soldier.skeleton.interrupt_attack()
				if squad.role == Role.CLERIC:
					clerics.clear_treatment(self, soldier)
				elif squad.role == Role.MAGE:
					wards.cancel(soldier)

func advance_victory(delta: float) -> void:
	clock += delta
	_finish_resurrections()
	if not victory_started or delta <= 0.0:
		return
	# Victory soldiers use the same spatial queries as live combat; reuse
	# the filtered standalone-wall snapshot for the entire gathering tick.
	var owns_scope := cover != null and cover.begin_navigation_queries()
	_advance_victory_motion(delta)
	if owns_scope:
		cover.end_navigation_queries()

func _advance_victory_motion(delta: float) -> void:
	var remaining := delta
	if _victory_elapsed < VICTORY_BRAKE_TIME:
		var brake_left := VICTORY_BRAKE_TIME - _victory_elapsed
		var brake_delta := minf(remaining, brake_left)
		var damping := 1.0 - brake_delta / brake_left
		_victory_elapsed += brake_delta
		remaining -= brake_delta
		for squad in squads:
			if squad.team != 0:
				continue
			for soldier in squad.soldiers:
				if soldier.hp > 0.0 and soldier.active:
					soldier.velocity *= damping
					_move_victory_soldier(soldier, brake_delta)
		if _victory_elapsed < VICTORY_BRAKE_TIME:
			return
		_plan_victory_gathering()
	_prepare_victory_routes()
	if remaining > 0.0:
		_advance_victory_gathering(remaining)

func _move_victory_soldier(soldier: Soldier, delta: float) -> void:
	soldier.previous = soldier.position
	_constrain_soldier_step(soldier, soldier.position + soldier.velocity * delta)
	var giant := soldier.skeleton as GiantSkeleton
	if giant != null:
		giant.advance_victory_walk(soldier.position - soldier.previous)
	elif soldier.field_role == Role.RANGED or soldier.field_role == Role.MAGE:
		IndividualCombat.update_ranged_facing(soldier, null, clock)

func _plan_victory_gathering() -> void:
	var legion: Array[Soldier] = []
	for squad in squads:
		if squad.team == 0:
			for soldier in squad.soldiers:
				if soldier.hp > 0.0 and (soldier.active or soldier.deployment_pending or _rising.has(soldier)) and not (victory_portal_reserve and soldier.deployment_pending):
					legion.append(soldier)
	legion.sort_custom(func(a: Soldier, b: Soldier) -> bool:
		var first := _victory_rank(a.field_role)
		var second := _victory_rank(b.field_role)
		if first != second:
			return first < second
		if a.squad_index != b.squad_index:
			return a.squad_index < b.squad_index
		return a.formation_index < b.formation_index)
	if legion.is_empty():
		return
	var columns := ceili(sqrt(float(legion.size())))
	if _victory_gather_columns > 0:
		columns = mini(columns, _victory_gather_columns)
	var rows := ceili(float(legion.size()) / columns)
	var row_depths := PackedFloat32Array()
	var total_depth := -VICTORY_GATHER_GAP
	for row in rows:
		var radius := 0.0
		for index in range(row * columns, mini((row + 1) * columns, legion.size())):
			radius = maxf(radius, _victory_slot_radius(legion[index]))
		row_depths.append(radius * 2.0)
		total_depth += row_depths[row] + VICTORY_GATHER_GAP

	var across := _victory_heading.orthogonal()
	var front := field.get_center() + _victory_heading * total_depth * 0.5
	for row in rows:
		var first := row * columns
		var finish := mini(first + columns, legion.size())
		var row_width := -VICTORY_GATHER_GAP
		for index in range(first, finish):
			row_width += 2.0 * _victory_slot_radius(legion[index]) + VICTORY_GATHER_GAP
		var left := front - _victory_heading * row_depths[row] * 0.5 - across * row_width * 0.5
		for index in range(first, finish):
			var soldier := legion[index]
			var radius := _victory_slot_radius(soldier)
			var position := left + across * radius
			left += across * (2.0 * radius + VICTORY_GATHER_GAP)
			_victory_waiting.append(soldier)
			_victory_slots.append(position)
		front -= _victory_heading * (row_depths[row] + VICTORY_GATHER_GAP)

func _prepare_victory_routes() -> void:
	if _victory_waiting.is_empty():
		return
	var deadline := Time.get_ticks_usec() + VICTORY_ROUTE_BUDGET_USEC
	var finish := mini(_victory_waiting.size(), _victory_next_slot + VICTORY_ROUTE_LIMIT)
	while _victory_next_slot < finish:
		var soldier := _victory_waiting[_victory_next_slot]
		var point := _victory_slots[_victory_next_slot]
		if soldier.hp > 0.0:
			var radius := _victory_slot_radius(soldier)
			if _victory_search == null:
				_victory_search = _begin_victory_route(soldier, point, radius)
			var path := PackedVector2Array()
			if _victory_search != null:
				if not _victory_search.done and not cover.advance_route(_victory_search, deadline):
					break
				path = _victory_search.result
				if not path.is_empty() and not _victory_search.origin.is_equal_approx(soldier.position):
					path.insert(0, _victory_search.origin)
			if path.is_empty():
				soldier.velocity = Vector2.ZERO
				soldier.previous = soldier.position
				_face_victory_gathering(soldier, _victory_heading)
			else:
				var post := path[-1]
				_victory_posts.add(post, radius + VICTORY_GATHER_GAP * 0.5)
				_victory_routes[soldier] = path
		_victory_search = null
		_victory_next_slot += 1
		if Time.get_ticks_usec() >= deadline:
			break
	if _victory_next_slot == _victory_waiting.size():
		_clear_victory_route_queue()

func _clear_victory_route_queue() -> void:
	_victory_waiting.clear()
	_victory_slots.clear()
	_victory_posts = BattleSpells.LandingGrid.new()
	_victory_next_slot = 0
	_victory_search = null

static func _victory_slot_radius(soldier: Soldier) -> float:
	return maxf(soldier.movement_clearance, soldier.hit_radius)

func _begin_victory_route(soldier: Soldier, position: Vector2, radius: float) -> FormationCover.RouteQuery:
	var clearance := soldier.movement_clearance
	var walkable := field.grow(-maxf(24.0, clearance))
	var desired := position.clamp(walkable.position + Vector2.ONE, walkable.end - Vector2.ONE)
	if cover == null:
		var direct := FormationCover.RouteQuery.new()
		direct.origin = soldier.position
		direct.result = PackedVector2Array([desired])
		direct.done = true
		return direct
	var post := BattleSpells.nearby_landing_grid(desired, _victory_posts, field, cover, radius)
	if not post.is_finite():
		return null
	var origin := cover.outside_ruins(soldier.position, soldier.position, clearance + 1.0)
	return cover.begin_route(origin, PackedVector2Array([post]), clearance, walkable)

static func _victory_rank(role: Role) -> int:
	match role:
		Role.GIANT_SKELETON:
			return 0
		Role.SHIELD, Role.KNIGHT, Role.WARRIOR:
			return 1
		Role.SKELETON:
			return 2
	return 3

func _advance_victory_gathering(delta: float) -> void:
	for soldier: Soldier in _victory_routes.keys():
		if soldier.hp <= 0.0:
			_victory_routes.erase(soldier)
			continue
		if not soldier.active:
			continue
		var path := _victory_routes[soldier]
		var offset := path[0] - soldier.position
		var desired_speed := VICTORY_GATHER_SPEED
		if path.size() == 1:
			desired_speed = minf(desired_speed, sqrt(2.0 * VICTORY_GATHER_ACCEL * offset.length()))
		var speed := move_toward(soldier.velocity.length(), desired_speed, VICTORY_GATHER_ACCEL * delta)
		soldier.velocity = offset.limit_length(speed * delta) / delta
		_move_victory_soldier(soldier, delta)
		var step := soldier.position - soldier.previous
		if step.length_squared() > 0.05 ** 2:
			_face_victory_gathering(soldier, step.normalized())
		if soldier.position.distance_squared_to(path[0]) > VICTORY_GATHER_ARRIVAL ** 2:
			continue
		path.remove_at(0)
		if not path.is_empty():
			_victory_routes[soldier] = path
			continue
		soldier.velocity = Vector2.ZERO
		soldier.previous = soldier.position
		_face_victory_gathering(soldier, _victory_heading)
		_victory_routes.erase(soldier)
	if _victory_routes.is_empty() and _victory_waiting.is_empty():
		for squad in squads:
			if squad.team == 0:
				squad.state = State.WATCH

static func _face_victory_gathering(soldier: Soldier, heading: Vector2) -> void:
	soldier.attack_direction = heading
	if soldier.skeleton != null:
		soldier.skeleton.facing = heading
		soldier.skeleton.mark_native_dirty()
	elif soldier.field_role == Role.SHIELD:
		soldier.guard_facing = heading
	else:
		soldier.pursuit_heading = heading
		if soldier.field_role == Role.RANGED or soldier.field_role == Role.MAGE:
			if soldier.velocity == Vector2.ZERO:
				soldier.ranged_facing = heading

func _choose_fallback(squad: Squad) -> Vector2:
	var threat := squad.center + squad.facing * 500.0
	var distance := INF
	for opponent in squads:
		if opponent.team == squad.team or opponent.role != Role.SHIELD or opponent.count == 0:
			continue
		var gap := opponent.center.distance_squared_to(squad.center)
		if gap < distance:
			threat = opponent.center
			distance = gap
	var rear := threat.direction_to(squad.center)
	if rear == Vector2.ZERO:
		rear = -squad.facing
	var preferred := _within_field(squad.center + rear * FALLBACK_DISTANCE)
	var candidates := PackedVector2Array([preferred, preferred + rear.orthogonal() * 92.0, preferred - rear.orthogonal() * 92.0])
	for slot in cover.ruins.size() * 2:
		var shelter := cover.cover_point(slot, threat, false)
		var offset := shelter - squad.center
		if offset.dot(rear) >= 70.0 and offset.length_squared() <= 250.0 ** 2:
			candidates.append(shelter)
	var best := cover.outside_ruins(preferred, squad.center)
	var best_score := INF
	for candidate in candidates:
		var point := _within_field(candidate)
		if not cover.outside_ruins(point, point).is_equal_approx(point):
			continue
		var score := preferred.distance_to(point)
		if not cover.screened(threat, point, squad.team):
			score += 72.0
		for friendly in squads:
			if friendly != squad and friendly.team == squad.team and friendly.count > 0 and friendly.fallback_point != Vector2.ZERO:
				score += maxf(0.0, 88.0 - point.distance_to(friendly.fallback_point))
		if score < best_score:
			best = point
			best_score = score
	return _within_field(best)

func _withdrawing(squad: Squad) -> bool:
	return squad.fallback_point != Vector2.ZERO and clock < squad.fallback_until and squad.center.distance_squared_to(squad.fallback_point) > 28.0 ** 2

func _rear_support_ready(guard: Squad, toward: Vector2) -> bool:
	for rear in squads:
		if rear.count == 0 or (rear.role != Role.RANGED and rear.role != Role.MAGE) or rear.escort < 0 or squads[rear.escort] != guard:
			continue
		var offset := guard.center - _live_center(rear)
		if offset.dot(toward) >= -28.0 and offset.length_squared() <= (rear.rear_depth + 85.0) ** 2:
			return true
	return false

func has_grave(soldier: Soldier) -> bool:
	return not soldier.resurrection_pending and has_visible_grave(soldier)

func has_visible_grave(soldier: Soldier) -> bool:
	return _fallen_undead(soldier) and clock >= soldier.last_damage_at + SkeletonInfantry.FALL_TIME

func _fallen_undead(soldier: Soldier) -> bool:
	return not resurrection_sealed and soldier.team == 0 and soldier.undead and soldier.active and (
		soldier.hp <= 0.0 and is_finite(soldier.last_damage_at))

func resurrection_plan(occupied: PackedVector3Array, origin := Vector2.INF) -> Dictionary[Soldier, Vector2]:
	var plan: Dictionary[Soldier, Vector2] = {}
	if resurrection_sealed:
		return plan
	var grid := BattleSpells.LandingGrid.new(occupied)
	for squad in squads:
		if squad.team != 0:
			continue
		for soldier in squad.soldiers:
			if not has_grave(soldier) or (origin.is_finite() and soldier.position.distance_squared_to(origin) > BattleSpells.RESURRECTION_RADIUS ** 2):
				continue
			var landing := BattleSpells.nearby_landing_grid(soldier.position, grid, field, cover, soldier.hit_radius)
			if landing.is_finite():
				plan[soldier] = landing
				grid.add(landing, soldier.hit_radius)
	return plan

func resurrect(soldier: Soldier, landing: Vector2) -> bool:
	if not has_grave(soldier):
		return false
	_raise_soldier(soldier, landing)
	return true

func revive_victory_losses(occupied: PackedVector3Array) -> int:
	resurrection_queue.cancel()
	var revived := 0
	var grid := BattleSpells.LandingGrid.new(occupied)
	for squad in squads:
		if squad.team != 0:
			continue
		for soldier in squad.soldiers:
			if not _fallen_undead(soldier):
				continue
			var landing := BattleSpells.nearby_landing_grid(soldier.position, grid, field, cover, soldier.hit_radius)
			# The battle has ended. An obstructed grave must still restore its roster slot.
			if not landing.is_finite():
				landing = soldier.position
			_raise_soldier(soldier, landing)
			grid.add(landing, soldier.hit_radius)
			revived += 1
	return revived

func heal_victory_survivors() -> void:
	for squad in squads:
		if squad.team != 0 or squad.count <= 0:
			continue
		for soldier in squad.soldiers:
			if soldier.undead and soldier.hp > 0.0 and soldier.hp < soldier.max_hp:
				soldier.hp = soldier.max_hp
				soldier.victory_healed_at = clock

func _raise_soldier(soldier: Soldier, landing: Vector2) -> void:
	soldier.player_raised = false
	grave_priests.release_grave(soldier)
	if soldier.grave_target != null:
		grave_priests.cancel(soldier)
	soldier.rise_until = clock + SkeletonInfantry.RISE_TIME
	if soldier.skeleton != null:
		soldier.skeleton.reset_for_resurrection(clock)
	if crowd_spacing:
		_release_crowd_post(soldier)
		soldier.push = Vector2.ZERO
	soldier.position = landing
	soldier.previous = landing
	soldier.velocity = Vector2.ZERO
	soldier.hp = soldier.max_hp
	soldier.active = false
	soldier.last_damage_at = -INF
	soldier.danger_until = -INF
	soldier.slowed_until = -INF
	soldier._burst_start = -INF
	soldier._burst_loss = 0.0
	soldier.stun_until = 0.0
	soldier.blink_until = 0.0
	soldier.hit_at = -INF
	soldier.support.reset()
	soldier.personal_target = null
	soldier.personal_goal = Vector2.INF
	soldier.personal_plan_at = soldier.rise_until + float(soldier.steering_group % 6) * 0.025
	_rising.append(soldier)
	squads[soldier.squad_index].count += 1
	counts.x += 1

func _finish_resurrections() -> void:
	if _rising.is_empty():
		return
	var remaining: Array[Soldier] = []
	var activated := 0
	for soldier in _rising:
		if clock >= soldier.rise_until and activated < 20:
			soldier.active = true
			activated += 1
		else:
			remaining.append(soldier)
	_rising = remaining

func collect_bodies(player: Vector2, boss: FieldBoss = null, player_radius := CombatTarget.DEFAULT_HIT_RADIUS) -> void:
	collision_positions.resize(1)
	collision_positions[0] = player
	collision_units.resize(1)
	collision_units[0] = Vector4.ZERO
	collision_radii.clear()
	collision_defensive_contributions.clear()
	collision_ids.resize(1)
	collision_ids[0] = 0
	if not _stress:
		collision_radii.append(player_radius)
		collision_defensive_contributions.append(0)
	_body_owners.clear()
	_body_teams.clear()
	for squad in squads:
		for soldier in squad.soldiers:
			if soldier.hp <= 0.0 or not soldier.active:
				continue
			collision_positions.append(soldier.position)
			collision_ids.append(soldier.get_instance_id())
			var facing := soldier.guard_facing if soldier.guard_facing != Vector2.ZERO else squad.facing
			var reduction := SHIELD_REDUCTION if squad.role == Role.SHIELD else 0.0
			collision_units.append(Vector4(squad.team, facing.x, facing.y, reduction))
			if not _stress:
				collision_radii.append(soldier.hit_radius)
				var earns_mastery := squad.team == 0 and squad.role == Role.SHIELD and soldier.undead
				collision_defensive_contributions.append(1 << ArmyFormation.SHIELD if earns_mastery else 0)
			_body_owners.append(soldier)
			_body_teams.append(squad.team)
	boss_body = -1
	if boss != null and boss.active and boss.hp > 0.0:
		boss_body = collision_positions.size()
		collision_positions.append(boss.attack_center())
		collision_ids.append(boss.get_instance_id())
		collision_units.append(Vector4(boss.team, 0, 0, 0))
		if not _stress:
			collision_radii.append(boss.attack_radius())
			collision_defensive_contributions.append(0)

	golem_body = -1
	if spells != null and spells.hp > 0:
		golem_body = collision_positions.size()
		collision_positions.append(spells.point)
		collision_ids.append(spells.golem_target.get_instance_id())
		collision_units.append(Vector4.ZERO)
		if not _stress:
			collision_radii.append(BattleSpells.GOLEM_HIT_RADIUS)
			collision_defensive_contributions.append(0)

# Duel-only adapter: the boss's projectile, charge and pattern contacts are
# resolved here rather than by the native ordinary-map damage solver.
func try_duel_priest_escape(unit: Soldier, amount: float, threat: Vector2) -> bool:
	if not priest_escape_duel or unit.field_role != Role.CLERIC or (unit.team==0 and unit.undead) or not unit.active or unit.hp <= 0.0 or unit.deployment_pending:
		return false
	if clock < maxf(unit.stun_until, unit.blink_until) or clock < unit.priest_escape_ready:
		return false
	if amount <= (unit.support.shield if unit.support.shielded(clock) else 0.0):
		return false
	var origin := unit.position
	var allies: Array[Soldier] = []
	var bodies: Array[Soldier] = []
	for squad in squads:
		for other in squad.soldiers:
			if other == unit or other.hp <= 0.0 or other.deployment_pending:
				continue
			bodies.append(other)
			if other.team == unit.team and other.active:
				allies.append(other)
	if allies.is_empty():
		return false
	var away := threat.direction_to(origin)
	if away == Vector2.ZERO:
		away = Vector2.RIGHT
	allies.sort_custom(func(a: Soldier, b: Soldier) -> bool:
		var wounded_a := a.hp < a.max_hp
		var wounded_b := b.hp < b.max_hp
		if wounded_a != wounded_b:
			return wounded_a
		return absf(a.position.distance_to(origin)-270.0) < absf(b.position.distance_to(origin)-270.0))
	var clearance := maxf(18.0, unit.hit_radius)
	var safe := func(point: Vector2) -> bool:
		var distance := point.distance_to(origin)
		if distance < PRIEST_ESCAPE_MIN or distance > PRIEST_ESCAPE_MAX:
			return false
		if not field.grow(-clearance-4.0).has_point(point) or point.distance_to(threat)+24.0 < origin.distance_to(threat):
			return false
		if player_target != null and player_target.hp > 0.0 and point.distance_to(player_target.position) < clearance+player_target.hit_radius+4.0:
			return false
		if boss_target != null and boss_target.hp > 0.0:
			if point.distance_to(boss_target.attack_center()) < maxf(PRIEST_ESCAPE_SAFE, clearance+boss_target.attack_radius()+4.0):
				return false
			if boss_target.has_method("beam_escape_goal"):
				if boss_target.beam_escape_goal(point, clearance, clock, cover).is_finite():
					return false
				if boss_target.pattern_field.escape_goal(point, clearance, clock).is_finite() or boss_target.pattern_field.damage_at(point, clearance) > 0.0:
					return false
		for other in bodies:
			var gap := point.distance_squared_to(other.position)
			if gap < pow(clearance+other.hit_radius+4.0,2.0) or (other.active and other.team != unit.team and gap < PRIEST_ESCAPE_SAFE*PRIEST_ESCAPE_SAFE):
				return false
		return cover.outside_ruins(point, point, clearance).is_equal_approx(point)
	var landing := Vector2.INF
	var checked := [0,0]
	for ally in allies:
		if ally.position.distance_squared_to(origin) > 520.0*520.0:
			continue
		var group := 0 if ally.hp < ally.max_hp else 1
		if checked[group] >= 4:
			continue
		checked[group] += 1
		var back := threat.direction_to(ally.position)
		if back == Vector2.ZERO:
			back = away
		for radius in [64.0,104.0,144.0]:
			for n in 8:
				var turn := ceili(n/2.0)*(1 if n%2 else -1)
				var point: Vector2 = ally.position+back.rotated(turn*PI/4.0)*radius
				if safe.call(point):
					landing = point
					break
			if landing.is_finite():
				break
		if landing.is_finite():
			break
	if not landing.is_finite():
		for radius in [300.0,240.0,180.0,360.0]:
			for n in 12:
				var turn := ceili(n/2.0)*(1 if n%2 else -1)
				var point: Vector2 = origin+away.rotated(turn*PI/6.0)*radius
				if safe.call(point):
					landing = point
					break
			if landing.is_finite():
				break
	if not landing.is_finite():
		return false
	clerics.clear_treatment(self, unit)
	grave_priests.cancel(unit)
	cover.release(unit.cover_slot, unit.get_instance_id())
	unit.position = landing
	unit.previous = landing
	unit.velocity = Vector2.ZERO
	var body_index := _body_owners.find(unit)+1
	if body_index > 0 and body_index < collision_positions.size():
		collision_positions[body_index] = landing
	unit.priest_escape_ready = clock+PRIEST_ESCAPE_COOLDOWN
	unit.priest_recover_until = clock+PRIEST_ESCAPE_RECOVERY
	# Shared legacy transition logic already treats blink as action recovery,
	# not damage immunity. Native duel receives the separate recovery deadline.
	unit.blink_until = unit.priest_recover_until
	return true

func apply_charge(boss: FieldBoss, player: Vector2) -> void:
	if boss == null or not boss.dash_path_active or _stress:
		return
	for soldier in _body_owners:
		if soldier.team == 0 and soldier.hp > 0.0 and boss.charge_hits(soldier.position, soldier.get_instance_id()):
			if try_duel_priest_escape(soldier, FieldBoss.CHARGE_DAMAGE, boss.position):
				continue
			soldier.take_damage(soldier.support.remaining_damage(FieldBoss.CHARGE_DAMAGE, clock), clock)
			_mark_hit(soldier, boss.aim, false, CombatEffects.now())
			charge_impacts.append(Vector4(soldier.position.x, soldier.position.y, boss.aim.x, boss.aim.y))
	if golem_body >= 0 and boss.charge_hits(spells.point, -1):
		spells.golem_target.take_damage(FieldBoss.CHARGE_DAMAGE, clock)
	if boss.charge_hits(player, 0):
		charge_direction = boss.aim
		charge_damage += FieldBoss.CHARGE_DAMAGE

func apply_arcane_sigil(direct: PackedFloat32Array, boss: FieldBoss) -> void:
	for i in _body_owners.size():
		if i + 1 >= direct.size() or direct[i + 1] <= 0.0:
			continue
		var soldier := _body_owners[i]
		var shield := soldier.support.shield if soldier.support.shielded(clock) else 0.0
		if soldier.team == 1 and soldier.hp > 0.0 and direct[i + 1] > shield:
			soldier.apply_arcane_slow(clock)
	if boss != null and boss_body >= 0 and boss_body < direct.size() and direct[boss_body] > 0.0:
		boss.apply_arcane_slow(clock)

func apply_damage(hits: PackedFloat32Array, absorbed: float, player: Vector2,
		player_hits := PackedFloat32Array(), report_player_hit := Callable()) -> void:
	if _stress:
		return
	if golem_body >= 0:
		spells.golem_target.take_damage(hits[golem_body], clock)
	xp += absorbed * 0.4
	for i in _body_owners.size():
		if hits[i + 1] <= 0.0:
			continue
		var soldier := _body_owners[i]
		var before := soldier.hp
		var was_alive := before > 0.0
		var index := i + 1
		if priest_escape_duel and boss_target != null and try_duel_priest_escape(soldier, hits[index], boss_target.attack_center()):
			continue
		soldier.take_damage(soldier.support.remaining_damage(hits[index], clock), clock)
		if index < player_hits.size() and player_hits[index] > 0.0 and before > soldier.hp and report_player_hit.is_valid():
			var loss := BulletField.player_loss(before - soldier.hp, hits[index], player_hits[index])
			report_player_hit.call(soldier.get_instance_id(), soldier.position, soldier.hit_radius, loss, soldier.field_role)
		if was_alive and soldier.hp <= 0.0 and cover != null:
			cover.release(soldier.cover_slot, soldier.get_instance_id())
		if was_alive and soldier.hp <= 0.0 and _body_teams[i] == 1 and player.distance_squared_to(soldier.position) < 360.0 * 360.0:
			xp += 3.0
		elif was_alive and soldier.hp <= 0.0 and _body_teams[i] == 1:
			xp += 1.0
	counts = Vector2i.ZERO
	for squad in squads:
		squad.count = 0
		for soldier in squad.soldiers:
			if soldier.hp > 0.0:
				squad.count += 1
		counts[squad.team] += squad.count
	if rally_count > 0:
		rally_count = 0
		_shield_squads = 0
		for squad in squads:
			if squad.rally_rank < 0:
				continue
			if squad.count == 0:
				squad.rally_rank = -1
				continue
			rally_count += 1
			if squad.role == Role.SHIELD:
				squad.rally_rank = _shield_squads
				_shield_squads += 1

func _pair(squad: Squad) -> void:
	if squad.role in [Role.SHIELD, Role.KNIGHT, Role.SKELETON, Role.GIANT_SKELETON, Role.WARRIOR]:
		return
	if _broken_line[squad.team]:
		squad.escort = -1
		return
	if squad.escort >= 0 and squads[squad.escort].count > 0:
		return
	squad.escort = -1
	var best := INF
	for i in squads.size():
		var guard := squads[i]
		if guard.team == squad.team and guard.role == Role.SHIELD and guard.count > 0:
			var distance := squad.center.distance_squared_to(guard.center)
			if distance < best:
				squad.escort = i
				best = distance
	if squad.escort >= 0:
		var pairing := squads[squad.escort]
		var depth := absf((squad.center - pairing.center).dot(pairing.facing))
		squad.rear_depth = clampf(depth, 82.0, 215.0)

func _shield_slot(squad: Squad, soldier: Soldier) -> Vector2:
	var rank := 0
	var present := 0
	for other in squad.soldiers:
		if other.hp <= 0.0 or other.pursuit_assigned:
			continue
		if other == soldier:
			rank = present
		present += 1
	if present == squad.soldiers.size():
		return squad.center + _slot_offset(squad, soldier)
	return squad.center + squad.side * (rank - (present - 1) * 0.5) * SHIELD_SLOT_SPACING

func _rear_slot(squad: Squad, soldier: Soldier) -> Vector2:
	var guard := squads[squad.escort]
	var index := clampi((soldier.formation_index % 5) * 2 + floori(soldier.formation_index / 5.0), 0, guard.soldiers.size() - 1)
	if guard.soldiers.size() == 5:
		var columns := mini(squad.soldiers.size(), 5)
		index = clampi(roundi(2.0 + soldier.formation_index % 5 - (columns - 1) * 0.5), 0, 4)
	var best: Soldier = guard.soldiers[index]
	if best.hp <= 0.0 or best.pursuit_assigned:
		var distance := INF
		for candidate in guard.soldiers:
			var gap := absi(candidate.formation_index - index)
			if candidate.hp > 0.0 and not candidate.pursuit_assigned and gap < distance:
				distance = gap
				best = candidate
	return best.position - guard.facing * (squad.rear_depth + 23.0 * floori(soldier.formation_index / 5.0))

func _incoming(squad: Squad) -> Vector2:
	var best := INF
	var danger := Vector2.ZERO
	for other in squads:
		if other.team == squad.team or clock > other.warning_until:
			continue
		var axis := other.last_origin.direction_to(other.last_target)
		var offset := squad.center - other.last_origin
		var along := offset.dot(axis)
		if along < 0.0 or along > VOLLEY_REACH or absf(offset.cross(axis)) > 128.0:
			continue
		if along < best:
			squad.incoming_axis = axis
			best = along
			danger = other.last_origin
	return danger

func _local_volley(team: int, point: Vector2, cover_squad: Squad = null) -> Squad:
	var nearest: Squad
	var nearest_distance := INF
	for attacker in squads:
		if attacker.team == team or clock > attacker.warning_until:
			continue
		var line := attacker.last_target - attacker.last_origin
		var length := line.length()
		if length < 1.0:
			continue
		var axis := line / length
		var offset := point - attacker.last_origin
		var along := offset.dot(axis)
		if along < 0.0 or along > minf(length + 110.0, VOLLEY_REACH) or absf(offset.cross(axis)) > LOCAL_VOLLEY_HALF_WIDTH:
			continue
		if along < nearest_distance and (cover_squad == null or not _is_screened(cover_squad, point, attacker.last_origin)):
			nearest = attacker
			nearest_distance = along
	return nearest

func _plan_soldier_cover(squad: Squad, soldier: Soldier, seat: Vector2, projectile_threat := Vector2.ZERO) -> void:
	var volley := _local_volley(squad.team, soldier.position)
	if squad.role != Role.SHIELD:
		var exposed := _local_volley(squad.team, soldier.position, squad)
		if exposed != null:
			volley = exposed
	if volley == null and squad.role != Role.SHIELD:
		volley = _local_volley(squad.team, seat)
	soldier.danger = volley.last_origin if volley != null else Vector2.ZERO
	soldier.evade_point = Vector2.ZERO
	if squad.role == Role.SHIELD:
		if volley == null and projectile_threat != Vector2.ZERO:
			var axis := projectile_threat.direction_to(squad.center)
			if absf((soldier.position - squad.center).cross(axis)) <= LOCAL_VOLLEY_HALF_WIDTH:
				soldier.danger = projectile_threat
		return
	var threat := soldier.danger if volley != null else squad.aiming_at
	if threat == Vector2.ZERO:
		threat = squad.center + squad.facing * 640.0
	if volley != null and not _exposed_to_volley(squad, soldier.position):
		if _exposed_to_volley(squad, seat):
			if soldier.cover_slot >= 0 and cover.screened_by_ruin(soldier.cover_slot, threat, soldier.position):
				return
			soldier.evade_point = soldier.position
		cover.release(soldier.cover_slot, soldier.get_instance_id())
		soldier.cover_slot = -1
		return
	if not _is_screened(squad, seat, threat):
		soldier.cover_slot = cover.assign(soldier.get_instance_id(), soldier.cover_slot, seat, threat)
	else:
		cover.release(soldier.cover_slot, soldier.get_instance_id())
		soldier.cover_slot = -1
	if volley == null:
		return
	var best := Vector2.ZERO
	var best_score := INF
	if soldier.cover_slot >= 0:
		var hide := cover.cover_point(soldier.cover_slot, threat, false)
		best_score = _rear_cover_score(squad, soldier, seat, hide, threat)
		if best_score == INF:
			cover.release(soldier.cover_slot, soldier.get_instance_id())
			soldier.cover_slot = -1
	if not _exposed_to_volley(squad, seat) and seat.distance_squared_to(soldier.position) <= REAR_REPOSITION_REACH ** 2:
		var score := _rear_cover_score(squad, soldier, seat, seat, threat)
		if score < best_score:
			best = seat
			best_score = score
	if squad.escort >= 0:
		var guard := squads[squad.escort]
		var rear := guard.facing * squad.rear_depth
		for shield in guard.soldiers:
			if shield.hp <= 0:
				continue
			var candidate := _within_field(shield.position - rear)
			var score := _rear_cover_score(squad, soldier, seat, candidate, threat)
			if score < best_score:
				best = candidate
				best_score = score
	var side := volley.last_origin.direction_to(volley.last_target).orthogonal()
	for direction in [side, -side]:
		var candidate := _within_field(seat + direction * EVASION_STEP)
		var score := _rear_cover_score(squad, soldier, seat, candidate, threat)
		if score < best_score:
			best = candidate
			best_score = score
	if best != Vector2.ZERO:
		cover.release(soldier.cover_slot, soldier.get_instance_id())
		soldier.cover_slot = -1
		soldier.evade_point = best

func _exposed_to_volley(squad: Squad, position: Vector2) -> bool:
	return _local_volley(squad.team, position, squad) != null

func _rear_cover_score(squad: Squad, soldier: Soldier, seat: Vector2, position: Vector2, threat: Vector2) -> float:
	var travel := soldier.position.distance_squared_to(position)
	if travel > REAR_REPOSITION_REACH ** 2 or seat.distance_squared_to(position) > REAR_REPOSITION_REACH ** 2:
		return INF
	if not cover.outside_ruins(position, position).is_equal_approx(position) or _exposed_to_volley(squad, position):
		return INF
	return sqrt(travel) + (0.0 if _is_screened(squad, position, threat) else 32.0)

func _plan_cover(squad: Squad, bullets: BulletField) -> void:
	_pair(squad)
	squad.danger = _incoming(squad)
	var projectile_threat := Vector2.ZERO
	if squad.danger == Vector2.ZERO and squad.role == Role.MAGE:
		var incoming := bullets.incoming_direction(squad.center, squad.team)
		if incoming.length_squared() >= 1.5:
			squad.incoming_axis = -incoming.normalized()
			squad.danger = squad.center - squad.incoming_axis * 540.0
			projectile_threat = squad.danger
	if squad.role == Role.SHIELD:
		for soldier in squad.soldiers:
			if soldier.hp > 0 and not soldier.pursuit_assigned:
				_plan_soldier_cover(squad, soldier, soldier.position, projectile_threat)
		squad.advance_scale = 1.0
		for rear in squads:
			if rear.escort < 0 or squads[rear.escort] != squad or rear.count == 0:
				continue
			var lagging := 0
			for member in rear.soldiers:
				if member.hp > 0 and (squad.center - member.position).dot(squad.facing) > rear.rear_depth + 76.0:
					lagging += 1
			if lagging * 2 >= rear.count:
				squad.advance_scale = 0.55
				break
		return
	if squad.role == Role.CLERIC:
		squad.shelter = clerics.shelter(self, squad) if squad.danger != Vector2.ZERO else Vector2.ZERO
		return
	for soldier in squad.soldiers:
		if soldier.hp <= 0:
			cover.release(soldier.cover_slot, soldier.get_instance_id())
			continue
		if soldier.pursuit_assigned:
			continue
		var seat := _rear_slot(squad, soldier) if squad.escort >= 0 else squad.center + _slot_offset(squad, soldier)
		_plan_soldier_cover(squad, soldier, seat)
		_plan_firing_position(squad, soldier, seat)

func _plan_firing_position(squad: Squad, soldier: Soldier, seat: Vector2) -> void:
	var previous := soldier.firing_point
	soldier.firing_point = Vector2.ZERO
	soldier.firing_blocked = false
	soldier.firing_target = null
	if soldier.evade_point != Vector2.ZERO or squad.aiming_at == Vector2.ZERO or _withdrawing(squad):
		return
	var aim := squad.aiming_at + squad.volley_spread * soldier.slot.y
	var preferred := seat
	if soldier.cover_slot >= 0:
		var threat := soldier.danger if soldier.danger != Vector2.ZERO else squad.aiming_at
		preferred = cover.cover_point(soldier.cover_slot, threat, true)
	var obstacle := cover.firing_obstacle(soldier.position, aim)
	if obstacle == -1 and cover.firing_obstacle(preferred, aim) == -1:
		return
	soldier.firing_blocked = obstacle >= 0
	if obstacle == -1:
		obstacle = cover.firing_obstacle(preferred, aim)
	if soldier.cover_slot >= 0 and not _exposed_to_volley(squad, preferred) and cover.firing_obstacle(preferred, aim) == -1:
		return
	if previous != Vector2.ZERO and _firing_position_score(squad, soldier, seat, previous, aim) < INF:
		soldier.firing_point = previous
		return
	var candidates := cover.firing_positions(soldier.position, preferred, aim, obstacle)
	var best := INF
	for candidate in candidates:
		var point := _within_field(candidate)
		var score := _firing_position_score(squad, soldier, seat, point, aim)
		if score < best:
			best = score
			soldier.firing_point = point
	if soldier.firing_point == Vector2.ZERO and soldier.firing_blocked:
		var alternate := _clear_alternate_target(soldier, aim)
		if alternate != null:
			soldier.firing_target = weakref(alternate)

func _clear_alternate_target(soldier: Soldier, blocked_aim: Vector2) -> Soldier:
	var candidates: Array[Soldier] = []
	for squad in squads:
		if squad.count == 0 or squad.team == soldier.team or squad.center.distance_squared_to(soldier.position) > (RANGED_ATTACK_REACH + 240.0) ** 2:
			continue
		for target in squad.soldiers:
			if not target.can_be_targeted_by(soldier.team) or not _within_attack_range(soldier, target.position):
				continue
			var rank := candidates.size()
			var distance := target.position.distance_squared_to(blocked_aim)
			while rank > 0 and distance < candidates[rank - 1].position.distance_squared_to(blocked_aim):
				rank -= 1
			if rank < 4:
				candidates.insert(rank, target)
				if candidates.size() > 4:
					candidates.pop_back()
	for candidate in candidates:
		if cover.firing_obstacle(soldier.position, candidate.position) < 0:
			return candidate
	return null

func _volley_aim(squad: Squad, soldier: Soldier, target: Vector2) -> Vector2:
	if soldier.firing_target != null:
		var alternate := soldier.firing_target.get_ref() as Soldier
		if alternate != null and alternate.can_be_targeted_by(soldier.team):
			return alternate.position
	return target + squad.volley_spread * soldier.slot.y

func _firing_position_score(squad: Squad, soldier: Soldier, seat: Vector2, point: Vector2, aim: Vector2) -> float:
	var distance := soldier.position.distance_squared_to(point)
	if distance > REAR_REPOSITION_REACH ** 2 or point.distance_squared_to(seat) > REAR_REPOSITION_REACH ** 2 or soldier.travel.avoids(point, clock):
		return INF
	if not cover.outside_ruins(point, point).is_equal_approx(point) or cover.firing_obstacle(point, aim) >= 0:
		return INF
	if not cover.walk_target(soldier.position, point).is_equal_approx(point):
		return INF
	if _exposed_to_volley(squad, point) or _exposed_to_volley(squad, soldier.position.lerp(point, 0.5)):
		return INF
	return distance

func _update_target(squad: Squad) -> void:
	if squad.role == Role.SHIELD and squad.target_index >= 0:
		var front := squads[squad.target_index]
		var offset := front.center - squad.center
		if front.count > 0 and offset.length_squared() <= VOLLEY_REACH ** 2 and offset.normalized().dot(squad.facing) >= 0.5:
			return
	var nearest := INF
	var nearest_skirmisher := INF
	var skirmisher := -1
	squad.target_index = -1
	for index in squads.size():
		var other := squads[index]
		if other.team == squad.team or other.count == 0:
			continue
		var score := squad.center.distance_squared_to(other.center)
		if other.role == Role.KNIGHT:
			if score < nearest_skirmisher:
				nearest_skirmisher = score
				skirmisher = index
		elif score < nearest:
			nearest = score
			squad.target_index = index
	if squad.target_index < 0:
		squad.target_index = skirmisher

func _near_knight(squad: Squad) -> Squad:
	for enemy in knights:
		if enemy.team != squad.team and enemy.soldiers[0].hp > 0.0 and enemy.center.distance_squared_to(squad.center) <= 245.0 ** 2:
			return enemy
	return null

func _move_squad(squad: Squad, delta: float, bullets: BulletField, player: Vector2, boss: FieldBoss) -> void:
	var target := squads[squad.target_index] if squad.target_index >= 0 else null
	if target != null and target.count == 0:
		target = null
	var targets_boss := boss != null and boss.can_be_targeted_by(squad.team) and (
		target == null or squad.center.distance_to(boss.position) < squad.center.distance_to(target.center) + 85.0)
	if targets_boss:
		target = null
	var regroup := _rally_anchor(squad) if squad.rally_rank >= 0 else squad.center
	var regrouping := squad.rally_rank >= 0 and squad.center.distance_to(regroup) > 18.0
	var ranged := squad.role == Role.RANGED or squad.role == Role.MAGE
	var shoots_golem := ranged and squad.team == 1 and _response_taunted(squad)
	var flanker := _near_knight(squad) if ranged and not _stress and not shoots_golem else null
	if target == null and not targets_boss and not shoots_golem and flanker == null and squad.fallback_point == Vector2.ZERO and squad.state != State.AIM and squad.rally_rank < 0 and (squad.team == 0 or counts.x > 0):
		if squad.volley_warning != null and not squad.volley_warning.released:
			squad.volley_warning.cancelled = true
		return
	var front: Vector2 = target.center if target != null else (boss.position if targets_boss else player)
	if target != null and target.count * 2 < target.soldiers.size():
		front = _live_center(target)
	var toward := squad.center.direction_to(front)
	var distance := squad.center.distance_to(front)
	var aim := spells.point if shoots_golem else (flanker.center if flanker != null else front)
	var tracks_player := not _stress and squad.team == 1 and target == null and not targets_boss and not shoots_golem and flanker == null and counts.x == 0
	if not tracks_player and squad.player_aim != null:
		_cancel_player_volley(squad)
		squad.state = State.ADVANCE
	if squad.state == State.AIM:
		aim = squad.last_target
	else:
		squad.volley_spread = target.side if target != null and not shoots_golem and flanker == null else squad.center.direction_to(aim).orthogonal() * 0.13
	squad.aiming_at = aim
	var motion := Vector2.ZERO
	var next_state := State.ADVANCE
	if boss != null and squad.team == 0 and boss.charge_threatens(squad.center):
		next_state = State.FALL_BACK
		motion = boss.charge_escape(squad.center) * 175.0
	elif regrouping:
		motion = BattleSteering.seek(squad.center, regroup, 320.0, 72.0)
	elif squad.rally_rank >= 0 and squad.role == Role.SHIELD:
		toward = _rally_heading
	elif squad.fallback_point != Vector2.ZERO:
		if _withdrawing(squad):
			next_state = State.FALL_BACK
			var goal := cover.walk_target(squad.center, squad.fallback_point)
			motion = BattleSteering.seek(squad.center, goal, 145.0, 26.0)
		else:
			squad.fallback_until = 0.0
			if ranged:
				next_state = _advance_volley(squad, aim, bullets, player, tracks_player)
	elif squad.waypoint != Vector2.ZERO and squad.center.distance_to(squad.waypoint) > 50.0 and distance > 185.0:
		motion = squad.center.direction_to(squad.waypoint) * 155.0
	elif squad.role == Role.SHIELD and _broken_line[1 - squad.team] and not targets_boss:
		if target != null and not _withdrawing(target) and distance > SUPPORT_PUSH_GAP and _rear_support_ready(squad, toward):
			motion = BattleSteering.keep_range(squad.center, front, SUPPORT_PUSH_GAP, 16.0) * 74.0 * squad.advance_scale
	else:
		squad.waypoint = Vector2.ZERO
		if ranged:
			var retreat_range := 325.0 if squad.state == State.FALL_BACK else 280.0
			var needs_room := distance < retreat_range and squad.rally_rank < 0 and squad.escort < 0
			var approaching := distance > 640.0 and squad.rally_rank < 0
			if needs_room:
				next_state = State.FALL_BACK
				motion = BattleSteering.keep_range(squad.center, front, 390.0, 20.0) * 120.0
			elif approaching:
				motion = toward * 107.0
			if squad.state == State.AIM or (not needs_room and (not approaching or shoots_golem or flanker != null)):
				next_state = _advance_volley(squad, aim, bullets, player, tracks_player)
		else:
			var spacing := 580.0 if squad.role == Role.CLERIC else (190.0 if targets_boss else 155.0)
			motion = BattleSteering.keep_range(squad.center, front, spacing, 24.0) * 102.0 * squad.advance_scale
	if squad.escort >= 0 and squad.rally_rank < 0 and (boss == null or not boss.charge_threatens(squad.center)):
		var guard := squads[squad.escort]
		var rear := guard.center - guard.facing * squad.rear_depth
		motion = BattleSteering.seek(squad.center, rear, 138.0, 24.0)
	if squad.role == Role.CLERIC and next_state != State.FALL_BACK:
		var destination := squad.shelter
		if destination != Vector2.ZERO:
			destination = cover.walk_target(squad.center, destination)
			if rear_safety.threat(self, squad.team, squad.center, destination) != Vector2.INF:
				destination = squad.center
		if destination != Vector2.ZERO:
			motion = BattleSteering.seek(squad.center, destination, 138.0, 16.0)
		elif rear_safety.threat(self, squad.team, squad.center, squad.center + motion * RearSafety.LOOKAHEAD) != Vector2.INF:
			motion = Vector2.ZERO
	if next_state != State.AIM and next_state != State.FIRE and squad.volley_warning != null and not squad.volley_warning.released:
		squad.volley_warning.cancelled = true
		if squad.player_aim != null:
			_cancel_player_volley(squad)
	squad.state = next_state
	if toward != Vector2.ZERO:
		squad.facing = Vector2.from_angle(lerp_angle(squad.facing.angle(), toward.angle(), minf(1.0, delta * 5.0)))
		squad.side = squad.facing.orthogonal()
	squad.velocity = BattleSteering.accelerate(squad.velocity, motion, 620.0, delta)
	var position := squad.center + squad.velocity * delta
	if squad.defense_anchor != Vector2.INF:
		position = squad.defense_anchor + (position - squad.defense_anchor).limit_length(330.0)
	squad.center = _within_field(position)

func _advance_volley(squad: Squad, aim: Vector2, bullets: BulletField, player := Vector2.ZERO, tracks_player := false) -> State:
	if squad.state != State.AIM and squad.state != State.FIRE:
		squad.volley_at = clock + 0.8
	if tracks_player and squad.player_aim != null and squad.player_aim.committed:
		return _advance_player_volley(squad, player, bullets)
	var distance := squad.center.distance_to(aim)
	var check_point := player if tracks_player else aim
	if not squad.soldiers.any(func(soldier: Soldier) -> bool: return soldier.hp > 0.0 and _within_attack_range(soldier, check_point if tracks_player else _volley_aim(squad, soldier, check_point))):
		if squad.volley_warning != null and not squad.volley_warning.released:
			squad.volley_warning.cancelled = true
		if squad.player_aim != null:
			_cancel_player_volley(squad)
		return State.FIRE
	if tracks_player:
		return _advance_player_volley(squad, player, bullets)
	if not _stress and squad.volley_at <= clock + 0.8 and (squad.volley_warning == null or squad.volley_warning.cancelled or squad.volley_warning.released):
		_warn_volley(squad, aim)
	if clock + windup(squad.role) < squad.volley_at:
		return State.FIRE
	if squad.state != State.AIM:
		squad.last_origin = squad.center
		squad.last_target = aim
		squad.warning_until = squad.volley_at + distance / (565.0 if squad.role == Role.MAGE else 710.0)
		for soldier in squad.soldiers:
			if not soldier.responding and not soldier.pursuit_assigned:
				soldier.attack_direction = soldier.position.direction_to(aim + squad.volley_spread * soldier.slot.y)
		if not _stress:
			_warn_volley(squad, aim)
	if clock >= squad.volley_at:
		_fire_volley(squad, aim, bullets)
		squad.volley_at = clock + SoldierFire.interval(squad.role == Role.MAGE)
		return State.FIRE
	return State.AIM

func _advance_player_volley(squad: Squad, player: Vector2, bullets: BulletField) -> State:
	var mage := squad.role == Role.MAGE
	if squad.player_aim == null:
		squad.volley_at = maxf(squad.volley_at, clock + windup(squad.role))
		if squad.volley_warning != null and not squad.volley_warning.released:
			squad.volley_warning.cancelled = true
		squad.volley_warning = VolleyWarning.new(squad.team, squad.center, squad.volley_at, SoldierFire.lifetime(mage))
		wards.watch(squad.volley_warning)
		squad.player_aim = SoldierFire.AimPlan.new()
	SoldierFire.update_plan(self, squad.player_aim, squad.volley_warning, squad.soldiers, player, mage, false)
	if clock >= squad.volley_at:
		SoldierFire.launch_plan(self, squad.player_aim, squad.volley_warning, mage, bullets)
		_cancel_player_volley(squad)
		squad.volley_at = clock + SoldierFire.interval(mage)
		return State.FIRE
	return State.AIM if clock + windup(squad.role) >= squad.volley_at else State.FIRE

func _cancel_player_volley(squad: Squad) -> void:
	squad.player_aim.cancel()
	squad.player_aim = null
	if squad.volley_warning != null and not squad.volley_warning.released:
		squad.volley_warning.cancelled = true

func invalidate_player_aim() -> void:
	_player_velocity = Vector2.ZERO
	rear_response.cancel()
	pursuit.cancel_aim()
	for squad in squads:
		if squad.player_aim != null:
			_cancel_player_volley(squad)
			squad.state = State.ADVANCE

func _refresh_rear_pressure() -> void:
	for squad in squads:
		if squad.count == 0 or (squad.role != Role.RANGED and squad.role != Role.MAGE):
			continue
		var aim_changed := false
		for soldier in squad.soldiers:
			if soldier.hp <= 0.0:
				continue
			var previous_hazard := soldier.close_hazard
			var previous_blocked := soldier.close_action_blocked
			var pressure := rear_safety.point_threats(self, soldier.team, soldier.position)
			soldier.close_hazard = Vector2(pressure.x, pressure.y)
			soldier.close_action_blocked = pressure.z > 0.0
			if soldier.close_hazard == Vector2.INF:
				soldier.close_goal = soldier.position
				soldier.close_review_at = -INF
				continue
			soldier.close_escape_until = clock + RearSafety.REJOIN_DELAY
			if not cover.use_shared_navigation or clock >= soldier.close_review_at \
					or previous_blocked != soldier.close_action_blocked \
					or not rear_safety.can_keep_retreat(self, soldier, previous_hazard):
				soldier.close_goal = rear_safety.retreat(self, squad, soldier.position, soldier.close_hazard, Callable(), soldier.travel.avoid_point(clock))
				soldier.close_review_at = clock + 0.16
			soldier.aim_lock_until = -INF
			if soldier.mobile_warning == null:
				soldier.response_fire_at = clock
			soldier.lead_aim = Vector2.INF
			soldier.lead_origin = Vector2.INF
			rear_response.release_unit(soldier)
			if soldier.close_action_blocked and not soldier.ward_points.is_empty():
				wards.cancel(soldier)
			if squad.player_aim != null:
				for index in range(squad.player_aim.shots.size() - 1, -1, -1):
					if squad.player_aim.shots[index].unit == soldier:
						squad.player_aim.shots.remove_at(index)
						aim_changed = true
		if aim_changed and squad.volley_warning != null:
			squad.volley_warning.clear_rays()
			for shot in squad.player_aim.shots:
				SoldierFire.warn(squad.volley_warning, shot, squad.role == Role.MAGE, clock)

# Only speculative searches for a new firing position share this budget.
# Existing aim, projectile release and live obstruction checks still run.
var _firing_post_searches := 0
var _firing_post_clock := -INF

func claim_firing_post_search() -> bool:
	if cover == null or not cover.use_shared_navigation:
		return true
	if clock != _firing_post_clock:
		_firing_post_clock = clock
		_firing_post_searches = 0
	if _firing_post_searches >= 2:
		return false
	_firing_post_searches += 1
	return true

func advance_mobile_fire(squad: Squad, unit: Soldier, target_point: Vector2, reach: float, bullets: BulletField, lead_player := false) -> void:
	if unit.close_action_blocked or unit.hp <= 0.0 or clock < maxf(unit.stun_until, unit.blink_until) or not unit.ward_points.is_empty():
		SoldierFire.cancel_mobile(unit)
		return
	# advance_mobile would discard every prepared shot before this timestamp.
	# Preserve its cancellation side effects, but avoid allocation/LOS/aim math.
	if individual.use_group_movement and clock<unit.shot_ready_at:
		SoldierFire.cancel_mobile(unit)
		individual.movement_cooldown_skips+=1
		return
	var mage := squad.role == Role.MAGE
	var shot: SoldierFire.Shot
	if target_point.is_finite() and unit.position.distance_squared_to(target_point) <= reach ** 2:
		if lead_player:
			var delay := windup(squad.role) if unit.mobile_warning == null else maxf(0.0, unit.mobile_warning.launch_at - clock)
			shot = SoldierFire.predict(unit, target_point, _player_velocity, delay, mage, cover, field)
		if shot == null or unit.position.distance_squared_to(shot.aim) > reach ** 2:
			shot = SoldierFire.prepare(unit, target_point, mage, cover)
	# Optional, one-time stable phase offset; never extend repeated cooldowns.
	if individual.group_fire_stagger and shot!=null and not unit.group_fire_started and unit.mobile_warning==null and clock>=unit.shot_ready_at:
		unit.group_fire_started=true
		unit.shot_ready_at=clock+IndividualCombat.initial_fire_offset(unit)
		individual.group_fire_offsets+=1
	SoldierFire.advance_mobile(self, unit, shot, mage, windup(squad.role), bullets)

func _move_soldier(squad: Squad, soldier: Soldier, delta: float, boss: FieldBoss) -> void:
	if soldier.pursuit_assigned:
		return
	if clock < soldier.stun_until or clock < soldier.blink_until:
		return
	if clock < soldier.close_escape_until and not (boss != null and squad.team == 0 and boss.charge_threatens(soldier.position)):
		soldier.peeking = false
		_steer_soldier(soldier, soldier.close_goal, 145.0, delta)
		return
	if soldier.responding:
		soldier.velocity = Vector2.ZERO
		return
	if clock <= soldier.aim_lock_until:
		soldier.velocity = Vector2.ZERO
		return
	if not soldier.ward_points.is_empty() and not (boss != null and squad.team == 0 and boss.charge_threatens(soldier.position)):
		soldier.velocity = Vector2.ZERO
		return
	soldier.guard_facing = Vector2.ZERO
	soldier.peeking = false
	var destination := _within_field(squad.center + _slot_offset(squad, soldier))
	if cover != null and squad.rally_rank < 0 and not _withdrawing(squad):
		if squad.role == Role.SHIELD:
			soldier.guard_facing = squad.facing
			if soldier.danger != Vector2.ZERO:
				var facing := soldier.position.direction_to(soldier.danger)
				if facing != Vector2.ZERO:
					soldier.guard_facing = facing
			destination = cover.guard_station(_shield_slot(squad, soldier), soldier.guard_facing)
		elif squad.escort >= 0 and squad.role != Role.CLERIC:
			destination = _rear_slot(squad, soldier)
		if soldier.evade_point != Vector2.ZERO:
			destination = soldier.evade_point
		elif soldier.firing_point != Vector2.ZERO:
			destination = soldier.firing_point
			soldier.peeking = true
		elif soldier.cover_slot >= 0:
			var threat := soldier.danger if soldier.danger != Vector2.ZERO else squad.aiming_at
			var peek_point := cover.cover_point(soldier.cover_slot, threat, true)
			var time_to_shot := squad.volley_at - clock
			var can_peek := time_to_shot > 0.0 and time_to_shot <= ARCHER_PEEK_LEAD
			if squad.aiming_at != Vector2.ZERO:
				can_peek = can_peek and cover.firing_obstacle(peek_point, squad.aiming_at + squad.volley_spread * soldier.slot.y) == -1
			if squad.role == Role.RANGED:
				soldier.peeking = can_peek and not _exposed_to_volley(squad, peek_point)
			else:
				soldier.peeking = can_peek and soldier.danger == Vector2.ZERO
			destination = peek_point if soldier.peeking else cover.cover_point(soldier.cover_slot, threat, false)
	if squad.rally_rank >= 0 and squad.role == Role.SHIELD:
		var t := (float(squad.rally_rank) + (float(soldier.formation_index) + 0.5) / squad.soldiers.size()) / maxi(1, _shield_squads)
		var angle := lerpf(-1.30, 1.30, t)
		soldier.guard_facing = _rally_heading.rotated(angle)
		destination = _within_field(rally_point + soldier.guard_facing * (113.0 + 11.0 * (soldier.formation_index % 2)))
	if soldier.steering_group == _tick % STEERING_GROUPS:
		_update_steering(soldier)
	var evades_charge := boss != null and squad.team == 0 and boss.charge_threatens(soldier.position)
	var cleric_threat := Vector2.INF
	if squad.role == Role.CLERIC and not evades_charge:
		cleric_threat = rear_safety.threat(self, squad.team, soldier.position, soldier.position)
	if evades_charge:
		destination = _within_field(soldier.position + boss.charge_escape(soldier.position) * 160.0)
	elif squad.role == Role.CLERIC and cleric_threat == Vector2.INF and soldier.heal_patient != null and not _withdrawing(squad):
		if soldier.heal_at >= 0.0:
			var station := _within_field(squad.center + _slot_offset(squad, soldier))
			destination = clerics.channel_goal(self, squad, soldier, station, false)
		else:
			destination = soldier.heal_position
	elif soldier.evade_point == Vector2.ZERO and not _withdrawing(squad):
		destination = range_defense.destination(soldier, destination)
	var speed := 145.0
	if squad.rally_rank >= 0:
		speed = 355.0
	elif squad.role == Role.CLERIC and soldier.heal_following and cleric_threat == Vector2.INF and not evades_charge and not _withdrawing(squad):
		speed = ClericAi.HEAL_FOLLOW_SPEED
	if squad.role == Role.CLERIC and not evades_charge:
		if cleric_threat != Vector2.INF:
			destination = clerics.retreat(self, squad, soldier.position, cleric_threat, soldier.heal_patient)
		elif rear_safety.threat(self, squad.team, soldier.position, destination) != Vector2.INF:
			destination = soldier.position
	_steer_soldier(soldier, destination, speed, delta, soldier.push * 2.5)

func _steer_soldier(soldier: Soldier, destination: Vector2, speed: float, delta: float, separation := Vector2.ZERO) -> void:
	_steer_toward(soldier, navigation_target(soldier, destination), speed, delta, separation)

func navigation_target(soldier: Soldier, destination: Vector2) -> Vector2:
	var ai_profile = performance
	var ai_started: int = ai_profile.ai_stamp() if ai_profile != null and ai_profile.deep_ai else 0
	if cover == null or not destination.is_finite() or destination.is_equal_approx(soldier.position):
		var ai_result: Vector2 = soldier.position if not destination.is_finite() else destination
		if ai_started != 0:
			ai_profile.ai_record("movement_navigation",ai_started)
		return ai_result
	var ai_result: Vector2 = cover.routed_step(soldier.travel, soldier.position, destination, clock, soldier.movement_clearance, field.grow(-maxf(24.0, soldier.movement_clearance)))
	if ai_started != 0:
		ai_profile.ai_record("movement_navigation",ai_started)
	return ai_result

func queue_legion_approach(soldier: Soldier, waypoint: Vector2, speed: float) -> bool:
	if not _collect_legion_motion:
		return false
	_legion_motion.request(soldier, waypoint, speed, clock)
	return true

func _steer_toward(soldier: Soldier, waypoint: Vector2, speed: float, delta: float, separation := Vector2.ZERO, prevent_compression := true) -> void:
	var ai_profile = performance
	var ai_started: int = ai_profile.ai_stamp() if ai_profile != null and ai_profile.deep_ai else 0
	speed *= soldier.movement_factor(clock)
	# During the short boss entry handoff the script still owns steering.
	if boss_army_combat and clock < soldier.exit_until:
		var travel := waypoint - soldier.position
		if travel.length_squared() > 80.0 ** 2 and travel.normalized().dot(soldier.exit_axis) > 0.5:
			var blend := minf(1.0, (soldier.exit_until-clock)/0.16)
			waypoint = soldier.position + travel.normalized().lerp(soldier.exit_axis, blend).normalized()*travel.length()
	if use_campaign_native_motion and _campaign_motion_available and _campaign_native_open:
		# No seek or integration work is needed for a stationary body.
		# Still run the legacy stationary terrain/revision check.
		if waypoint==soldier.position and separation==Vector2.ZERO and soldier.velocity==Vector2.ZERO:
			campaign_native_stationary_skips+=1
			move_unit_step(soldier,delta)
			if ai_started != 0:
				ai_profile.ai_record("movement_steer",ai_started)
			return
		var result: Vector4 = _motion_queries.campaign_steer_step(soldier.position,soldier.velocity,waypoint,speed,delta,separation,crowd_spacing and prevent_compression)
		soldier.velocity=Vector2(result.x,result.y)
		campaign_native_steps+=1
		var proposed := Vector2(result.z,result.w)
		# Only skip geometry if the old geometry step is provably identity.
		# All contacts, stationary cache and target-grid updates remain legacy.
		if cover!=null and cover.ruins.is_empty() and cover.solid_footprints.is_empty() and proposed!=soldier.position and not individual.use_target_grid and not individual.use_native_army and field.grow(-maxf(soldier.movement_clearance,24.0)).has_point(proposed):
			soldier.travel.stationary_position=Vector2.INF
			soldier.position=proposed
			campaign_native_open_steps+=1
			if ai_started != 0:
				ai_profile.ai_record("movement_steer",ai_started)
			return
		move_unit_step(soldier,delta)
		if ai_started != 0:
			ai_profile.ai_record("movement_steer",ai_started)
		return
	if use_native_steering and _motion_queries != null:
		soldier.velocity = _motion_queries.steer(soldier.position,soldier.velocity,waypoint,speed,delta,separation)
	else:
		var desired := BattleSteering.seek(soldier.position, waypoint, speed, 21.0)
		# Avoid spending seek velocity pushing straight into a dense crowd.
		# Only alter ordinary movement carrying an existing separation force.
		if crowd_spacing and prevent_compression and separation.length_squared()>1600.0:
			var inward := desired.dot(separation)
			if inward<0.0:
				desired -= separation*(inward/separation.length_squared())
		desired += separation
		soldier.velocity = BattleSteering.accelerate(soldier.velocity, desired.limit_length(speed + 25.0), 1150.0, delta)
	move_unit_step(soldier, delta)
	if ai_started != 0:
		ai_profile.ai_record("movement_steer",ai_started)

func move_unit_step(soldier: Soldier, delta: float) -> void:
	var measured: bool = performance != null and performance.campaign_detail
	var move_started: int = performance.stamp() if measured else 0
	var proposed := soldier.position + soldier.velocity * delta
	var stationary := cover != null and cover.use_shared_navigation and proposed == soldier.position
	if stationary:
		var travel := soldier.travel
		var revision := BarrierSystem.Wall.terrain_revision
		if travel.stationary_position == proposed and travel.stationary_clearance == soldier.movement_clearance \
				and travel.stationary_field == field and travel.stationary_cover == cover.get_instance_id() \
				and travel.stationary_revision == revision:
			if measured:
				performance.record("campaign_movement_collision",move_started)
			return
		_constrain_soldier_step(soldier, proposed)
		travel.stationary_position = proposed if proposed == soldier.position else Vector2.INF
		travel.stationary_clearance = soldier.movement_clearance
		travel.stationary_field = field
		travel.stationary_cover = cover.get_instance_id()
		travel.stationary_revision = revision
	else:
		soldier.travel.stationary_position = Vector2.INF
		_constrain_soldier_step(soldier, proposed)
	if not soldier.position.is_equal_approx(proposed):
		soldier.travel.contact = soldier.position
		soldier.travel.contact_at = clock
		var normal := proposed.direction_to(soldier.position)
		soldier.velocity -= normal * minf(0.0, soldier.velocity.dot(normal))
	if measured:
		performance.record("campaign_movement_collision",move_started)

func _constrain_soldier_step(soldier: Soldier, next: Vector2) -> void:
	var clearance := soldier.movement_clearance
	if cover != null:
		next = cover.constrain_step(soldier.position, next, clearance)
	var inset := Vector2.ONE * maxf(clearance, 24.0)
	soldier.position = next.clamp(field.position + inset, field.end - inset)
	if _ai_targets_valid and (individual.use_target_grid or individual.use_native_army):
		individual.sync_moved(soldier)

static func windup(role: Role) -> float:
	return 0.60 if role == Role.MAGE else 0.32

func note_projectile_hit(body: int, direction: Vector2, shield: bool, time: float) -> int:
	if body <= 0 or body > _body_owners.size():
		return -1
	var soldier := _body_owners[body - 1]
	_mark_hit(soldier, direction, shield, time)
	return soldier.team

func target_id_at(body: int, boss: FieldBoss) -> int:
	if body == boss_body and boss != null:
		return boss.get_instance_id()
	if body > 0 and body <= _body_owners.size():
		return _body_owners[body - 1].get_instance_id()
	return 0

func note_player_attack(body: int, attacker := Vector2.INF) -> void:
	if body > 0 and body <= _body_owners.size() and _body_teams[body - 1] == 1:
		var point := _body_owners[body - 1].position
		rear_response.note_attack(clock, point)
		if attacker != Vector2.INF:
			range_defense.note_hit(self, point, attacker)

func _response_taunted(squad: Squad) -> bool:
	return spells != null and spells.hp > 0.0 and (spells.taunts(squad.center) if _map_b else _rear_lure == squad)

func _mark_hit(soldier: Soldier, direction: Vector2, shield: bool, time: float) -> void:
	soldier.hit_at = time
	soldier.hit_direction = direction
	soldier.shield_hit = shield

func apply_support(skill: SupportStatus.Skill, center: Vector2) -> void:
	for squad in squads:
		if squad.team != 0 or squad.count == 0:
			continue
		for soldier in squad.soldiers:
			if soldier.hp > 0.0 and not soldier.deployment_pending and center.distance_squared_to(soldier.position) <= SupportStatus.REACH * SupportStatus.REACH:
				soldier.hp = soldier.support.apply(skill, soldier.hp, soldier.max_hp, clock)

func _live_center(squad: Squad) -> Vector2:
	var best := INF
	var point := squad.center
	for soldier in squad.soldiers:
		if soldier.hp > 0 and not soldier.deployment_pending and not soldier.pursuit_assigned and soldier.position.distance_squared_to(squad.center) < best:
			best = soldier.position.distance_squared_to(squad.center)
			point = soldier.position
	return point

func front_position(origin: Vector2, fallback: Vector2, seek_ranged: bool = false) -> Vector2:
	var best := INF
	var position := fallback
	if individual.active:
		for roster in squads:
			if roster.team != 0:
				continue
			for unit in roster.soldiers:
				if unit.hp <= 0.0:
					continue
				var score := unit.position.distance_squared_to(origin)
				if unit.field_role == Role.SHIELD or unit.field_role == Role.KNIGHT:
					score = score + 560.0 ** 2 if seek_ranged else score * (0.72 if unit.field_role == Role.SHIELD else 1.0)
				if score < best:
					best = score
					position = unit.position
		return position
	for squad in squads:
		if squad.team == 0 and squad.count > 0:
			var distance := squad.center.distance_squared_to(origin)
			if seek_ranged:
				if squad.role == Role.SHIELD or squad.role == Role.KNIGHT:
					distance += 560.0 ** 2
			elif squad.role == Role.SHIELD:
				distance *= 0.72
			if distance < best:
				best = distance
				position = _live_center(squad)
	return position

func rally(player: Vector2) -> void:
	if rally_count > 0:
		for squad in squads:
			squad.rally_rank = -1
		rally_count = 0
		return
	var available: Array[Squad] = []
	for squad in squads:
		if squad.team == 0 and squad.count > 0 and squad.role != Role.KNIGHT and squad.center.distance_squared_to(player) <= RALLY_REACH * RALLY_REACH:
			available.append(squad)
	if available.is_empty():
		return
	rally_point = player
	_rally_heading = player.direction_to(nearest_threat(player))
	if _rally_heading == Vector2.ZERO:
		_rally_heading = Vector2.RIGHT
	available.sort_custom(func(a: Squad, b: Squad) -> bool:
		return a.center.distance_squared_to(player) < b.center.distance_squared_to(player))
	var ranks := PackedInt32Array()
	ranks.resize(Role.size())
	rally_count = mini(3, available.size())
	for i in rally_count:
		var squad := available[i]
		squad.rally_rank = ranks[squad.role]
		ranks[squad.role] += 1
	_shield_squads = ranks[Role.SHIELD]

func _rally_anchor(squad: Squad) -> Vector2:
	var along := 73.0 if squad.role == Role.SHIELD else -125.0
	var side := 0.0 if squad.role == Role.SHIELD else float([0.0, -115.0, 115.0][squad.rally_rank])
	return _within_field(rally_point + _rally_heading * along + _rally_heading.orthogonal() * side)

func nearest_threat(player: Vector2) -> Vector2:
	var nearest := INF
	var point := player + Vector2.RIGHT
	for squad in squads:
		if squad.team == 1 and squad.count > 0 and squad.center.distance_squared_to(player) < nearest:
			nearest = squad.center.distance_squared_to(player)
			point = squad.center
	return point

func _warn_volley(squad: Squad, target: Vector2) -> void:
	var mage := squad.role == Role.MAGE
	var warning := squad.volley_warning
	if warning == null or warning.cancelled or warning.released:
		warning = VolleyWarning.new(squad.team, squad.center, squad.volley_at, SoldierFire.lifetime(mage))
	else:
		warning.clear_rays()
		warning.source = squad.center
	for soldier in squad.soldiers:
		if soldier.pursuit_assigned or soldier.responding or not _ready_to_fire(soldier) or soldier.shot_ready_at > squad.volley_at + 0.0001:
			continue
		var aim := _volley_aim(squad, soldier, target)
		if not _within_attack_range(soldier, aim):
			continue
		var shot := SoldierFire.prepare(soldier, aim, mage, cover)
		if shot != null:
			SoldierFire.warn(warning, shot, mage, clock)
	squad.volley_warning = warning
	wards.watch(warning)

func _ready_to_fire(soldier: Soldier) -> bool:
	return soldier.hp > 0.0 and clock >= soldier.stun_until and clock >= soldier.blink_until and clock >= soldier.close_escape_until and soldier.mobile_warning == null and soldier.ward_points.is_empty() and soldier.evade_point == Vector2.ZERO

func _within_attack_range(soldier: Soldier, aim: Vector2) -> bool:
	return soldier.position.distance_squared_to(aim) <= RANGED_ATTACK_REACH ** 2

func _fire_volley(squad: Squad, target: Vector2, bullets: BulletField) -> void:
	var mage := squad.role == Role.MAGE
	var warning := squad.volley_warning
	if warning != null and not warning.cancelled and not warning.released:
		warning.clear_rays()
		warning.launch_at = clock
		warning.released = true
	else:
		warning = null
	for soldier in squad.soldiers:
		if soldier.pursuit_assigned or soldier.responding or not _ready_to_fire(soldier) or soldier.shot_ready_at > clock + 0.0001:
			continue
		if cover != null and (soldier.cover_slot >= 0 or soldier.firing_point != Vector2.ZERO):
			if not soldier.peeking or _exposed_to_volley(squad, soldier.position):
				continue
		var aim := _volley_aim(squad, soldier, target)
		if not _within_attack_range(soldier, aim):
			continue
		var shot := SoldierFire.prepare(soldier, aim, mage, cover)
		soldier.firing_blocked = shot == null and not soldier.position.is_equal_approx(aim)
		if shot != null:
			SoldierFire.launch(shot, mage, clock, bullets, warning)

func _is_screened(squad: Squad, point: Vector2, threat: Vector2) -> bool:
	if cover.screened(threat, point, squad.team):
		return true
	var line := squad if squad.role == Role.SHIELD else (squads[squad.escort] if squad.escort >= 0 else null)
	if line != null:
		for guard in line.soldiers:
			if guard.hp > 0.0 and FormationCover.faces_shot(guard.position, guard.guard_facing, threat, point):
				return true
	return false

func blink_obstacles() -> PackedVector3Array:
	var occupied := PackedVector3Array()
	for squad in squads:
		for soldier in squad.soldiers:
			if soldier.hp > 0.0 and not soldier.deployment_pending:
				occupied.append(Vector3(soldier.position.x, soldier.position.y, soldier.hit_radius))
	return occupied

func teleport(moving: Array, landing: PackedVector2Array, shift: Vector2) -> void:
	for i in moving.size():
		var soldier: Soldier = moving[i]
		wards.cancel(soldier)
		SoldierFire.cancel_mobile(soldier)
		soldier.travel.progress_at = -INF
		soldier.position = landing[i]
		soldier.previous = landing[i]
		soldier.velocity = Vector2.ZERO
		soldier.blink_until = clock + 1.7
		var healer: Soldier = clerics.reservations.get(soldier)
		if healer != null:
			clerics.clear_treatment(self, healer)
		if soldier.heal_patient != null:
			clerics.clear_treatment(self, soldier)
	for squad in squads:
		if squad.team != 0 or squad.count == 0:
			continue
		var moved := 0
		for soldier in squad.soldiers:
			if soldier in moving:
				moved += 1
				cover.release(soldier.cover_slot, soldier.get_instance_id())
				soldier.cover_slot = -1
		if moved == squad.count:
			squad.center = _within_field(squad.center + shift)
			if squad.fallback_point != Vector2.ZERO:
				squad.fallback_point = _within_field(squad.fallback_point + shift)
			for soldier in squad.soldiers:
				soldier.blink_until = clock
		if moved > 0:
			squad.next_plan = clock
			if squad.knight != null:
				squad.knight.interrupt()
				squad.knight.target = null

func hit_lightning(body: int, now: float) -> void:
	if body <= 0 or body > _body_owners.size() or _body_teams[body - 1] != 1:
		return
	stun_lightning(_body_owners[body - 1], now)

func stun_lightning(soldier: Soldier, now: float, duration := BattleSpells.LIGHTNING_STUN) -> void:
	if not soldier.can_be_targeted_by(0):
		return
	soldier.stun_until = maxf(soldier.stun_until, now + duration)
	SoldierFire.cancel_mobile(soldier)
	wards.cancel(soldier)
	if soldier.heal_patient != null:
		clerics.clear_treatment(self, soldier)
	var knight := squads[soldier.squad_index].knight
	if knight != null:
		knight.interrupt()

func _advance_golem(delta: float, boss: FieldBoss) -> void:
	if spells == null or spells.hp <= 0:
		return
	var targets := PackedVector2Array()
	var target_ids := PackedInt64Array()
	var owners: Array[Soldier] = []
	for squad in squads:
		if squad.team != 1 or squad.count == 0:
			continue
		for soldier in squad.soldiers:
			if soldier.can_be_targeted_by(0):
				targets.append(soldier.position)
				owners.append(soldier)
				target_ids.append(soldier.get_instance_id())
	if boss != null and boss.can_be_targeted_by(0):
		targets.append(boss.position)
		target_ids.append(boss.get_instance_id())
	var struck := spells.advance(delta, clock, cover, targets, target_ids)
	if struck == -1:
		return
	if struck == owners.size():
		boss.take_damage(BattleSpells.GOLEM_DAMAGE, clock)
	else:
		var victim := owners[struck]
		victim.take_damage(victim.support.remaining_damage(BattleSpells.GOLEM_DAMAGE, clock), clock)
		_mark_hit(victim, spells.facing, false, CombatEffects.now())

func _slot_offset(squad: Squad, soldier: Soldier) -> Vector2:
	return squad.facing * soldier.slot.x + squad.side * soldier.slot.y

func _rebuild_grid(build_targets := false, collect_roster := false) -> void:
	if not _motion_checked:
		_motion_checked = true
		if ClassDB.class_exists("ArmyQueries"):
			_motion_queries = ClassDB.instantiate("ArmyQueries") as RefCounted
			_campaign_motion_available = _motion_queries!=null and _motion_queries.has_method("campaign_steer_step")
	_grid.clear()
	_grid_pool_used = 0
	_campaign_living.clear()
	var allies: Array[CombatTarget] = []
	var enemies: Array[CombatTarget] = []
	for squad in squads:
		for soldier in squad.soldiers:
			if soldier.hp > 0.0 and soldier.active:
				if collect_roster and soldier.team >= 0 and soldier.team <= 1:
					_campaign_living.append(soldier)
				if build_targets and squad.count != 0:
					if squad.team == 0:
						allies.append(soldier)
					else:
						enemies.append(soldier)
				soldier.previous = soldier.position
				var cell := _cell(soldier.position)
				if not _grid.has(cell):
					if _grid_pool_used == _grid_pool.size():
						_grid_pool.append([])
					var bucket := _grid_pool[_grid_pool_used]
					_grid_pool_used += 1
					bucket.clear()
					_grid[cell] = bucket
				_grid[cell].append(soldier)
	if build_targets:
		if player_target != null and player_target.active and player_target.hp > 0.0:
			allies.append(player_target)
		if spells != null and spells.hp > 0.0:
			allies.append(spells.golem_target)
		if boss_target != null and boss_target.active and boss_target.hp > 0.0:
			if boss_target.team == 0:
				allies.append(boss_target)
			else:
				enemies.append(boss_target)
		_ai_targets[0] = allies
		_ai_targets[1] = enemies

# Stable opposite directions for coincident centers; no RNG and no extra
# all-pairs pass. Cache results using the existing eight steering groups.
func _crowd_separation(soldier: Soldier) -> Vector2:
	var push := Vector2.ZERO
	var strongest := Vector2.ZERO
	var strongest_sq := 0.0
	var budget := CROWD_QUERY_BUDGET
	var cell := _cell(soldier.previous)
	var identity := soldier.squad_index*4099+soldier.formation_index
	for offset in CROWD_NEIGHBOR_CELLS:
		var key: Vector2i = cell+offset
		if not _grid.has(key):
			continue
		var bucket: Array = _grid[key]
		var size := bucket.size()
		if size == 0:
			continue
		# Rotate the sampled window in dense cells so a fixed prefix cannot
		# starve later units. Candidate visits, not just successful hits, are capped.
		var visits := mini(budget,mini(CROWD_BUCKET_BUDGET,size))
		var start := posmod(identity+floori(float(_tick)/STEERING_GROUPS)*7,size) if size>CROWD_BUCKET_BUDGET else 0
		for k in visits:
			var other: Soldier = bucket[(start+k)%size]
			if other == soldier or other.team != soldier.team or other.hp<=0.0 or not other.active or other.deployment_pending:
				continue
			var gap := soldier.position-other.previous
			var desired := soldier.personal_space+other.personal_space
			var d2 := gap.length_squared()
			if d2 >= desired*desired:
				continue
			var correction: Vector2
			if d2 <= 0.0001:
				var other_id := other.squad_index*4099+other.formation_index
				var axis := Vector2.from_angle(float(posmod(mini(identity,other_id)*31+maxi(identity,other_id)*17,16))*TAU/16.0)
				correction = axis*desired*(1.0 if identity<other_id else -1.0)
			else:
				var length := sqrt(d2)
				correction = gap*((desired-length)/length)
			push += correction
			var strength := correction.length_squared()
			if strength > strongest_sq:
				strongest_sq = strength
				strongest = correction
		budget -= visits
		if budget <= 0:
			# Prefer a strong local correction if opposing forces cancel.
			return (strongest if strongest_sq>100.0 and push.length_squared()<strongest_sq*0.16 else push).limit_length(CROWD_PUSH_LIMIT)
	return (strongest if strongest_sq>100.0 and push.length_squared()<strongest_sq*0.16 else push).limit_length(CROWD_PUSH_LIMIT)

func _release_crowd_post(unit: Soldier) -> void:
	if unit.crowd_post.is_finite() and _crowd_posts.get(unit.crowd_post_key) == unit:
		_crowd_posts.erase(unit.crowd_post_key)
	unit.crowd_post = Vector2.INF
	unit.crowd_post_until = -INF

func _crowd_post_key(team: int, point: Vector2) -> Vector3i:
	return Vector3i(floori(point.x/CROWD_POST_CELL),floori(point.y/CROWD_POST_CELL),team)

func _crowd_post_free(unit: Soldier, key: Vector3i) -> bool:
	var owner: Soldier = _crowd_posts.get(key)
	return owner == null or owner == unit or owner.hp<=0.0 or not owner.active or owner.deployment_pending or (owner.crowd_post_until<clock and owner.position.distance_squared_to(owner.crowd_post)>24.0**2)

func _claim_crowd_post(unit: Soldier, key: Vector3i, point: Vector2) -> Vector2:
	_crowd_posts[key] = unit
	unit.crowd_post_key = key
	unit.crowd_post = point
	unit.crowd_post_until = clock+CROWD_POST_LEASE
	return point

func set_crowd_spacing(enabled: bool) -> void:
	if crowd_spacing == enabled:
		return
	crowd_spacing = enabled
	_crowd_posts.clear()
	for squad in squads:
		for unit in squad.soldiers:
			unit.crowd_post = Vector2.INF
			unit.crowd_post_until = -INF
			unit.push = Vector2.ZERO
			unit.personal_plan_at = minf(unit.personal_plan_at,clock+float(unit.steering_group)*0.025)
			if unit.skeleton != null:
				unit.skeleton._next_plan = minf(unit.skeleton._next_plan,clock+float(unit.steering_group)*0.025)

# Called only during existing ranged replans. Fixed candidate count, no
# pathfinding per candidate. Existing navigation and rear safety still own travel.
func reserve_ranged_post(unit: Soldier, desired: Vector2, target: CombatTarget, forward: Vector2, reach: float) -> Vector2:
	if unit.crowd_post.is_finite() and unit.crowd_post.distance_squared_to(desired)<20.0**2 and _crowd_posts.get(unit.crowd_post_key)==unit and unit.crowd_post.distance_squared_to(target.position)<=reach*reach:
		unit.crowd_post_until = clock+CROWD_POST_LEASE
		return unit.crowd_post
	_release_crowd_post(unit)
	var side := forward.orthogonal()*CROWD_POST_CELL*(1.0 if (unit.squad_index+unit.formation_index)%2==0 else -1.0)
	# First lateral row, then a second row behind it. No unbounded search.
	for step in 10:
		var slot := step%5
		var shift := 0.0 if slot==0 else float(ceili(slot*0.5))*(1.0 if slot%2==1 else -1.0)
		var point := _within_field(desired+side*shift-forward*CROWD_POST_CELL*(1.0 if step>=5 else 0.0))
		if unit.personal_move_bounds.has_area() and not unit.personal_move_bounds.has_point(point):
			continue
		var key := _crowd_post_key(unit.team,point)
		if not _crowd_post_free(unit,key):
			continue
		if step!=0:
			if point.distance_squared_to(target.position)>reach*reach or unit.travel.avoids(point,clock):
				continue
			if cover!=null and (not cover.clear_travel(unit.position,point,unit.movement_clearance) or cover.firing_obstacle(point,target.position)>=0):
				continue
		return _claim_crowd_post(unit,key,point)
	return unit.position if unit.push.length_squared()>100.0 else desired

# Shared reservations are a preference, never permission to attack.
# A full ring falls back to the established map-aware melee planner.
func reserve_melee_post(unit: Soldier, target: CombatTarget, outward: Vector2, radius: float) -> Vector2:
	_release_crowd_post(unit)
	var angles := [0,1,-1,2,-2,3,-3,4]
	# Do not send a melee unit on a long detour merely for spacing.
	var direct := target.position+outward*radius
	var max_travel := unit.position.distance_to(direct)+64.0
	var max_travel_sq := max_travel*max_travel
	for offset in angles:
		var point := target.position+outward.rotated(float(offset)*TAU/8.0)*radius
		if not _within_field(point).is_equal_approx(point) or unit.position.distance_squared_to(point)>max_travel_sq:
			continue
		var key := _crowd_post_key(unit.team,point)
		if not _crowd_post_free(unit,key):
			continue
		if cover!=null and cover.screened(point,target.position,target.team):
			continue
		return _claim_crowd_post(unit,key,point)
	return Vector2.INF

func _update_steering(soldier: Soldier) -> void:
	if crowd_spacing:
		soldier.push = _crowd_separation(soldier)
		return
	var push := Vector2.ZERO
	var native := use_native_steering and _motion_queries != null
	_neighbor_points.clear()
	var cell := _cell(soldier.position)
	for y in range(-1, 2):
		for x in range(-1, 2):
			var coordinate := cell + Vector2i(x, y)
			if not _grid.has(coordinate):
				continue
			for other: Soldier in _grid[coordinate]:
				if other == soldier or other.hp <= 0.0:
					continue
				if native:
					_neighbor_points.append(other.previous)
					continue
				var gap := soldier.position - other.previous
				var distance := gap.length_squared()
				if distance > 0.01 and distance < 29.0 * 29.0:
					var length := sqrt(distance)
					push += gap / length * (29.0 - length)
	if native:
		soldier.push = _motion_queries.separation(soldier.position,_neighbor_points)
	else:
		soldier.push = push.limit_length(36.0)

func _cell(point: Vector2) -> Vector2i:
	return Vector2i(point / GRID_SIZE)

func _within_field(point: Vector2) -> Vector2:
	return point.clamp(field.position + Vector2.ONE * 24, field.end - Vector2.ONE * 24)

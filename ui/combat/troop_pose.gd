class_name TroopPose
extends RefCounted

# Non-null only during the arena's scoped plain-body pass.
static var body_batch: RefCounted
static var retained_skeleton_pose := false
static var retained_skeleton_mesh := false
static var _capture_body := false
static var _suppress_body := false
static var _captured: Array = []

# Only plain skeleton/shield/ranged bodies use this route. The normal
# animation code supplies exact atlas cells, transforms and texture sampling.
# Other roles and all effects remain on the original drawing path.
static func capture_plain_body(squad: BattalionBattle.Squad, soldier: BattalionBattle.Soldier, point: Vector2, clock: float, now: float) -> Array:
	var hit := _hit_strength(soldier,now)
	var shifted := _hit_position(soldier,point,hit)
	if squad.role == BattalionBattle.Role.SKELETON:
		if not soldier.undead:return []
		var frame := SkeletonPose.live_frame(soldier,shifted,clock,hit)
		return [SkeletonPose.ATLAS,SkeletonPose.BODY,frame[1],frame[0],frame[2]]
	if squad.role not in [BattalionBattle.Role.SHIELD,BattalionBattle.Role.RANGED,BattalionBattle.Role.MAGE,BattalionBattle.Role.CLERIC]:
		return []
	if squad.role != BattalionBattle.Role.SHIELD and not soldier.undead and soldier.team != 1:
		return []
	_captured = []
	var previous_batch := body_batch
	body_batch = null
	_capture_body = true
	var color := BattalionBattle.ALLY_COLOR if squad.team == 0 else BattalionBattle.ENEMY_COLOR
	_draw_formation_body(null,squad,soldier,shifted,color,clock,hit,true)
	_capture_body = false
	body_batch = previous_batch
	return _captured

static func submit_sprite(canvas: CanvasItem, atlas: Texture2D, body: Rect2, region: Rect2, transform: Transform2D, ink: Color) -> void:
	if _capture_body:
		_captured = [atlas,body,region,transform,ink]
		return
	if _suppress_body:
		return
	if body_batch != null:
		body_batch.add_sprite(canvas,atlas,body,region,transform,ink)
		return
	if body_batch != null:
		body_batch.flush(canvas)
	canvas.draw_set_transform_matrix(transform)
	canvas.draw_texture_rect_region(atlas,body,region,ink)
	canvas.draw_set_transform_matrix(Transform2D.IDENTITY)

const ContactShadow := preload("res://ui/combat/contact_shadow.gd")
const MINIATURE_ATLAS := preload("res://art/units/troops/miniature_atlas.webp")
const MINIATURE_REGION := Vector2(112, 80)
const BODY_SCALE := 1.25
const MINIATURE_BODY := Rect2(-23 * BODY_SCALE, -20 * BODY_SCALE, 56 * BODY_SCALE, 40 * BODY_SCALE)
const ALLY_FOOT_RING := Color("#71c9abbf")
const ENEMY_FOOT_RING := Color("#e87984bf")
const RING_FLATTEN := 0.49
const ENEMY_RING_GAP := 0.23
const STATUS_OFFSET := BarrierCastFx.TIMER_OFFSET - Vector2(0, 4)
const SHIELD_ATLAS := preload("res://art/units/troops/shield_infantry_atlas.webp")
const SKELETON_SHIELD_ATLAS := preload("res://art/units/troops/skeleton_shield_atlas.webp")
const DIRECTIONAL_CELL := Vector2(128, 128)
const DIRECTIONAL_RECT := Rect2(-27, -27, 54, 54)
const DIRECTIONAL_FACINGS := [2, 1, 0, 1, 2, 3, 4, 3]
const SHIELD_POSE_COUNT := 4
const SHIELD_READY_ROW := 0
const SHIELD_LEFT_STEP_ROW := 1
const SHIELD_RIGHT_STEP_ROW := 2
const SHIELD_BRACE_ROW := 3
const ROYAL_ARCHER_ATLAS := preload("res://art/units/troops/royal_archer_atlas.webp")
const SKELETON_ARCHER_ATLAS := preload("res://art/units/troops/skeleton_archer_atlas.webp")
enum ArcherPose { IDLE, STEP_LEFT, STEP_RIGHT, DRAW, FULL_DRAW, RELEASE }
const ARCHER_IDLE_ROW := 2
const ARCHER_RELEASE_ROW := 6
const ARCHER_POWER_OFFSET := 6
const MAGE_ROW := 14
const ROYAL_MAGE_ATLAS := preload("res://art/units/troops/royal_mage_atlas.webp")
const SKELETON_MAGE_ATLAS := preload("res://art/units/troops/skeleton_mage_atlas.webp")
enum MagePose { IDLE, STEP_LEFT, STEP_RIGHT, CHARGE, RELEASE, WARD }
# Atlas pixel centers for the crystals in CHARGE and RELEASE, and the palm in WARD.
const MAGE_ATTACK_TIPS := [
	[Vector2(45.3, 66.3), Vector2(65.1, 72.9), Vector2(91.3, 62.7), Vector2(98.6, 54.6), Vector2(94.1, 49.9)],
	[Vector2(50.5, 91.6), Vector2(80.6, 88.9), Vector2(100.9, 68.6), Vector2(105.0, 48.0), Vector2(95.0, 40.6)],
]
const MAGE_WARD_HAND := [
	Vector2(88.7, 68.9), Vector2(91.4, 61.5), Vector2(94.1, 59.5), Vector2(94.6, 54.0), Vector2(35.1, 58.0),
]
const SKELETON_MAGE_ATTACK_TIPS := [
	[Vector2(49.2, 52.6), Vector2(65.3, 59.8), Vector2(97.1, 50.0), Vector2(98.9, 45.8), Vector2(94.4, 38.8)],
	[Vector2(66.0, 84.8), Vector2(105.5, 68.4), Vector2(109.9, 65.4), Vector2(108.2, 57.8), Vector2(104.6, 51.4)],
]
const SKELETON_MAGE_WARD_HAND := [
	Vector2(93.8, 64.8), Vector2(98.9, 61.4), Vector2(90.5, 61.6), Vector2(98.1, 61.8), Vector2(101.8, 63.8),
]
const CLERIC_ROW := 15
const ROYAL_CLERIC_ATLAS := preload("res://art/units/troops/royal_cleric_atlas.webp")
const SKELETON_CLERIC_ATLAS := preload("res://art/units/troops/skeleton_cleric_atlas.webp")
enum ClericPose { IDLE, STEP_LEFT, STEP_RIGHT, RAISE, HEAL }
const SKELETON_CLERIC_LANTERNS := [
	[Vector2(96.0, 32.4), Vector2(97.5, 33.0), Vector2(101.6, 33.0), Vector2(92.5, 28.5), Vector2(36.9, 29.3)],
	[Vector2(95.8, 61.5), Vector2(104.9, 60.0), Vector2(106.4, 56.3), Vector2(109.2, 49.5), Vector2(30.9, 48.1)],
]
# Amber gem centers in each atlas cell, indexed by ClericPose and facing column.
const CLERIC_STAFF_TIPS := [
	[Vector2(85.1, 41.4), Vector2(90.6, 41.5), Vector2(96.4, 40.3), Vector2(92.8, 37.2), Vector2(32.6, 31.5)],
	[Vector2(84.5, 42.4), Vector2(91.1, 41.1), Vector2(96.5, 40.6), Vector2(95.7, 36.6), Vector2(33.3, 33.1)],
	[Vector2(84.5, 40.5), Vector2(93.2, 42.0), Vector2(98.4, 39.5), Vector2(94.0, 35.4), Vector2(32.3, 31.3)],
	[Vector2(96.6, 53.0), Vector2(95.9, 45.8), Vector2(103.5, 41.2), Vector2(90.5, 33.1), Vector2(29.8, 23.8)],
	[Vector2(100.7, 70.9), Vector2(107.2, 57.0), Vector2(110.7, 54.9), Vector2(104.7, 33.6), Vector2(46.7, 18.4)],
]

static func draw(canvas: CanvasItem, squad: BattalionBattle.Squad, soldier: BattalionBattle.Soldier, position: Vector2, color: Color, clock: float, now: float, miniatures: bool, draw_ring := true) -> void:
	if miniatures and draw_ring:
		_draw_soldier_ring(canvas, soldier, position, squad.role)
	var hit := _hit_strength(soldier, now)
	var point := _hit_position(soldier, position, hit)
	if clock < soldier.stun_until:
		BattleSpells.draw_stun(canvas, point, clock)
	if soldier.pursuit_assigned:
		var marker := point + Vector2(0.0, 25.0)
		canvas.draw_line(marker - Vector2(5.0, 0.0), marker + Vector2(5.0, 0.0), Color("#ffc577"), 2.5)
	match squad.role:
		BattalionBattle.Role.GIANT_SKELETON:
			GiantSkeletonPose.draw(canvas, soldier, point, clock, hit,body_batch)
		BattalionBattle.Role.SKELETON, BattalionBattle.Role.WARRIOR:
			if not soldier.undead:
				_draw_swordsman(canvas,soldier,point,clock,hit)
			elif squad.role == BattalionBattle.Role.WARRIOR:
				SkeletonPose.draw(canvas, soldier, point, clock, hit)
			elif retained_skeleton_pose and body_batch == null:
				SkeletonPose.draw_retained(canvas,soldier,point,clock,hit,retained_skeleton_mesh)
			else:
				SkeletonPose.draw(canvas, soldier, point, clock, hit,body_batch)
		_:
			_draw_formation_body(canvas, squad, soldier, point, color, clock, hit, miniatures)
	if clock - soldier.cleric_heal_at < 0.48:
		if body_batch != null:
			body_batch.flush(canvas)
		_draw_heal_burst(canvas, point, clock - soldier.cleric_heal_at)
	if soldier.support.shielded(clock) or clock < soldier.support.absorb_flash_until or clock < soldier.support.heal_until or clock < soldier.support.power_until:
		soldier.support.draw_on(canvas, point, 20.0 if miniatures else 17.0, clock)

# Effects on each stable soldier slot bracket its native body, preserving
# the original ordering rather than drawing all effects on top of all troops.
static func draw_unified_pre(canvas: CanvasItem, squad: BattalionBattle.Squad, soldier: BattalionBattle.Soldier, position: Vector2, clock: float, now: float, draw_ring: bool) -> void:
	if draw_ring:
		_draw_soldier_ring(canvas,soldier,position,squad.role)
	var point := _hit_position(soldier,position,_hit_strength(soldier,now))
	if clock < soldier.stun_until:
		BattleSpells.draw_stun(canvas,point,clock)
	if soldier.pursuit_assigned:
		var marker := point + Vector2(0.0,25.0)
		canvas.draw_line(marker-Vector2(5.0,0.0),marker+Vector2(5.0,0.0),Color("#ffc577"),2.5)
	if squad.role == BattalionBattle.Role.MAGE and not soldier.undead:
		canvas.draw_arc(point,18.0,0,TAU,18,Color("#d9a9ff80"),1.6,true)

static func draw_unified_post(canvas: CanvasItem, squad: BattalionBattle.Squad, soldier: BattalionBattle.Soldier, position: Vector2, clock: float, now: float) -> void:
	var hit := _hit_strength(soldier,now)
	var point := _hit_position(soldier,position,hit)
	if squad.role in [BattalionBattle.Role.MAGE,BattalionBattle.Role.CLERIC]:
		# Reuse original spell sockets, cooldowns, and effects; skip only the
		# already-rendered body and the royal mage's preceding aura.
		_suppress_body = true
		var color := BattalionBattle.ALLY_COLOR if squad.team == 0 else BattalionBattle.ENEMY_COLOR
		_draw_formation_body(canvas,squad,soldier,point,color,clock,hit,true)
		_suppress_body = false
	if clock-soldier.cleric_heal_at < 0.48:
		_draw_heal_burst(canvas,point,clock-soldier.cleric_heal_at)
	if soldier.support.shielded(clock) or clock < soldier.support.absorb_flash_until or clock < soldier.support.heal_until or clock < soldier.support.power_until:
		soldier.support.draw_on(canvas,point,20.0,clock)

# Temporary human sword infantry uses the approved human knight body and a
# shorter blade, until a distinct authored infantry atlas is available.
static func _draw_swordsman(canvas: CanvasItem, soldier: BattalionBattle.Soldier, point: Vector2, clock: float, hit: float) -> void:
	if body_batch != null:body_batch.flush(canvas)
	var facing: Vector2=soldier.skeleton.facing
	var row:=2 if soldier.skeleton.swing_at!=-INF or clock<soldier.skeleton.strike_until else (int(clock*5.0)%2 if soldier.position.distance_squared_to(soldier.previous)>0.1 else 0)
	var sector:=posmod(roundi(facing.angle()/(PI*0.25)),8)
	var column: int=KnightPose.COLUMNS[sector]
	var mirror: float=-1.0 if sector in [3,4,5] else 1.0
	var lean: float=-0.14 if sector==5 else (0.14 if sector==7 else 0.0)
	var transform:=Transform2D(lean,Vector2(mirror,1.0)*0.73,0.0,point)
	var brightness:=1.0+hit*0.4
	canvas.draw_set_transform_matrix(transform)
	canvas.draw_texture_rect_region(KnightPose.ATLAS,KnightPose.BODY,Rect2(Vector2(column,row+(4 if soldier.team==0 else 0))*KnightPose.CELL,KnightPose.CELL),Color(brightness,brightness,brightness))
	canvas.draw_set_transform_matrix(Transform2D.IDENTITY)
	var hand: Vector2=transform*KnightPose.GRIP[row][column]
	var axis:=facing.rotated(-0.8 if soldier.skeleton.swing_at!=-INF else (0.85 if clock<soldier.skeleton.strike_until else 0.42))
	canvas.draw_line(hand-axis*4.0,hand+axis*2.0,Color("#7d5040"),3.0,true)
	canvas.draw_line(hand,hand+axis*24.0,Color("#e0e6f0"),3.0,true)
	canvas.draw_line(hand,hand+axis*24.0,Color("#fff9e5"),1.0,true)
	canvas.draw_line(hand-axis.orthogonal()*3.5,hand+axis.orthogonal()*3.5,Color("#ffc76b"),2.0,true)

static func _draw_formation_body(canvas: CanvasItem, squad: BattalionBattle.Squad, soldier: BattalionBattle.Soldier,
		point: Vector2, color: Color, clock: float, hit: float, miniatures: bool) -> void:
	var ink := color.lerp(Color.WHITE, hit * 0.84)
	var powered := soldier.support.attack_bonus(clock) > 0.0
	var power_color: Color = SupportStatus.COLORS[SupportStatus.Skill.POWER]
	var facing := squad.facing
	if soldier.pursuit_heading != Vector2.ZERO and squad.role != BattalionBattle.Role.KNIGHT:
		facing = soldier.pursuit_heading
	var glance := 0.0
	if squad.state == BattalionBattle.State.WATCH:
		var phase := clock * 0.93 + soldier.formation_index * 1.17 + soldier.squad_index * 0.81
		var turn := sin(phase)
		glance = turn * turn * turn * 0.14
		facing = facing.rotated(glance)
	if soldier.ranged_facing != Vector2.ZERO:
		facing = soldier.ranged_facing
	var formation_aim := not soldier.pursuit_assigned and squad.state == BattalionBattle.State.AIM and not soldier.firing_blocked and (soldier.cover_slot < 0 or soldier.peeking)
	var pursuit_aim := soldier.pursuit_assigned and soldier.responding
	var planted_aim := soldier.evade_point == Vector2.ZERO and (soldier.lead_aim != Vector2.INF or formation_aim or pursuit_aim)
	var about_to_release := clock >= soldier.stun_until and soldier.ward_points.is_empty() and (soldier.mobile_warning != null or planted_aim)
	var fire_time := soldier.response_fire_at if soldier.responding or soldier.mobile_warning != null else squad.volley_at
	var recoil := clampf((soldier.shot_flash_until - clock) / 0.12, 0.0, 1.0)
	var locked := soldier.attack_direction
	if locked == Vector2.ZERO:
		locked = facing
	match squad.role:
		BattalionBattle.Role.SHIELD:
			var front := soldier.guard_facing if soldier.guard_facing != Vector2.ZERO else facing.rotated(-glance)
			if miniatures:
				_draw_shield(canvas, soldier, point, front, clock, hit)
			else:
				canvas.draw_rect(Rect2(point - Vector2.ONE * 10, Vector2.ONE * 20), ink.darkened(0.27))
				var side := front.orthogonal() * 17.0
				var guard := point + front * (13.0 - hit * 4.0)
				canvas.draw_line(guard - side, guard + side, Color("#fff2b5").lerp(ink, 1.0 - hit), 4.0, true)
		BattalionBattle.Role.RANGED:
			var front := locked if about_to_release or recoil > 0.0 else facing
			var pull := clampf(1.0 - (fire_time - clock) / BattalionBattle.windup(squad.role), 0.0, 1.0) if about_to_release else 0.0
			if miniatures and (soldier.undead or soldier.team == 1):
				var aiming := about_to_release and not soldier.firing_blocked
				_draw_archer(canvas, soldier, point, locked if aiming or recoil > 0.0 else facing, clock, aiming, pull, recoil, hit)
			elif miniatures:
				var row := ARCHER_IDLE_ROW
				if about_to_release:
					row += clampi(roundi(pull * 3.0), 1, 3)
				elif recoil > 0.0:
					row = ARCHER_RELEASE_ROW + int(recoil >= 0.7)
				if powered:
					row += ARCHER_POWER_OFFSET
				_draw_miniature(canvas, soldier, point, front, clock, row, hit)
			else:
				canvas.draw_circle(point, 8.0, ink)
				var start := front.angle() - 1.0
				var bow := point + front * (12.0 - recoil * 4.0)
				canvas.draw_arc(bow, 11.0, start, start + 2.0, 12, power_color if powered else Color("#e2bb82"), 2.6, true)
				var string := bow + front * (6.0 - pull * 11.0)
				canvas.draw_polyline(PackedVector2Array([bow + Vector2.from_angle(start) * 11, string, bow + Vector2.from_angle(start + 2.0) * 11]), Color("#f7edcf"), 1.2, true)
				if about_to_release:
					canvas.draw_line(string, bow + front * 17.0, Color.WHITE, 1.6, true)
		BattalionBattle.Role.MAGE:
			var casting_ward := not soldier.ward_points.is_empty()
			if miniatures and (soldier.team == 1 or soldier.undead):
				if body_batch != null and (not soldier.undead or casting_ward or about_to_release or recoil > 0.0 or clock < soldier.ward_ready or (soldier.ward_ready > 0.0 and clock-soldier.ward_ready < BarrierCastFx.READY_FLASH_TIME)):
					body_batch.flush(canvas)
				_draw_painted_mage(canvas, soldier, point, facing, locked, clock, fire_time, about_to_release, recoil, hit)
				if body_batch != null:
					body_batch.flush(canvas)
			else:
				if miniatures:
					var front := locked if about_to_release or recoil > 0.0 else facing
					if casting_ward:
						front = point.direction_to(soldier.ward_points[soldier.ward_points.size() >> 1])
					_draw_miniature(canvas, soldier, point, front, clock, MAGE_ROW, hit)
				else:
					canvas.draw_colored_polygon(PackedVector2Array([point + Vector2.UP * 12, point + Vector2.RIGHT * 10, point + Vector2.DOWN * 12, point + Vector2.LEFT * 10]), ink)
				if body_batch != null:
					body_batch.flush(canvas)
				canvas.draw_arc(point, 18.0 if miniatures else 15.0, 0, TAU, 18, Color("#d9a9ff"), 2.0, true)
				if casting_ward:
					var arc := soldier.ward_points
					var glow := BarrierCastFx.ward_ink(squad.team)
					var progress := clampf((clock - soldier.ward_cast_at) / WardPlanner.WINDUP, 0.0, 1.0)
					var origin := point if soldier.pursuit_assigned else soldier.ward_cast_origin
					BarrierCastFx.draw_seed(canvas, origin, arc[arc.size() >> 1], progress, glow)
				elif about_to_release or recoil > 0.0:
					var charge := clampf(1.0 - (fire_time - clock) / BattalionBattle.windup(squad.role), 0.0, 1.0) if about_to_release else recoil
					_draw_mage_attack(canvas, point + locked * 29.0, clock, charge, power_color if powered else Color("#e0b3ff"))
			if not _capture_body:
				_draw_ward_timer(canvas, soldier, point, clock)

		BattalionBattle.Role.CLERIC:
			if body_batch != null:
				body_batch.flush(canvas)
			if soldier.undead:
				_draw_grave_priest(canvas, squad, soldier, point, clock, hit)
			else:
				var royal := miniatures and soldier.team == 1
				var head: Vector2
				if royal:
					head = _royal_cleric_staff(squad, soldier, point, clock, hit, canvas)
				else:
					head = cleric_staff(point, squad, soldier)
					if miniatures:
						var patient := soldier.heal_patient
						var front := point.direction_to(patient.position) if soldier.heal_at >= 0.0 and patient != null and patient != soldier else facing
						_draw_miniature(canvas, soldier, point, front, clock, CLERIC_ROW, hit)
					else:
						canvas.draw_colored_polygon(PackedVector2Array([point + Vector2(-5, -13), point + Vector2(5, -13), point + Vector2(9, 12), point + Vector2(-9, 12)]), ink.darkened(0.1))
						canvas.draw_line(point + Vector2(0, -7), point + Vector2(0, 9), ink.lightened(0.35), 2.5, true)
					canvas.draw_line(head + Vector2(0, 29), head, Color("#e3cda1"), 3, true)
				if body_batch != null:
					body_batch.flush(canvas)
				if not _capture_body:
					_draw_cleric_status(canvas, soldier, head, point, clock, royal)

		BattalionBattle.Role.KNIGHT:
			if body_batch != null:
				body_batch.flush(canvas)
			squad.knight.draw(canvas, point, facing, ink, clock, soldier, hit,body_batch)


static func draw_undead_rise(canvas: CanvasItem, role: int, point: Vector2, facing: Vector2, progress: float, draw_fx := true, player_raised := false) -> void:
	if draw_fx:
		ResurrectionFx.draw_rise(canvas, point, progress)
	var atlas: Texture2D
	match role:
		BattalionBattle.Role.SHIELD:
			atlas = SKELETON_SHIELD_ATLAS
		BattalionBattle.Role.RANGED:
			atlas = SKELETON_ARCHER_ATLAS
		BattalionBattle.Role.MAGE:
			atlas = SKELETON_MAGE_ATLAS
		BattalionBattle.Role.CLERIC:
			atlas = SKELETON_CLERIC_ATLAS
		_:
			return
	var rise := smoothstep(0.0, 1.0, progress)
	if rise <= 0.01:
		return
	var angle := facing.angle()
	var sector := _directional_sector(angle)
	var region := Rect2(Vector2(DIRECTIONAL_FACINGS[sector], 0.0) * DIRECTIONAL_CELL,
		DIRECTIONAL_CELL * Vector2(1.0, rise))
	var size := DIRECTIONAL_RECT.size * Vector2(1.0, rise)
	var ground := lerpf(9.0, DIRECTIONAL_RECT.end.y, rise * rise)
	var rect := Rect2(Vector2(DIRECTIONAL_RECT.position.x, ground - size.y), size)
	canvas.draw_set_transform_matrix(_directional_transform(point, angle, sector))
	var opacity := smoothstep(0.0, 0.55, progress)
	if player_raised:
		opacity *= ResurrectionFx.player_rise_opacity(progress)
	canvas.draw_texture_rect_region(atlas, rect, region, Color(1.0, 1.0, 1.0, opacity))
	canvas.draw_set_transform_matrix(Transform2D.IDENTITY)

static func team_ring_foot_offset(soldier: BattalionBattle.Soldier, role: int) -> float:
	return GiantSkeletonPose.FOOT_OFFSET if role == BattalionBattle.Role.GIANT_SKELETON else (10.0 if soldier.skeleton != null else 12.0)

static func _draw_soldier_ring(canvas: CanvasItem, soldier: BattalionBattle.Soldier, point: Vector2, role: int) -> void:
	var foot := point + Vector2.DOWN * team_ring_foot_offset(soldier, role)
	var radius := soldier.hit_radius + 1.5
	ContactShadow.draw(canvas,foot,ContactShadow.TROOP_SCALE*Vector2(radius,radius*RING_FLATTEN),ContactShadow.TROOP_ALPHA)
	draw_team_ring(canvas,foot,radius,soldier.team == 0)

static func draw_team_ring(canvas: CanvasItem, center: Vector2, radius: float, allied: bool) -> void:
	canvas.draw_set_transform(center, 0.0, Vector2(1.0, RING_FLATTEN))
	if allied:
		canvas.draw_arc(Vector2.ZERO, radius, 0.0, TAU, 24, ALLY_FOOT_RING, 2.6, true)
	else:
		canvas.draw_arc(Vector2.ZERO, radius, ENEMY_RING_GAP, PI - ENEMY_RING_GAP, 12, ENEMY_FOOT_RING, 2.6, true)
		canvas.draw_arc(Vector2.ZERO, radius, PI + ENEMY_RING_GAP, TAU - ENEMY_RING_GAP, 12, ENEMY_FOOT_RING, 2.6, true)
	canvas.draw_set_transform_matrix(Transform2D.IDENTITY)

static func _draw_shield(canvas: CanvasItem, soldier: BattalionBattle.Soldier, point: Vector2, front: Vector2, clock: float, hit: float) -> void:
	var row := SHIELD_READY_ROW
	var stride := 0.0
	var moving := soldier.velocity.length_squared() > 16.0 ** 2 and clock >= soldier.stun_until
	if moving:
		var phase := sin(clock * 18.0 + soldier.formation_index * 1.7 + soldier.squad_index)
		if soldier.velocity.dot(front) < 0.0:
			phase = -phase
		if phase > 0.35:
			row = SHIELD_LEFT_STEP_ROW
		elif phase < -0.35:
			row = SHIELD_RIGHT_STEP_ROW
		stride = absf(phase) * 1.1
	if soldier.shield_hit and hit > 0.30:
		row = SHIELD_BRACE_ROW
		stride = 0.0

	var brightness := 1.0 + hit * (0.22 if soldier.shield_hit else 0.48)
	var atlas := SKELETON_SHIELD_ATLAS if soldier.undead else SHIELD_ATLAS
	var atlas_row := row if soldier.undead else soldier.team * SHIELD_POSE_COUNT + row
	_draw_directional_miniature(canvas, atlas, point - Vector2(0, stride), front, atlas_row, brightness)

static func _draw_archer(canvas: CanvasItem, soldier: BattalionBattle.Soldier, point: Vector2,
		front: Vector2, clock: float, aiming: bool, pull: float, recoil: float, hit: float) -> void:
	var row := ArcherPose.IDLE
	var stride := 0.0
	if clock >= soldier.stun_until:
		if soldier.velocity.length_squared() > 16.0 ** 2:
			var phase := sin(clock * 18.0 + soldier.formation_index * 1.7 + soldier.squad_index)
			if soldier.velocity.dot(front) < 0.0:
				phase = -phase
			if phase > 0.35:
				row = ArcherPose.STEP_LEFT
			elif phase < -0.35:
				row = ArcherPose.STEP_RIGHT
			stride = absf(phase) * 1.1
		if recoil > 0.0:
			row = ArcherPose.RELEASE
		elif aiming:
			row = ArcherPose.FULL_DRAW if pull >= 0.66 else ArcherPose.DRAW
	var atlas := SKELETON_ARCHER_ATLAS if soldier.undead else ROYAL_ARCHER_ATLAS
	_draw_directional_miniature(canvas, atlas, point - Vector2(0, stride), front, row, 1.0 + hit * 0.55)

static func _draw_directional_miniature(canvas: CanvasItem, atlas: Texture2D, point: Vector2,
		front: Vector2, row: int, brightness: float) -> void:
	var facing_angle := front.angle()
	var sector := _directional_sector(facing_angle)
	_draw_directional_cell(canvas, atlas, _directional_transform(point, facing_angle, sector),
		DIRECTIONAL_FACINGS[sector], row, brightness)

static func _directional_sector(angle: float) -> int:
	return posmod(roundi(angle / (PI / 4.0)), DIRECTIONAL_FACINGS.size())

static func _directional_transform(point: Vector2, angle: float, sector: int) -> Transform2D:
	var mirror := -1.0 if sector >= 3 and sector <= 5 else 1.0
	var turn := angle_difference(sector * PI / 4.0, angle) * 0.40
	return Transform2D(turn, Vector2(mirror, 1.0), 0.0, point)

static func _draw_directional_cell(canvas: CanvasItem, atlas: Texture2D, transform: Transform2D,
		column: int, row: int, brightness: float) -> void:
	var region := Rect2(Vector2(column, row) * DIRECTIONAL_CELL, DIRECTIONAL_CELL)
	submit_sprite(canvas,atlas,DIRECTIONAL_RECT,region,transform,Color(brightness,brightness,brightness))

static func _hit_strength(soldier: BattalionBattle.Soldier, now: float) -> float:
	return clampf(1.0 - (now - soldier.hit_at) / 0.12, 0.0, 1.0)

static func _hit_position(soldier: BattalionBattle.Soldier, position: Vector2, strength: float) -> Vector2:
	return position + soldier.hit_direction * strength * (2.0 if soldier.shield_hit else 5.0)

static func _royal_cleric_staff(squad: BattalionBattle.Squad, soldier: BattalionBattle.Soldier,
		point: Vector2, clock: float, hit: float, canvas: CanvasItem = null) -> Vector2:
	var row := ClericPose.IDLE
	var front := soldier.pursuit_heading if soldier.pursuit_heading != Vector2.ZERO else squad.facing
	var stride := 0.0
	var patient := soldier.heal_patient
	var treating := soldier.heal_at >= 0.0 and patient != null
	if soldier.velocity.length_squared() > 16.0 ** 2 and clock >= soldier.stun_until:
		front = soldier.velocity.normalized()
		var phase := sin(clock * 18.0 + soldier.formation_index * 1.7 + soldier.squad_index)
		row = ClericPose.STEP_LEFT if phase > 0.0 else ClericPose.STEP_RIGHT
		stride = absf(phase)
	if treating:
		if patient != soldier and not soldier.position.is_equal_approx(patient.position):
			front = soldier.position.direction_to(patient.position)
		row = ClericPose.RAISE if clock < soldier.heal_at else ClericPose.HEAL

	var facing_angle := front.angle()
	var sector := _directional_sector(facing_angle)
	var column: int = DIRECTIONAL_FACINGS[sector]
	var transform := _directional_transform(point - Vector2(0, stride), facing_angle, sector)
	if canvas != null or _capture_body:
		_draw_directional_cell(canvas, ROYAL_CLERIC_ATLAS, transform, column, row, 1.0 + hit * 0.55)
	var tip: Vector2 = CLERIC_STAFF_TIPS[row][column]
	return transform * (DIRECTIONAL_RECT.position + tip * DIRECTIONAL_RECT.size / DIRECTIONAL_CELL)

static func _draw_grave_priest(canvas: CanvasItem, squad: BattalionBattle.Squad, priest: BattalionBattle.Soldier,
		point: Vector2, clock: float, hit: float) -> void:
	var row := ClericPose.IDLE
	var front := priest.pursuit_heading if priest.pursuit_heading != Vector2.ZERO else squad.facing
	var grave := priest.grave_target
	var casting := priest.grave_cast_at < INF and grave != null
	var progress := 0.0
	if casting:
		front = priest.position.direction_to(grave.position)
		progress = clampf(1.0 - (priest.grave_cast_at - clock) / GravePriest.WINDUP, 0.0, 1.0)
		row = ClericPose.HEAL if progress >= ResurrectionFx.PRIEST_RELEASE else ClericPose.RAISE
	elif priest.velocity.length_squared() > 16.0 ** 2 and clock >= priest.stun_until:
		front = priest.velocity.normalized()
		row = ClericPose.STEP_LEFT if sin(clock * 18.0 + priest.formation_index * 1.7 + priest.squad_index) > 0.0 else ClericPose.STEP_RIGHT
	var angle := front.angle()
	var sector := _directional_sector(angle)
	var column: int = DIRECTIONAL_FACINGS[sector]
	var transform := _directional_transform(point, angle, sector)
	_draw_directional_cell(canvas, SKELETON_CLERIC_ATLAS, transform, column, row, 1.0 + hit * 0.55)
	if _capture_body:
		return
	if body_batch != null and (casting or clock < priest.grave_ready):
		body_batch.flush(canvas)
	if casting:
		var socket: Vector2 = SKELETON_CLERIC_LANTERNS[row - ClericPose.RAISE][column]
		var origin := transform * (DIRECTIONAL_RECT.position + socket * DIRECTIONAL_RECT.size / DIRECTIONAL_CELL)
		ResurrectionFx.draw_priest_cast(canvas, origin, grave.position, progress)
	elif clock < priest.grave_ready:
		_draw_timer_ring(canvas, point + STATUS_OFFSET, 1.0 - (priest.grave_ready - clock) / GravePriest.COOLDOWN, ResurrectionFx.JADE)

static func _draw_miniature(canvas: CanvasItem, soldier: BattalionBattle.Soldier, point: Vector2, front: Vector2, clock: float, row: int, hit: float) -> void:
	# Each team's three columns contain the left step, standing pose, and right step.
	var column := soldier.team * 3 + 1
	if soldier.velocity.length_squared() > 16.0 ** 2:
		column += roundi(sin(clock * 21.0 + soldier.formation_index * 1.7))
	_draw_miniature_frame(canvas, point, front, column, row, 1.0 + hit * 0.55)

static func _draw_miniature_frame(canvas: CanvasItem, point: Vector2, front: Vector2, column: int, row: int, brightness: float) -> void:
	var region := Rect2(Vector2(column, row) * MINIATURE_REGION, MINIATURE_REGION)
	submit_sprite(canvas,MINIATURE_ATLAS,MINIATURE_BODY,region,Transform2D(front.angle(),point),Color(brightness,brightness,brightness))

static func _draw_painted_mage(canvas: CanvasItem, soldier: BattalionBattle.Soldier, point: Vector2,
		facing: Vector2, locked: Vector2, clock: float, fire_time: float, aiming: bool, recoil: float, hit: float) -> void:
	var row := MagePose.IDLE
	var front := facing
	var stride := 0.0
	var ward_target := Vector2.ZERO
	var valid_aim := aiming and not soldier.firing_blocked
	if soldier.velocity.length_squared() > 16.0 ** 2 and clock >= soldier.stun_until:
		var phase := sin(clock * 18.0 + soldier.formation_index * 1.7 + soldier.squad_index)
		if soldier.velocity.dot(front) < 0.0:
			phase = -phase
		row = MagePose.STEP_LEFT if phase > 0.0 else MagePose.STEP_RIGHT
		stride = absf(phase)
	if not soldier.ward_points.is_empty():
		row = MagePose.WARD
		ward_target = soldier.ward_points[soldier.ward_points.size() >> 1]
		front = point.direction_to(ward_target)
	elif clock >= soldier.stun_until and (valid_aim or recoil > 0.0):
		row = MagePose.RELEASE if recoil > 0.0 else MagePose.CHARGE
		front = locked

	var angle := front.angle()
	var sector := _directional_sector(angle)
	var column: int = DIRECTIONAL_FACINGS[sector]
	var transform := _directional_transform(point - Vector2(0, stride), angle, sector)
	if not soldier.undead and not _capture_body and not _suppress_body:
		if body_batch != null:
			body_batch.flush(canvas)
		canvas.draw_arc(point, 18.0, 0, TAU, 18, Color("#d9a9ff80"), 1.6, true)
	var atlas := SKELETON_MAGE_ATLAS if soldier.undead else ROYAL_MAGE_ATLAS
	_draw_directional_cell(canvas, atlas, transform, column, row, 1.0 + hit * 0.55)
	if _capture_body:
		return
	if body_batch != null and (row == MagePose.WARD or row == MagePose.CHARGE or row == MagePose.RELEASE):
		body_batch.flush(canvas)
	if row == MagePose.WARD:
		var hands := SKELETON_MAGE_WARD_HAND if soldier.undead else MAGE_WARD_HAND
		var hand: Vector2 = hands[column]
		var origin := transform * (DIRECTIONAL_RECT.position + hand * DIRECTIONAL_RECT.size / DIRECTIONAL_CELL)
		var progress := clampf((clock - soldier.ward_cast_at) / WardPlanner.WINDUP, 0.0, 1.0)
		BarrierCastFx.draw_seed(canvas, origin, ward_target, progress, BarrierCastFx.ward_ink(soldier.team), 0.0)
	elif row == MagePose.CHARGE or row == MagePose.RELEASE:
		var charge := recoil if row == MagePose.RELEASE else clampf(1.0 - (fire_time - clock) / BattalionBattle.windup(BattalionBattle.Role.MAGE), 0.0, 1.0)
		var tips := SKELETON_MAGE_ATTACK_TIPS if soldier.undead else MAGE_ATTACK_TIPS
		var tip: Vector2 = tips[row - MagePose.CHARGE][column]
		var origin := transform * (DIRECTIONAL_RECT.position + tip * DIRECTIONAL_RECT.size / DIRECTIONAL_CELL)
		canvas.draw_circle(origin, 2.5 + 2.4 * charge, Color(0.72, 0.44, 1.0, 0.18 + charge * 0.36), true, -1.0, true)
		canvas.draw_circle(origin, 1.2 + charge, Color(0.95, 0.80, 1.0, 0.25 + charge * 0.66), true, -1.0, true)
		var power_color: Color = SupportStatus.COLORS[SupportStatus.Skill.POWER]
		var color := power_color if soldier.support.attack_bonus(clock) > 0.0 else Color("#e0b3ff")
		_draw_mage_attack(canvas, point + locked * 29.0, clock, charge, color)

static func _draw_mage_attack(canvas: CanvasItem, center: Vector2, clock: float, charge: float, color: Color) -> void:
	canvas.draw_arc(center, 14.0 + 4.0 * charge, 0, TAU, 22, color, 3.0, true)
	canvas.draw_arc(center, 9.0, clock * 5.0, clock * 5.0 + TAU * 0.72, 14, Color.WHITE, 1.6, true)
	canvas.draw_circle(center, 2.0 + charge * 6.0, Color("#f4d9ff"))

static func _draw_cleric_status(canvas: CanvasItem, soldier: BattalionBattle.Soldier, head: Vector2, point: Vector2, clock: float, painted_staff: bool) -> void:
	var gold := Color("#ffdf91")
	if clock < soldier.heal_ready:
		var progress := 1.0 - clampf((soldier.heal_ready - clock) / ClericAi.HEAL_COOLDOWN, 0.0, 1.0)
		_draw_timer_ring(canvas, point + STATUS_OFFSET, progress, gold)
		if not painted_staff:
			canvas.draw_arc(head, 5.5, 0, TAU, 12, Color("#907f66"), 1.8, true)
		return
	if soldier.heal_at >= 0.0:
		var progress := clampf(1.0 - (soldier.heal_at - clock) / ClericAi.HEAL_WINDUP, 0.0, 1.0)
		if painted_staff:
			var strength := 0.18 if soldier.heal_reconnect_until >= 0.0 else progress
			canvas.draw_circle(head, 2.4 + strength * 2.5, Color(gold, strength * 0.40), true, -1.0, true)
			canvas.draw_circle(head, 1.2 + strength * 1.5, Color("#fff7d4", 0.30 + strength * 0.66), true, -1.0, true)
		else:
			canvas.draw_arc(head, 5.5 + progress * 3.0, -PI * 0.5, -PI * 0.5 + TAU * maxf(0.02, progress), 16, gold, 2.4, true)
			canvas.draw_circle(head, 1.8 + progress * 2.4, Color("#fff7d4"), true, -1.0, true)
	elif clock >= maxf(soldier.stun_until, soldier.blink_until):
		if not painted_staff:
			canvas.draw_arc(head, 5.5, 0, TAU, 12, gold, 1.8, true)
			canvas.draw_circle(head, 2.1, Color("#fff2bc"), true, -1.0, true)
		var ready_age := clock - soldier.heal_ready
		if soldier.heal_ready > 0.0 and ready_age < 0.22:
			canvas.draw_arc(point + STATUS_OFFSET, 5.7 + ready_age * 22.0, 0, TAU, 14, Color(gold, 1.0 - ready_age / 0.22), 1.6, true)

static func _draw_ward_timer(canvas: CanvasItem, mage: BattalionBattle.Soldier, point: Vector2, clock: float) -> void:
	var center := point + STATUS_OFFSET
	var ink := BarrierCastFx.ward_ink(mage.team)
	if not mage.ward_points.is_empty():
		var progress := clampf((clock - mage.ward_cast_at) / WardPlanner.WINDUP, 0.0, 1.0)
		_draw_timer_ring(canvas, center, progress, ink.lightened(0.15))
		canvas.draw_circle(center, 2.2, ink, true, -1.0, true)
	elif clock < mage.ward_ready:
		var progress := 1.0 - clampf((mage.ward_ready - clock) / WardPlanner.COOLDOWN, 0.0, 1.0)
		_draw_timer_ring(canvas, center, progress, ink)
	elif mage.ward_ready > 0.0 and clock - mage.ward_ready < BarrierCastFx.READY_FLASH_TIME:
		var fade := 1.0 - (clock - mage.ward_ready) / BarrierCastFx.READY_FLASH_TIME
		canvas.draw_arc(center, lerpf(10.0, 5.7, fade), 0.0, TAU, 14, Color(ink, fade), 2.0, true)

static func _draw_timer_ring(canvas: CanvasItem, center: Vector2, progress: float, ink: Color) -> void:
	canvas.draw_circle(center, 7.0, Color("#151a27ed"), true, -1.0, true)
	canvas.draw_arc(center, 5.7, 0, TAU, 14, Color("#70788a"), 2.2, true)
	if progress > 0.0:
		canvas.draw_arc(center, 5.7, -PI * 0.5, -PI * 0.5 + TAU * progress, 14, ink, 2.2, true)

static func cleric_staff(point: Vector2, squad: BattalionBattle.Squad, soldier: BattalionBattle.Soldier) -> Vector2:
	var side := -1.0 if squad.facing.x < 0.0 else 1.0
	var patient := soldier.heal_patient
	if soldier.heal_at >= 0.0 and patient != null:
		return point + Vector2(side * 17, -18) + point.direction_to(patient.position) * 5
	return point + Vector2(side * 17, -16)

static func has_heal_beam(healer: BattalionBattle.Soldier, clock: float) -> bool:
	return (healer.hp > 0.0 and healer.heal_at >= 0.0 and clock >= healer.heal_at
		and healer.heal_reconnect_until < 0.0 and healer.heal_patient != null and healer.heal_patient.hp > 0.0)

static func draw_heal(canvas: CanvasItem, squad: BattalionBattle.Squad, healer: BattalionBattle.Soldier,
		position: Vector2, fraction: float, clock: float, now: float, miniatures: bool, view := Rect2()) -> void:
	var from: Vector2
	if miniatures and healer.team == 1:
		var hit := _hit_strength(healer, now)
		from = _royal_cleric_staff(squad, healer, _hit_position(healer, position, hit), clock, hit)
	else:
		from = cleric_staff(position, squad, healer)
	_draw_heal_beam(canvas, healer, healer.heal_patient, from, fraction, clock, view)

static func _draw_heal_beam(canvas: CanvasItem, healer: BattalionBattle.Soldier, patient: CombatTarget,
		from: Vector2, fraction: float, clock: float, view: Rect2) -> void:
	var troop := patient as BattalionBattle.Soldier
	var to := troop.previous.lerp(troop.position, fraction) if troop != null else patient.position
	if view.has_area() and not view.intersects(Rect2(from, Vector2.ZERO).expand(to).grow(20.0), true):
		return
	var gold := Color("#ffdd8e")
	var flow := (clock - healer.heal_at) * 2.2
	canvas.draw_line(from, to, Color(gold, 0.28), 6, true)
	canvas.draw_line(from, to, gold, 1.6, true)
	canvas.draw_arc(to, 17, 0, TAU, 22, gold, 2, true)
	for i in 5:
		var mote := from.lerp(to, fposmod(flow + i * 0.2, 1.0))
		canvas.draw_circle(mote + Vector2.UP * (i % 3) * 2, 2.4, gold)

static func _draw_heal_burst(canvas: CanvasItem, point: Vector2, age: float) -> void:
	var fade := 1.0 - age / 0.48
	var gold := Color(Color("#ffeab9"), fade)
	canvas.draw_arc(point, 8 + age * 62, 0, TAU, 22, gold, 2.3, true)
	for i in 8:
		var axis := Vector2.from_angle(i * TAU / 8)
		var mote := point + axis * (10 + age * (40 + i % 3 * 10)) + Vector2.UP * age * 28
		canvas.draw_line(mote, mote - axis * (5 * fade), gold, 2.2, true)

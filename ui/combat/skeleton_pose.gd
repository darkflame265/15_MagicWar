class_name SkeletonPose
extends RefCounted

const ATLAS := preload("res://art/units/troops/skeleton_infantry_atlas.webp")
const WARRIOR_ATLAS := preload("res://art/units/troops/skeleton_warrior_atlas.webp")
const WARRIOR_CELL := Vector2(192, 192)
const WARRIOR_BODY := Rect2(-30, -39, 60, 60)
const WARRIOR_COLUMNS := [2, 1, 0, 1, 2, 3, 4, 3]
enum WarriorPose { IDLE, STEP_A, STEP_B, WINDUP, CUT, RECOVER, KNEEL, STAND, PASS_A, PASS_B }
const WARRIOR_WALK := [WarriorPose.STEP_A, WarriorPose.PASS_A, WarriorPose.STEP_B, WarriorPose.PASS_B]
const CELL := Vector2(128, 128)
# Match the standing traveler silhouette while keeping the ground/foot anchor aligned.
const BODY := Rect2(-20.5, -25.0, 41.0, 41.0)
const MOTION_SCALE := 41.0 / 51.0
# Grave markers are independent of living-unit scale.
const GRAVE_BODY := Rect2(-25.5, -36.0, 51.0, 51.0)
const COLUMNS := [2, 1, 0, 1, 2, 3, 3, 3]
const GRAVE_CELL := Rect2(0, 1152, 128, 128)

const LEADING_CLAW_END := 0.06
const TRAILING_CLAW_END := 0.12

enum Pose { IDLE, STEP, WINDUP, LEADING_CLAW, TRAILING_CLAW, RECOVER, RISE_HANDS, RISE_TORSO, RISE_CROUCH }

static func draw_idle(canvas: CanvasItem, point: Vector2, facing: Vector2) -> void:
	_draw_cell(canvas, facing, Pose.IDLE, point, 0.0, Vector2.ONE, Color.WHITE)

static func draw(canvas: CanvasItem, soldier: BattalionBattle.Soldier, point: Vector2, clock: float, flash: float, batch: RefCounted = null) -> void:
	var frame := live_frame(soldier,point,clock,flash)
	if soldier.field_role == BattalionBattle.Role.WARRIOR and soldier.undead:
		canvas.draw_set_transform_matrix(frame[0])
		canvas.draw_texture_rect_region(WARRIOR_ATLAS, WARRIOR_BODY, frame[1], frame[2])
		canvas.draw_set_transform_matrix(Transform2D.IDENTITY)
		return
	if batch != null and frame[2] == Color.WHITE:
		batch.add_sprite(canvas,ATLAS,BODY,frame[1],frame[0])
		return
	if batch != null:
		batch.flush(canvas)
	canvas.draw_set_transform_matrix(frame[0])
	canvas.draw_texture_rect_region(ATLAS,BODY,frame[1],frame[2])
	canvas.draw_set_transform_matrix(Transform2D.IDENTITY)

# Cache local pose separately from interpolated world position and hit tint.
# This retains the original draw ordering and exact original texture sampling.
static var _retained_hits := 0
static var _retained_misses := 0
static var _retained_mesh_draws := 0

static func reset_retained_counters() -> void:
	_retained_hits = 0
	_retained_misses = 0
	_retained_mesh_draws = 0

static func retained_counters() -> Dictionary:
	return {"pose_hits":_retained_hits,"pose_misses":_retained_misses,"mesh_draws":_retained_mesh_draws,"mesh_cells":_retained_meshes.size()}

static func _moving(soldier: BattalionBattle.Soldier) -> bool:
	if soldier.field_role == BattalionBattle.Role.WARRIOR and soldier.undead:
		return soldier.previous.distance_squared_to(soldier.position) > 0.05 ** 2
	return soldier.velocity.length_squared() > 38.0 ** 2

static func retained_frame(soldier: BattalionBattle.Soldier, clock: float) -> Array:
	var brain := soldier.skeleton
	var moving := _moving(soldier)
	if brain.render_packet.is_empty() or brain.render_clock != clock or brain.render_facing != brain.facing \
			or brain.render_moving != moving or brain.render_swing != brain.swing_at \
			or brain.render_strike != brain.strike_until or brain.render_formation != soldier.formation_index:
		_retained_misses += 1
		brain.render_packet = live_frame(soldier,Vector2.ZERO,clock,0.0)
		brain.render_clock = clock
		brain.render_facing = brain.facing
		brain.render_moving = moving
		brain.render_swing = brain.swing_at
		brain.render_strike = brain.strike_until
		brain.render_formation = soldier.formation_index
	else:
		_retained_hits += 1
	return brain.render_packet

static var _retained_meshes: Dictionary[Vector2i, ArrayMesh] = {}

# Immutable per-cell geometry persists for the whole session. Only the
# transform/tint are submitted each frame; no per-frame triangle packing.
static func _retained_mesh(region: Rect2) -> ArrayMesh:
	var key := Vector2i(region.position)
	if _retained_meshes.has(key):
		return _retained_meshes[key]
	var size := Vector2(ATLAS.get_size())
	var uv0 := (region.position+Vector2(0.5,0.5))/size
	var uv1 := (region.end-Vector2(0.5,0.5))/size
	var data := []
	data.resize(Mesh.ARRAY_MAX)
	data[Mesh.ARRAY_VERTEX] = PackedVector2Array([BODY.position,Vector2(BODY.end.x,BODY.position.y),BODY.end,Vector2(BODY.position.x,BODY.end.y)])
	data[Mesh.ARRAY_TEX_UV] = PackedVector2Array([uv0,Vector2(uv1.x,uv0.y),uv1,Vector2(uv0.x,uv1.y)])
	data[Mesh.ARRAY_INDEX] = PackedInt32Array([0,1,2,0,2,3])
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,data,[],{},Mesh.ARRAY_FLAG_USE_2D_VERTICES)
	_retained_meshes[key] = mesh
	return mesh

static func draw_retained(canvas: CanvasItem, soldier: BattalionBattle.Soldier, point: Vector2, clock: float, flash: float, use_mesh: bool) -> void:
	var frame := retained_frame(soldier,clock)
	var transform: Transform2D = frame[0]
	transform.origin += point
	var region: Rect2 = frame[1]
	var brightness := 1.0+flash*0.55
	var ink := Color(brightness,brightness,brightness)
	if use_mesh and flash <= 0.0:
		_retained_mesh_draws += 1
		canvas.draw_mesh(_retained_mesh(region),ATLAS,transform,ink)
	else:
		canvas.draw_set_transform_matrix(transform)
		canvas.draw_texture_rect_region(ATLAS,BODY,region,ink)
		canvas.draw_set_transform_matrix(Transform2D.IDENTITY)

static func live_frame(soldier: BattalionBattle.Soldier, point: Vector2, clock: float, flash: float) -> Array:
	var brain := soldier.skeleton
	var moving := _moving(soldier)
	var phase := clock * 8.5 + soldier.formation_index * 0.67
	var warrior := soldier.field_role == BattalionBattle.Role.WARRIOR and soldier.undead
	# Multiple render passes may sample a single simulation tick.
	if warrior and brain.warrior_walk_clock != clock:
		brain.warrior_walk_clock = clock
		brain.warrior_walk_distance = fmod(brain.warrior_walk_distance + soldier.previous.distance_to(soldier.position), 80.0)
	var pose := Pose.IDLE
	var lean := Vector2.ZERO
	var rotation := 0.0
	var bob := 0.0
	if brain.swing_at != -INF:
		pose = Pose.WINDUP
		var windup := clampf(1.0 - (brain.swing_at - clock) / (brain.windup_time if warrior else SkeletonInfantry.WINDUP), 0.0, 1.0)
		lean = -brain.facing * (2.0 * windup)
		bob = -1.5 * windup
	elif clock < brain.strike_until:
		var elapsed := SkeletonInfantry.FOLLOW_THROUGH - (brain.strike_until - clock)
		if elapsed < LEADING_CLAW_END:
			pose = Pose.LEADING_CLAW
			lean = brain.facing * lerpf(3.5, 5.0, elapsed / LEADING_CLAW_END)
		elif elapsed < TRAILING_CLAW_END:
			pose = Pose.TRAILING_CLAW
			lean = brain.facing * 4.5
		else:
			pose = Pose.RECOVER
			var recovery := (elapsed - TRAILING_CLAW_END) / (SkeletonInfantry.FOLLOW_THROUGH - TRAILING_CLAW_END)
			lean = brain.facing * lerpf(3.0, 0.0, recovery)
			rotation = -brain.facing.x * sin(recovery * PI) * 0.11
	elif moving and not warrior:
		pose = Pose.STEP if sin(phase) > 0.06 else Pose.IDLE
		bob = absf(sin(phase)) * 2.4
	var brightness := 1.0 + flash * 0.55
	var sector := posmod(roundi(brain.facing.angle()*4.0/PI),8)
	var flip := -1.0 if sector in [3,4,5] else 1.0
	var tilt := -0.19 if sector == 5 else (0.19 if sector == 7 else 0.0)
	if warrior:
		var row := WarriorPose.IDLE
		if pose == Pose.WINDUP:
			row = WarriorPose.WINDUP
		elif pose in [Pose.LEADING_CLAW, Pose.TRAILING_CLAW]:
			row = WarriorPose.CUT
		elif pose == Pose.RECOVER:
			row = WarriorPose.RECOVER
		elif moving:
			var step := brain.warrior_walk_distance / 20.0 + (soldier.formation_index & 7) * 0.5
			row = WARRIOR_WALK[int(step) % 4]
			bob = (1.0 - cos((step - 0.5) * PI)) * 0.60
		var at := Transform2D(rotation, Vector2(flip, 1), 0.0, point + (lean - Vector2(0,bob)) * MOTION_SCALE)
		return [at, Rect2(Vector2(WARRIOR_COLUMNS[sector], row) * WARRIOR_CELL, WARRIOR_CELL), Color(brightness, brightness, brightness)]
	var transform := Transform2D(rotation+tilt,Vector2(flip,1.0),0.0,point+(lean-Vector2(0,bob))*MOTION_SCALE)
	return [transform,Rect2(Vector2(COLUMNS[sector],pose)*CELL,CELL),Color(brightness,brightness,brightness)]

static func draw_death(canvas: CanvasItem, soldier: BattalionBattle.Soldier, age: float) -> void:
	if age < 0.0 or age >= SkeletonInfantry.FALL_TIME:
		return
	var progress := age / SkeletonInfantry.FALL_TIME
	var fall := ease(progress, 0.55)
	var facing := soldier.skeleton.facing
	var point := soldier.position + (-facing * fall * 13.0 + Vector2(0, fall * 7.0)) * MOTION_SCALE
	var color := Color(0.84, 0.78, 0.69, 1.0 - progress * progress)
	_draw_cell(canvas, facing, Pose.IDLE, point, -signf(facing.x) * fall * 1.0, Vector2(1.0, 1.0 - fall * 0.72), color, soldier.field_role == BattalionBattle.Role.WARRIOR and soldier.undead)
	for chip in 5:
		var axis := Vector2.from_angle(chip * TAU / 5.0 + 0.7)
		var fleck := soldier.position + (axis * (5.0 + 17.0 * fall) - Vector2(0, sin(progress * PI) * 12.0)) * MOTION_SCALE
		canvas.draw_line(fleck, fleck + axis.orthogonal() * (5.0 - 2.0 * progress) * MOTION_SCALE, Color("#e3c692", 1.0 - progress), 2.1 * MOTION_SCALE, true)

static func draw_grave(canvas: CanvasItem, point: Vector2, highlighted: bool,
		tint := Color.WHITE, height_scale := 1.0) -> void:
	var size := GRAVE_BODY.size * Vector2(1.0, height_scale)
	var origin := point + Vector2(GRAVE_BODY.position.x, GRAVE_BODY.end.y - size.y)
	canvas.draw_texture_rect_region(ATLAS, Rect2(origin, size), GRAVE_CELL, tint)
	if highlighted:
		var notch := point + Vector2(0.0, -10.5)
		canvas.draw_circle(notch, 7.5, Color(ResurrectionFx.JADE, 0.16), true, -1.0, true)
		canvas.draw_colored_polygon(PackedVector2Array([notch + Vector2(0, -2.5), notch + Vector2(2.5, 0),
			notch + Vector2(0, 2.5), notch + Vector2(-2.5, 0)]), ResurrectionFx.JADE)

static func draw_rise(canvas: CanvasItem, soldier: BattalionBattle.Soldier, point: Vector2, clock: float, draw_fx := true) -> void:
	var duration := SkeletonInfantry.RISE_TIME
	var progress := clampf(1.0 - (soldier.rise_until - clock) / duration, 0.0, 1.0)
	var stage := mini(int(progress * 3.0), 2)
	var pose := (Pose.RISE_HANDS + stage) as Pose
	if draw_fx:
		ResurrectionFx.draw_rise(canvas, point, progress)
	var opacity := ResurrectionFx.player_rise_opacity(progress) if soldier.player_raised else 1.0
	if soldier.field_role == BattalionBattle.Role.WARRIOR:
		var row := WarriorPose.KNEEL if progress < 0.38 else (WarriorPose.STAND if progress < 0.75 else WarriorPose.IDLE)
		_draw_cell(canvas, soldier.skeleton.facing, row, point, 0.0, Vector2.ONE, Color(1, 1, 1, opacity * minf(1.0, progress / 0.24)), true)
		return
	_draw_cell(canvas, soldier.skeleton.facing, pose, point, 0.0, Vector2.ONE, Color(1, 1, 1, opacity))

static func _draw_cell(canvas: CanvasItem, facing: Vector2, pose: int, point: Vector2, rotation: float, scale: Vector2, color: Color, warrior := false) -> void:
	var sector := posmod(roundi(facing.angle() * 4.0 / PI), 8)
	var flip := -1.0 if sector in [3, 4, 5] else 1.0
	var tilt := -0.19 if sector == 5 else (0.19 if sector == 7 else 0.0)
	var transform := Transform2D(rotation if warrior else rotation + tilt, scale * Vector2(flip, 1.0), 0.0, point)
	canvas.draw_set_transform_matrix(transform)
	if warrior:
		canvas.draw_texture_rect_region(WARRIOR_ATLAS, WARRIOR_BODY, Rect2(Vector2(WARRIOR_COLUMNS[sector], pose) * WARRIOR_CELL, WARRIOR_CELL), color)
	else:
		canvas.draw_texture_rect_region(ATLAS, BODY, Rect2(Vector2(COLUMNS[sector], pose) * CELL, CELL), color)
	canvas.draw_set_transform_matrix(Transform2D.IDENTITY)

class_name GiantSkeletonPose
extends RefCounted

const ATLAS := preload("res://art/units/troops/giant_skeleton_atlas.webp")
const CELL := Vector2(640, 640)
const PORTRAIT := Rect2(Vector2.ZERO, CELL)
const BODY := Rect2(-70.0, -119.22, 140.0, 140.0)
const FOOT_OFFSET := 33.0
const HEALTH_OFFSET := Vector2(0.0, FOOT_OFFSET + 12.0)
const HEALTH_SIZE := Vector2(40.0, 4.0)
const CULL_MARGIN := 85.0
const FACINGS := [1, 3, 0, 3, 1, 2, 2, 2]
const SWEEP_TIME := 0.19
const WALK_CYCLE_DISTANCE := 80.0
const MIN_WALK_STEP := 0.05

enum Pose { IDLE, SWEEP, WALK_LEFT, PASS_RIGHT, WALK_RIGHT, PASS_LEFT }

static func draw_idle(canvas: CanvasItem, point: Vector2, facing: Vector2) -> void:
	_draw_cell(canvas, facing, point + Vector2(0, FOOT_OFFSET), 0.0, Vector2.ONE, Color.WHITE, Pose.IDLE)

static func draw(canvas: CanvasItem, soldier: BattalionBattle.Soldier, point: Vector2, clock: float, flash: float, batch: RefCounted = null) -> void:
	var brain := soldier.skeleton as GiantSkeleton
	var feet := point + Vector2(0, FOOT_OFFSET)
	var tint := Color(1.0 + flash * 0.5, 1.0 + flash * 0.5, 1.0 + flash * 0.5)
	var scale := Vector2.ONE
	var rotation := 0.0
	var pose := Pose.IDLE
	var swing := 0.0
	if is_finite(brain.swing_at):
		var load_up := clampf(1.0 - (brain.swing_at - clock) / brain.windup_time, 0.0, 1.0)
		feet -= brain.facing * (4.0 * load_up)
		rotation = -brain.facing.x * load_up * 0.13
		scale.y -= 0.045 * load_up
	elif clock < brain.strike_until:
		var elapsed := brain.recovery_time - (brain.strike_until - clock)
		if elapsed < SWEEP_TIME:
			pose = Pose.SWEEP
		swing = clampf(elapsed / SWEEP_TIME, 0.0, 1.0)
		var follow := 1.0 - clampf(elapsed / brain.recovery_time, 0.0, 1.0)
		feet += brain.facing * (5.5 * follow)
		rotation = brain.facing.x * (0.13 * follow)
	else:
		pose = locomotion_pose(soldier.previous.distance_to(soldier.position), brain.walk_distance)
	_draw_cell(canvas, brain.facing, feet, rotation, scale, tint, pose,batch)
	if pose == Pose.SWEEP:
		if batch != null:
			batch.flush(canvas)
		_draw_sweep(canvas, point, brain.facing, soldier.hit_radius + brain.hand_reach, acos(brain.contact_dot), swing)

static func locomotion_pose(step: float, distance: float) -> Pose:
	if step <= MIN_WALK_STEP:
		return Pose.IDLE
	var phase := fposmod(distance, WALK_CYCLE_DISTANCE) / WALK_CYCLE_DISTANCE
	return (Pose.WALK_LEFT + floori(phase * 4.0)) as Pose

static func draw_death(canvas: CanvasItem, soldier: BattalionBattle.Soldier, age: float) -> void:
	if age < 0.0 or age >= SkeletonInfantry.FALL_TIME:
		return
	var progress := age / SkeletonInfantry.FALL_TIME
	var facing := soldier.skeleton.facing
	var fall := ease(progress, 0.58)
	var feet := soldier.position + Vector2(0, FOOT_OFFSET) - facing * fall * 10.0
	_draw_cell(canvas, facing, feet, -signf(facing.x) * fall * 0.65, Vector2(1.0, 1.0 - fall * 0.76),
		Color("#e2d1bc", 1.0 - progress * progress), Pose.IDLE)
	for chip in 7:
		var axis := Vector2.from_angle(chip * TAU / 7.0 + 0.4)
		var start := soldier.position + axis * (10.0 + 19.0 * fall) - Vector2(0, sin(progress * PI) * 9.0)
		canvas.draw_line(start, start + axis.orthogonal() * (5.0 - 2.0 * fall), Color("#e3c692", 1.0 - progress), 1.8, true)

static func draw_rise(canvas: CanvasItem, soldier: BattalionBattle.Soldier, point: Vector2, clock: float, draw_fx := true) -> void:
	var progress := clampf(1.0 - (soldier.rise_until - clock) / SkeletonInfantry.RISE_TIME, 0.0, 1.0)
	if draw_fx:
		ResurrectionFx.draw_rise(canvas, point, progress)
	var expansion := ease(progress, 0.48)
	var opacity := expansion * (ResurrectionFx.player_rise_opacity(progress) if soldier.player_raised else 1.0)
	_draw_cell(canvas, soldier.skeleton.facing, point + Vector2(0, FOOT_OFFSET), 0.0,
		Vector2(1, lerpf(0.3, 1.0, expansion)), Color(1, 1, 1, opacity), Pose.IDLE)

static func _draw_cell(canvas: CanvasItem, facing: Vector2, feet: Vector2, rotation: float, scale: Vector2, tint: Color, pose: Pose, batch: RefCounted = null) -> void:
	var sector := posmod(roundi(facing.angle() * 4.0 / PI), 8)
	var cell: int = FACINGS[sector]
	var flip := -1.0 if sector in [3, 4, 5] else 1.0
	var slant := float(sector == 7) * 0.16 - float(sector == 5) * 0.16
	var transform := Transform2D(rotation + slant, scale * Vector2(flip, 1.0), 0.0, feet)
	var source := Rect2(Vector2(cell, pose) * CELL, CELL)
	if batch != null and tint == Color.WHITE:
		batch.add_sprite(canvas,ATLAS,BODY,source,transform)
		return
	if batch != null:
		batch.flush(canvas)
	canvas.draw_set_transform_matrix(transform)
	canvas.draw_texture_rect_region(ATLAS, BODY, source, tint)
	canvas.draw_set_transform_matrix(Transform2D.IDENTITY)

static func _draw_sweep(canvas: CanvasItem, center: Vector2, facing: Vector2, reach: float, half_angle: float, swing: float) -> void:
	var end := facing.angle() + lerpf(-0.80 * half_angle, half_angle, swing)
	var start := maxf(facing.angle() - half_angle, end - half_angle)
	var alpha := 1.0 - smoothstep(0.38, 1.0, swing)
	canvas.draw_arc(center, reach, start, end, 16, Color("#b88550", 0.45 * alpha), 4.5, true)
	canvas.draw_arc(center, reach + 1.0, start + 0.10, end, 14, Color("#fff0d1", 0.78 * alpha), 2.2, true)

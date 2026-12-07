class_name SkeletonPose
extends RefCounted

const ATLAS := preload("res://art/units/troops/skeleton_infantry_atlas.webp")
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

static func draw(canvas: CanvasItem, soldier: BattalionBattle.Soldier, point: Vector2, clock: float, flash: float) -> void:
	var frame := live_frame(soldier,point,clock,flash)
	canvas.draw_set_transform_matrix(frame[0])
	canvas.draw_texture_rect_region(ATLAS,BODY,frame[1],frame[2])
	canvas.draw_set_transform_matrix(Transform2D.IDENTITY)

static func live_frame(soldier: BattalionBattle.Soldier, point: Vector2, clock: float, flash: float) -> Array:
	var brain := soldier.skeleton
	var moving := soldier.velocity.length_squared() > 38.0 ** 2
	var phase := clock * 8.5 + soldier.formation_index * 0.67
	var pose := Pose.IDLE
	var lean := Vector2.ZERO
	var rotation := 0.0
	var bob := 0.0
	if brain.swing_at != -INF:
		pose = Pose.WINDUP
		var windup := clampf(1.0 - (brain.swing_at - clock) / SkeletonInfantry.WINDUP, 0.0, 1.0)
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
	elif moving:
		pose = Pose.STEP if sin(phase) > 0.06 else Pose.IDLE
		bob = absf(sin(phase)) * 2.4
	var brightness := 1.0 + flash * 0.55
	var sector := posmod(roundi(brain.facing.angle()*4.0/PI),8)
	var flip := -1.0 if sector in [3,4,5] else 1.0
	var tilt := -0.19 if sector == 5 else (0.19 if sector == 7 else 0.0)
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
	_draw_cell(canvas, facing, Pose.IDLE, point, -signf(facing.x) * fall * 1.0, Vector2(1.0, 1.0 - fall * 0.72), color)
	for chip in 5:
		var axis := Vector2.from_angle(chip * TAU / 5.0 + 0.7)
		var fleck := soldier.position + (axis * (5.0 + 17.0 * fall) - Vector2(0, sin(progress * PI) * 12.0)) * MOTION_SCALE
		canvas.draw_line(fleck, fleck + axis.orthogonal() * (5.0 - 2.0 * progress) * MOTION_SCALE, Color("#e3c692", 1.0 - progress), 2.1 * MOTION_SCALE, true)

static func draw_grave(canvas: CanvasItem, point: Vector2, highlighted: bool) -> void:
	canvas.draw_texture_rect_region(ATLAS, Rect2(point + GRAVE_BODY.position, GRAVE_BODY.size), GRAVE_CELL)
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
	_draw_cell(canvas, soldier.skeleton.facing, pose, point, 0.0, Vector2.ONE, Color.WHITE)

static func _draw_cell(canvas: CanvasItem, facing: Vector2, pose: Pose, point: Vector2, rotation: float, scale: Vector2, color: Color) -> void:
	var sector := posmod(roundi(facing.angle() * 4.0 / PI), 8)
	var flip := -1.0 if sector in [3, 4, 5] else 1.0
	var tilt := -0.19 if sector == 5 else (0.19 if sector == 7 else 0.0)
	var transform := Transform2D(rotation + tilt, scale * Vector2(flip, 1.0), 0.0, point)
	canvas.draw_set_transform_matrix(transform)
	canvas.draw_texture_rect_region(ATLAS, BODY, Rect2(Vector2(COLUMNS[sector], pose) * CELL, CELL), color)
	canvas.draw_set_transform_matrix(Transform2D.IDENTITY)

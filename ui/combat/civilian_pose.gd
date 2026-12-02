class_name CivilianPose
extends RefCounted

const ATLAS := preload("res://art/environment/forest_path/civilian_attack.webp")
const CELL := Vector2(192, 192)
const ENTRANCE_ATLAS := preload("res://art/environment/village_entrance/civilian_variants.webp")
const BODY := Rect2(-24, -30, 48, 48)
const VILLAGE_STYLE := [0, 3, 1, 2, 3, 4, 5, 1, 3, 5]
const FOREST_STYLE := [3, 4, 5, 2]

static func draw_attack(canvas: CanvasItem, melee: CivilianMelee, style: int, point: Vector2, clock: float, tint: Color) -> bool:
	var phase := melee.pose(clock)
	if phase < 0:
		return false
	var facing := melee.facing
	var back := int(facing.y < -0.24)
	var column := back * 3 + phase
	var lean := Vector2.ZERO
	if phase == 0:
		var progress := clampf((clock - melee.started_at) / maxf(melee.windup, 0.001), 0.0, 1.0)
		lean = -facing * (1.5 * progress)
	elif phase == 1:
		lean = facing * 3.0
	else:
		lean = facing * 1.5 * clampf((melee.recover_until - clock) / maxf(melee.recovery, 0.001), 0.0, 1.0)
	canvas.draw_set_transform(point + lean, 0.0, Vector2(-1.0 if facing.x < 0.0 else 1.0, 1.0))
	canvas.draw_texture_rect_region(ATLAS, BODY, Rect2(Vector2(column, style) * CELL, CELL), tint)
	canvas.draw_set_transform_matrix(Transform2D.IDENTITY)
	return true

# Additional professions use a shared atlas of source-art variants.
static func draw_entrance(canvas: CanvasItem, melee: CivilianMelee, style: int,
		point: Vector2, facing: Vector2, clock: float, offset: float, moving: bool,
		working: bool, sheltering: bool, tint: Color) -> void:
	var phase := melee.pose(clock)
	var lean := Vector2.ZERO
	var column := 0
	if phase >= 0:
		facing = melee.facing
		column = 6 + int(facing.y < -0.24) * 3 + phase
		if phase == 0:
			lean = -facing * (1.5 * clampf((clock-melee.started_at)/maxf(melee.windup,0.001),0.0,1.0))
		elif phase == 1:
			lean = facing * 3.0
		else:
			lean = facing * 1.5 * clampf((melee.recover_until-clock)/maxf(melee.recovery,0.001),0.0,1.0)
	elif working and style in [1,2] and not moving:
		column = 12 + mini(2,int(fposmod(clock+offset,2.1)/0.7))
	else:
		column = int(facing.y < -0.24)*3 + (1+int(sin(clock*11.0+offset)<0.0) if moving else 0)
	canvas.draw_set_transform(point+lean,0.0,Vector2(-1.0 if facing.x < 0.0 else 1.0,0.83 if sheltering else 1.0))
	canvas.draw_texture_rect_region(ENTRANCE_ATLAS,BODY,Rect2(Vector2(column,style)*CELL,CELL),tint)
	canvas.draw_set_transform_matrix(Transform2D.IDENTITY)

class_name CivilianPose
extends RefCounted

const MERCHANT_GESTURE := preload("res://art/units/civilians/merchant_gesture.webp")
const WELL_WORKER := preload("res://art/units/civilians/well_worker.webp")
const SHOPPER_BASKET := preload("res://art/units/civilians/shopper_basket.webp")
const WELL_HANDS := [
	[Vector2(86.927,107.799),Vector2(142.651,94.707)],
	[Vector2(93.993,103.477),Vector2(144.886,85.973)],
	[Vector2(99.215,97.686),Vector2(144.0,77.0)]]
const FARMCOOK := preload("res://art/units/civilians/farmcook_units.webp")
const SOIL_CONTACT_PIXEL := Vector2(155.70,155.56)
const COOK_GRIPS := [Vector2(131.88,87.4),Vector2(134.16,87.4),Vector2(132.32,93.8)]
const COOK_TIPS := [Vector2(211,106),Vector2(216,108),Vector2(221,106)]
const COOK_FRAMES := [0,1,2,1,0]
const RESIDENTS := preload("res://art/units/civilians/residents.webp")
const ATLAS := preload("res://art/units/civilians/civilian_attack.webp")
const CHIEF_IDLE := preload("res://art/units/civilians/chief_idle.webp")
const CELL := Vector2(192, 192)
const ENTRANCE_ATLAS := preload("res://art/units/civilians/civilian_variants.webp")
const ENTRANCE_PROFESSIONS := preload("res://art/units/civilians/entrance_professions.webp")
const BODY := Rect2(-24, -30, 48, 48)
const PROFESSION_WORK := preload("res://art/units/civilians/profession_work.webp")
const STABLEHAND_B_TRAVEL := preload("res://art/units/civilians/stablehand_b_travel.webp")
const WORK_CELL := Vector2(256,192)
const WORK_BODY := Rect2(-24,-30,64,48)
# The two original hammer faces have different strike pixels. Keep them
# aligned with the anvil independently, without stretching the original tool.
const SMITH_CONTACTS := [Vector2(6.25,7.5),Vector2(4.75,7.0)]
const STRAW_CONTACT := Vector2(24,14)
# Measured on the existing painted axe downstroke, row 1 / column 2.
const FIREWOOD_WORK := preload("res://art/units/civilians/forest_work.webp")
const FIREWOOD_CELL := Vector2(160,160)
const FIREWOOD_EDGE := Vector2(130,119)
const FIREWOOD_RELOAD := preload("res://art/units/civilians/firewood_reload.webp")
const FIREWOOD_GRIPS := [Vector2(103,96),Vector2(112,110),Vector2(120,124),Vector2(120,129)]

static func firewood_grip(point: Vector2, frame: int) -> Vector2:
	return SpriteSocket.world(point,FIREWOOD_GRIPS[clampi(frame,0,3)],FIREWOOD_CELL,BODY)

static func draw_firewood_reload(canvas: CanvasItem, point: Vector2, frame: int, tint: Color) -> void:
	canvas.draw_texture_rect_region(FIREWOOD_RELOAD,Rect2(point+BODY.position,BODY.size),
		Rect2(Vector2(clampi(frame,0,3),0)*FIREWOOD_CELL,FIREWOOD_CELL),tint)

static func firewood_contact(point: Vector2) -> Vector2:
	return SpriteSocket.world(point,FIREWOOD_EDGE,FIREWOOD_CELL,BODY)

static func draw_firewood_work(canvas: CanvasItem, point: Vector2, frame: int, tint: Color) -> void:
	canvas.draw_texture_rect_region(FIREWOOD_WORK,Rect2(point+BODY.position,BODY.size),
		Rect2(Vector2(clampi(frame,0,3),1)*FIREWOOD_CELL,FIREWOOD_CELL),tint)

const VILLAGE_STYLE := [0, 3, 1, 2, 3, 4, 5, 1, 3, 5]
const FOREST_STYLE := [3, 4, 5, 2]

static func draw_attack(canvas: CanvasItem, melee: CivilianMelee, style: int, point: Vector2, clock: float, tint: Color, atlas_map: Dictionary={}) -> bool:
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
	canvas.draw_texture_rect_region(atlas_map.get(ATLAS,ATLAS), BODY, Rect2(Vector2(column, style) * CELL, CELL), tint)
	canvas.draw_set_transform_matrix(Transform2D.IDENTITY)
	return true

# Stone masons and stablehands use entirely new art, with two distinct people per job.
# The old entrance atlas remains for gatekeepers and shepherds only.
# Uneven rest intervals without consuming campaign RNG. Pose 1 bridges gestures.
static func chief_frame(clock: float) -> int:
	var t := fposmod(clock,25.5)
	if t < 4.2:
		return 0
	if t < 6.4:
		return 2 if t >= 4.55 and t < 6.05 else 1
	if t < 13.1:
		return 0
	if t < 14.3:
		return 1
	if t < 23.5:
		return 0
	return 3 if t >= 23.85 and t < 25.15 else 1

static func draw_chief(canvas: CanvasItem, point: Vector2, clock: float, tint: Color, atlas_map: Dictionary) -> void:
	canvas.draw_set_transform(point,0.0,Vector2(-1,1))
	canvas.draw_texture_rect_region(atlas_map.get(CHIEF_IDLE,CHIEF_IDLE),BODY,Rect2(Vector2(chief_frame(clock),0)*CELL,CELL),tint)
	canvas.draw_set_transform_matrix(Transform2D.IDENTITY)

static func entrance_profession_row(style: int, appearance_variant: int) -> int:
	if style == 1:
		return clampi(appearance_variant, 0, 1)
	if style == 2:
		return 2 + clampi(appearance_variant, 0, 1)
	return -1

static func entrance_texture(style: int) -> Texture2D:
	return ENTRANCE_PROFESSIONS if style in [1,2] else ENTRANCE_ATLAS

# Both atlases retain the same 15 columns and 192px cell contract.
static func draw_entrance(canvas: CanvasItem, melee: CivilianMelee, style: int,
		point: Vector2, facing: Vector2, clock: float, offset: float, moving: bool,
		working: bool, sheltering: bool, tint: Color, appearance_variant := 0, atlas_map: Dictionary={}) -> void:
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
	var row := entrance_profession_row(style, appearance_variant)
	if style == 2 and appearance_variant == 1 and column < 6:
		canvas.draw_texture_rect_region(atlas_map.get(STABLEHAND_B_TRAVEL,STABLEHAND_B_TRAVEL),BODY,Rect2(Vector2(column,0)*CELL,CELL),tint)
	else:
		var atlas:=entrance_texture(style)
		canvas.draw_texture_rect_region(atlas_map.get(atlas,atlas),BODY,Rect2(Vector2(column,style if row < 0 else row)*CELL,CELL),tint)
	canvas.draw_set_transform_matrix(Transform2D.IDENTITY)

static func profession_work_frame(style: int, clock: float, offset: float) -> int:
	var type := Workstation.Kind.ANVIL if style == 1 else Workstation.Kind.HAY
	var period := Workstation.ANVIL_PERIOD if style == 1 else Workstation.HAY_PERIOD
	return Workstation.pose_at(type,clock,offset,period)

static func draw_profession_work(canvas: CanvasItem, style: int, variant: int,
		point: Vector2, clock: float, offset: float, tint: Color, work_frame := -1) -> void:
	var row := entrance_profession_row(style,variant)
	var column := profession_work_frame(style,clock,offset) if work_frame < 0 else work_frame
	canvas.draw_set_transform(point,0.0,Vector2.ONE)
	canvas.draw_texture_rect_region(PROFESSION_WORK,WORK_BODY,
		Rect2(Vector2(column,row)*WORK_CELL,WORK_CELL),tint)
	canvas.draw_set_transform_matrix(Transform2D.IDENTITY)

static func draw_resident(canvas: CanvasItem, style: int, point: Vector2, facing: Vector2,
		clock: float, offset: float, moving: bool, sheltering: bool, tint: Color, life_pose: int, atlas_map: Dictionary={}) -> void:
	var column := life_pose
	if column < 0:
		column = int(facing.y < -0.24)*3 + (1+int(sin(clock*10.0+offset)<0.0) if moving else 0)
	canvas.draw_set_transform(point,0.0,Vector2(-1.0 if facing.x < 0.0 else 1.0,0.83 if sheltering else 1.0))
	canvas.draw_texture_rect_region(atlas_map.get(RESIDENTS,RESIDENTS),BODY,Rect2(Vector2(column,style)*CELL,CELL),tint)
	canvas.draw_set_transform_matrix(Transform2D.IDENTITY)


static func draw_merchant_gesture(canvas: CanvasItem, point: Vector2, facing: Vector2, frame: int, tint: Color) -> void:
	canvas.draw_set_transform(point,0.0,Vector2(-1.0 if facing.x < 0.0 else 1.0,1.0))
	canvas.draw_texture_rect_region(MERCHANT_GESTURE,BODY,Rect2(Vector2(frame,int(facing.y < -0.24))*CELL,CELL),tint)
	canvas.draw_set_transform_matrix(Transform2D.IDENTITY)

static func well_hand_points(point: Vector2, frame: int) -> PackedVector2Array:
	var result := PackedVector2Array()
	for pixel in WELL_HANDS[clampi(frame,0,2)]:
		result.append(SpriteSocket.world(point,pixel,CELL,BODY))
	return result

static func draw_well_worker(canvas: CanvasItem, point: Vector2, frame: int, tint: Color) -> void:
	canvas.draw_texture_rect_region(WELL_WORKER,Rect2(point+BODY.position,BODY.size),Rect2(Vector2(frame,0)*CELL,CELL),tint)

static func draw_shopper_basket(canvas: CanvasItem, point: Vector2, facing: Vector2, tint: Color) -> void:
	canvas.draw_set_transform(point,0.0,Vector2(-1.0 if facing.x < 0.0 else 1.0,1.0))
	canvas.draw_texture_rect(SHOPPER_BASKET,BODY,false,tint)
	canvas.draw_set_transform_matrix(Transform2D.IDENTITY)

static func soil_contact(point: Vector2) -> Vector2:
	return SpriteSocket.world(point,SOIL_CONTACT_PIXEL,WORK_CELL,WORK_BODY)

static func cook_socket(point: Vector2, frame: int, tip: bool) -> Vector2:
	var index: int = COOK_FRAMES[clampi(frame,0,4)]
	var pixel: Vector2 = COOK_TIPS[index] if tip else COOK_GRIPS[index]
	return SpriteSocket.world(point,pixel,WORK_CELL,WORK_BODY)

static func draw_farmcook(canvas: CanvasItem, cook: bool, point: Vector2, facing: Vector2,
		clock: float, offset: float, moving: bool, shelter: bool, tint: Color,
		station_frame: int, melee: CivilianMelee, atlas_map: Dictionary={}) -> void:
	var col := 0
	var phase := melee.pose(clock)
	if station_frame >= 0:
		col = 6+clampi(station_frame,0,4)
		facing = Vector2.RIGHT
	elif not cook and phase >= 0:
		col = 11+clampi(phase,0,2)
		facing = melee.facing
	else:
		col = 3*int(facing.y < -0.24)+(1+int(sin(clock*11.0+offset)<0.0) if moving else 0)
	canvas.draw_set_transform(point,0.0,Vector2(-1.0 if facing.x < 0.0 else 1.0,0.83 if shelter else 1.0))
	canvas.draw_texture_rect_region(atlas_map.get(FARMCOOK,FARMCOOK),WORK_BODY,Rect2(Vector2(col,int(cook))*WORK_CELL,WORK_CELL),tint)
	canvas.draw_set_transform_matrix(Transform2D.IDENTITY)

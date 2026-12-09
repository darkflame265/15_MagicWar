class_name BattleSentry
extends RefCounted

const MAX_HP := 19.0
const SPEED := 300.0
const NOTICE := 255.0
const LEASH := 310.0
const PURSUIT_TIME := 2.0
const WINDUP := 0.32
const DASH_SPEED := 520.0
const DASH_REACH := 150.0
const DAMAGE := 4.0
const COOLDOWN := 1.25
const CONTACT := 28.0

enum State { HOLD, PURSUE, AIM, DASH, RETURN }

var state := State.HOLD
var protects: BattalionBattle.Squad
var offset := Vector2.ZERO
var post := Vector2.ZERO
var _pursue_until := 0.0
var _next_pursuit := 0.0
var _fire_at := 0.0
var _golem := false
var _hit := false
var _dash_end := Vector2.ZERO
static var _body_mesh: ArrayMesh

static func _cached_body() -> ArrayMesh:
	if _body_mesh == null:
		var data := []
		data.resize(Mesh.ARRAY_MAX)
		data[Mesh.ARRAY_VERTEX] = PackedVector2Array([Vector2(19,0),Vector2(0,13.75),Vector2(-15,0),Vector2(0,-13.75)])
		data[Mesh.ARRAY_INDEX] = PackedInt32Array([0,1,2,0,2,3])
		_body_mesh = ArrayMesh.new()
		_body_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,data,[],{},Mesh.ARRAY_FLAG_USE_2D_VERTICES)
	return _body_mesh


func emit_close_pressure(safety: RearSafety, clock: float, unit: BattalionBattle.Soldier) -> void:
	if unit.hp > 0.0 and clock >= maxf(unit.stun_until, unit.blink_until) and (state == State.AIM or state == State.DASH):
		safety.add_pressure(unit, unit.position, _dash_end, CONTACT + 24.0)
		if state == State.DASH or _fire_at - clock <= 0.20:
			safety.add_pressure(unit, unit.position, _dash_end, CONTACT, true)

func update_post() -> void:
	if protects != null and protects.count > 0:
		post = protects.center + offset

func engaged() -> bool:
	return state == State.PURSUE or state == State.AIM or state == State.DASH

func can_engage(unit: BattalionBattle.Soldier, target: Vector2, clock: float) -> bool:
	return state == State.HOLD and unit.hp > 0.0 and clock >= _next_pursuit and clock >= unit.stun_until and clock >= unit.blink_until and post.distance_squared_to(target) <= NOTICE ** 2

func advance(battle: BattalionBattle, squad: BattalionBattle.Squad, delta: float, player: Vector2, permitted: bool, lure: bool, player_velocity := Vector2.ZERO) -> void:
	var unit := squad.soldiers[0]
	if battle.clock < maxf(unit.stun_until, unit.blink_until):
		unit.velocity = Vector2.ZERO
		if engaged():
			_return(battle.clock)
		return
	if permitted and state == State.HOLD:
		state = State.PURSUE
		_pursue_until = battle.clock + PURSUIT_TIME
		_golem = lure
	elif state == State.PURSUE and lure:
		_golem = true
	var golem_alive := battle.spells != null and battle.spells.hp > 0.0
	var target := battle.spells.point if _golem and golem_alive else player
	var velocity := Vector2.ZERO if _golem else player_velocity
	if state == State.PURSUE or state == State.AIM:
		if battle.clock >= _pursue_until or target.distance_squared_to(post) > LEASH ** 2 or unit.position.distance_squared_to(post) > LEASH ** 2 or (_golem and not golem_alive):
			_return(battle.clock)
	if state == State.PURSUE and unit.position.distance_squared_to(target) <= (DASH_REACH + 18.0) ** 2 and battle.cover.firing_obstacle(unit.position, target) < 0:
		var intercept := AimPrediction.intercept(unit.position, target, velocity, DASH_SPEED, WINDUP, DASH_REACH / DASH_SPEED, 0.0)
		if intercept != Vector2.INF and battle.cover.firing_obstacle(unit.position, intercept) < 0:
			var aim := unit.position.direction_to(intercept)
			var tip := unit.position + aim * DASH_REACH
			_dash_end = battle._within_field(post + (tip - post).limit_length(LEASH))
			state = State.AIM
			squad.facing = aim
			_fire_at = battle.clock + WINDUP
			unit.velocity = Vector2.ZERO
	if state == State.AIM and battle.clock >= _fire_at:
		state = State.DASH
		_hit = false
	if state == State.DASH:
		var from := unit.position
		var to := from.move_toward(_dash_end, DASH_SPEED * delta)
		if not battle.cover.walk_target(from, to).is_equal_approx(to):
			_return(battle.clock)
			return
		unit.position = to
		unit.velocity = from.direction_to(to) * DASH_SPEED
		var closest := Geometry2D.get_closest_point_to_segment(target, from, to)
		if not _hit and closest.distance_squared_to(target) <= CONTACT ** 2 and battle.cover.firing_obstacle(closest, target) < 0:
			_hit = true
			if _golem and golem_alive:
				battle.spells.golem_target.take_damage(DAMAGE, battle.clock)
			elif not _golem:
				battle.charge_damage += DAMAGE
				battle.charge_direction = squad.facing
		if to == _dash_end:
			_return(battle.clock)
	elif state != State.AIM:
		var goal := post if state != State.PURSUE else post + (target + velocity * 0.25 - post).limit_length(LEASH - 12.0)
		goal = battle._within_field(goal)
		if state == State.RETURN and unit.velocity.dot(unit.position.direction_to(goal)) < -40.0:
			unit.travel.progress_at = -INF
		var waypoint := battle.navigation_target(unit, goal)
		var motion := BattleSteering.seek(unit.position, waypoint, SPEED if state == State.PURSUE else 218.0, 24.0)
		if battle.crowd_spacing:
			if unit.steering_group==battle._tick%BattalionBattle.STEERING_GROUPS:
				battle._update_steering(unit)
			motion += unit.push*1.5
		unit.velocity = BattleSteering.accelerate(unit.velocity, motion, 1050.0, delta)
		battle.move_unit_step(unit, delta)
		if unit.velocity.length_squared() > 28.0 ** 2:
			squad.facing = unit.velocity.normalized()
		if state == State.RETURN and unit.position.distance_squared_to(post) < 18.0 ** 2:
			state = State.HOLD
	squad.center = unit.position
	squad.side = squad.facing.orthogonal()

func _return(clock: float) -> void:
	state = State.RETURN
	_next_pursuit = clock + COOLDOWN

func invalidate_player_aim(clock: float) -> void:
	if not _golem and (state == State.PURSUE or state == State.AIM):
		_return(clock)

func draw(canvas: CanvasItem, point: Vector2, facing: Vector2, ink: Color, cached_geometry := false) -> void:
	var side := facing.orthogonal() * 1.25
	if cached_geometry and facing.length_squared() > 0.0:
		canvas.draw_mesh(_cached_body(),null,Transform2D(facing,facing.orthogonal(),point),ink.darkened(0.28))
	else:
		canvas.draw_colored_polygon(PackedVector2Array([point + facing * 19.0, point + side * 11.0, point - facing * 15.0, point - side * 11.0]), ink.darkened(0.28))
	canvas.draw_circle(point, 6.0, Color("#f4d7ba"), true, -1.0, true)
	var grip := point + side * 10.0
	canvas.draw_line(grip - facing * 3.0, grip + facing * 16.0, Color("#ffe0b1"), 2.8, true)
	if state == State.AIM:
		canvas.draw_dashed_line(point, _dash_end, Color("#ffb16a"), 3.0, 12.0)
		canvas.draw_circle(_dash_end, CONTACT, Color("#ffb16aa0"), false, 2.0, true)
	elif state == State.DASH:
		canvas.draw_line(point - facing * 24.0, point + facing * 18.0, Color("#ffb16a"), 3.0, true)

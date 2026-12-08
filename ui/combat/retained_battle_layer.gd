extends Node2D
## Ordered troop layer for the isolated war fixture. Each run contains
## immediate-mode fallback commands followed by retained sprite children.
## The original ordering (rings, each soldier, beams/health) is preserved.
class Run:
	var canvas: Node2D
	var first := 0
	var last := 0
	var has_native := false
	var was_drawn := false

var _arena
var _renderer := RetainedTroopRenderer.new()
var use_native_pose := false
var _runs: Array[Run] = []
var _used := 0
var _overlay: Node2D
var _ground: Node2D
var _floor: Node2D
var _floor_view := Rect2()
var _floor_field := Rect2()
var _floor_ready := false
var _floor_redraws := 0
var _layer
var _empty_depths: Array[float] = []
var fraction := 0.0
var player := Vector2.ZERO
var _now := 0.0
var _ids := PackedInt64Array()
var _parents: Array[RID] = []
var _textures: Array[RID] = []
var _rects := PackedVector4Array()
var _regions := PackedVector4Array()
var _axes := PackedVector4Array()
var _origins := PackedVector2Array()
var _colors := PackedColorArray()
var _facings := PackedVector2Array()
var _animation := PackedFloat64Array()
var _previous := PackedVector2Array()
var _current := PackedVector2Array()
var _snapshot_clock := -INF
var _snapshot_frames := 0
var _health: Array[int] = []
var _warnings: Array[BattalionBattle.Soldier] = []
var _frame_native := 0
var _fallback_draws := 0
var _draw_runs := 0
var _submit_failures := 0
var _prepared := false

func attach(arena: Node2D) -> void:
	_arena = arena
	_floor = Node2D.new()
	_floor.name = "Engine2StaticFloor"
	_floor.show_behind_parent = true
	arena.add_child(_floor)
	_floor.draw.connect(_draw_floor)
	_ground = Node2D.new()
	_ground.name = "Engine2Background"
	_ground.show_behind_parent = true
	arena.add_child(_ground)
	_ground.draw.connect(_draw_ground)
	name = "Engine2Troops"
	show_behind_parent = true
	arena.add_child(self)
	_overlay = Node2D.new()
	_overlay.name = "TroopOverlay"
	add_child(_overlay)
	_overlay.draw.connect(_draw_overlay)

func release_native() -> void:
	_renderer.clear()

func shutdown() -> void:
	release_native()
	_prepared = false
	_layer = null
	hide()
	if is_instance_valid(_ground):
		_ground.hide()
		_ground.queue_free()
	if is_instance_valid(_floor):
		_floor.hide()
		_floor.queue_free()
	queue_free()

func _new_run(index: int) -> Run:
	if index >= _runs.size():
		var run := Run.new()
		run.canvas = Node2D.new()
		run.canvas.name = "TroopRun%d" % index
		add_child(run.canvas)
		move_child(_overlay,get_child_count()-1)
		run.canvas.draw.connect(_draw_run.bind(index))
		_runs.append(run)
	var result := _runs[index]
	result.first = 0
	result.last = 0
	result.has_native = false
	if not result.canvas.visible:
		result.canvas.show()
	return result

# Preserve the typed Array[float] when calling the dynamically typed arena.
# Calling with [] here would pass an untyped Array and halt the fixture.
func _collect_single_slice(frame_fraction: float):
	return _arena._collect_troop_draw_slices(frame_fraction,_empty_depths).slices[0]

func prepare(frame_fraction: float, player_point: Vector2) -> void:
	var started: int = _arena._combat_profile.stamp()
	fraction = frame_fraction
	player = player_point
	_now = CombatEffects.now()
	_arena.spells.resurrection_fx.begin_draw()
	var battle: BattalionBattle = _arena.battle
	var view: Rect2 = _arena._view_bounds()
	# The fixture camera covers the entire field. Between physics ticks
	# reuse the existing ordered runs; culling is rebuilt at every tick.
	# Dynamic player protection and resurrection effects use full preparation.
	if use_native_pose and _prepared and _snapshot_clock == battle.clock and _floor_view == view and view.grow(30.0).encloses(battle.field) and not _arena.player_shield.active and _layer.rise_markers.is_empty() and _renderer.interpolate(fraction):
		for index in _layer.soldiers.size():
			var unit: BattalionBattle.Soldier = _layer.soldiers[index]
			_layer.points[index] = unit.previous.lerp(unit.position,fraction) if unit.hp > 0.0 else unit.position
		for index in _layer.healers.size():
			var healer: BattalionBattle.Soldier = _layer.healers[index]
			_layer.healer_points[index] = healer.previous.lerp(healer.position,fraction)
		for index in _used:
			if _runs[index].first < _runs[index].last:
				_runs[index].canvas.queue_redraw()
		_snapshot_frames += 1
		_ground.queue_redraw()
		queue_redraw()
		_overlay.queue_redraw()
		_arena._combat_profile.record("engine2_render_prepare",started)
		return
	# Use the same collection/culling and ordered list as the legacy path.
	_layer = _collect_single_slice(fraction)
	_ids.clear()
	_parents.clear()
	_textures.clear()
	_rects.clear()
	_regions.clear()
	_axes.clear()
	_origins.clear()
	_colors.clear()
	_facings.clear()
	_animation.clear()
	_previous.clear()
	_current.clear()
	_health.clear()
	_warnings.clear()
	_used = 0
	_frame_native = 0
	var run: Run
	for index in _layer.soldiers.size():
		var unit: BattalionBattle.Soldier = _layer.soldiers[index]
		var point: Vector2 = _layer.points[index]
		var squad := battle.squads[unit.squad_index]
		var protected: bool = unit.team == 0 and unit.hp > 0.0 and (unit.active or not unit.undead) and _arena.player_shield.protects(player,point)
		var packet: Array = []
		var native_pose := false
		if _arena.use_batched_troop_rings and not protected and squad.role in [BattalionBattle.Role.SKELETON,BattalionBattle.Role.SHIELD,BattalionBattle.Role.RANGED] and _arena._troop_bodies.eligible(unit,battle.clock,_now) and unit.victory_healed_at <= battle.clock-ResurrectionFx.RECOVERY_DURATION:
			if use_native_pose and squad.role == BattalionBattle.Role.SKELETON:
				native_pose = true
				packet = [SkeletonPose.ATLAS,SkeletonPose.BODY,Rect2(),Transform2D(0.0,point),Color.WHITE]
			else:
				packet = TroopPose.capture_plain_body(squad,unit,point,battle.clock,_now)
		if packet.size() == 5:
			if run == null:
				run = _new_run(_used)
				_used += 1
			run.has_native = true
			var body: Rect2 = packet[1]
			var cell: Rect2 = packet[2]
			var pose: Transform2D = packet[3]
			var texture: Texture2D = packet[0]
			_ids.append(unit.get_instance_id())
			_parents.append(run.canvas.get_canvas_item())
			_textures.append(texture.get_rid())
			_rects.append(Vector4(body.position.x,body.position.y,body.size.x,body.size.y))
			_regions.append(Vector4(cell.position.x,cell.position.y,cell.size.x,cell.size.y))
			_axes.append(Vector4(pose.x.x,pose.x.y,pose.y.x,pose.y.y))
			_origins.append(pose.origin)
			_colors.append(packet[4])
			_facings.append(unit.skeleton.facing if native_pose else Vector2.ZERO)
			_animation.append(1.0 if native_pose else 0.0)
			_animation.append(unit.skeleton.swing_at if native_pose else 0.0)
			_animation.append(unit.skeleton.strike_until if native_pose else 0.0)
			_animation.append(float(unit.formation_index) if native_pose else 0.0)
			_animation.append(1.0 if native_pose and unit.velocity.length_squared() > 38.0 ** 2 else 0.0)
			_previous.append(unit.previous)
			_current.append(unit.position)
			_frame_native += 1
		else:
			if run == null or run.has_native:
				run = _new_run(_used)
				_used += 1
			if run.first == run.last:
				run.first = index
			run.last = index+1
		if unit.hp > 0.0 and (unit.active or not unit.undead):
			if unit.lead_aim != Vector2.INF and (unit.mobile_warning != null or battle.clock <= unit.aim_lock_until):
				_warnings.append(unit)
			if CombatHealthView.is_visible(unit,battle.clock):
				_health.append(index)
	# On a malformed native packet, render every unit with the old path.
	_snapshot_clock = -INF
	if not _renderer.submit(_ids,_parents,_textures,_rects,_regions,_axes,_origins,_colors,_facings,_animation,battle.clock,_previous,_current,fraction):
		_submit_failures += 1
		_renderer.clear()
		_used = 1
		run = _new_run(0)
		run.first = 0
		run.last = _layer.soldiers.size()
		_frame_native = 0
	else:
		_snapshot_clock = battle.clock
	for index in _runs.size():
		var item := _runs[index]
		if index >= _used:
			item.canvas.hide()
			continue
		var has_fallback := item.first < item.last
		if has_fallback or item.was_drawn:
			item.canvas.queue_redraw()
		item.was_drawn = has_fallback
	_prepared = true
	if not _floor_ready or _floor_view != view or _floor_field != battle.field:
		_floor_ready = true
		_floor_view = view
		_floor_field = battle.field
		_floor.queue_redraw()
	_ground.queue_redraw()
	queue_redraw()
	_overlay.queue_redraw()
	_arena._combat_profile.record("engine2_render_prepare",started)

func _draw_floor() -> void:
	if not _prepared:
		return
	var started: int = _arena._combat_profile.stamp()
	_arena._draw_field(_floor)
	_floor_redraws += 1
	_arena._combat_profile.record("engine2_render_floor",started)

func _draw_ground() -> void:
	if not _prepared:
		return
	var started: int = _arena._combat_profile.stamp()
	_arena._draw_engine2_background(_ground,fraction,player)
	_arena._combat_profile.record("engine2_render_background",started)

func _draw() -> void:
	if not _prepared:
		return
	var started: int = _arena._combat_profile.stamp()
	_arena._draw_engine2_troop_base(self,_layer,player)
	_arena._combat_profile.record("engine2_render_base",started)

func _draw_run(index: int) -> void:
	if not _prepared or index >= _used:
		return
	var run := _runs[index]
	var started: int = _arena._combat_profile.stamp()
	for i in range(run.first,run.last):
		_arena._draw_engine2_member(run.canvas,_layer.soldiers[i],_layer.points[i],player,_now)
		_fallback_draws += 1
	_draw_runs += 1
	_arena._combat_profile.record("engine2_render_fallback",started)

func _draw_overlay() -> void:
	if not _prepared:
		return
	var started: int = _arena._combat_profile.stamp()
	_arena._draw_engine2_troop_overlay(_overlay,_layer,fraction,_now,_health,_warnings)
	_arena._combat_profile.record("engine2_render_overlay",started)

func statistics() -> Dictionary:
	var result := _renderer.statistics()
	result["last_native_soldiers"] = _frame_native
	result["fallback_draws"] = _fallback_draws
	result["draw_runs"] = _draw_runs
	result["run_pool"] = _runs.size()
	result["floor_redraws"] = _floor_redraws
	result["snapshot_frames"] = _snapshot_frames
	result["submit_failures"] = _submit_failures
	return result

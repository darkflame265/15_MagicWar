extends "res://ui/combat/retained_battle_layer.gd"
## Stable per-unit ordering and native-owned render snapshots. Only the
## ordinary five roles are moved to the new body path. Death/rise and other
## roles retain their exact old drawing code in the same stable slot.
class Slot:
	var root: Node2D
	var pre: Node2D
	var body: Node2D
	var post: Node2D
	var unit: BattalionBattle.Soldier
	var point := Vector2.ZERO
	var native := false
	var before := false
	var after := false
	var was_before := false
	var was_after := false
	var pre_anchor := Vector2.ZERO
	var post_anchor := Vector2.ZERO
	var pre_clock := -INF
	var post_clock := -INF
	var pre_cacheable := false
	var post_cacheable := false
	var pre_aura_only := false

var snapshot_enabled := true
var native_batch := false
var pose_shadow := false
var direct_skeleton_source := false
var _unified := UnifiedTroopRenderer.new()
var _slots: Dictionary[int,Slot] = {}
var _ordered: Array[Slot] = []
var _native_slots: Array[Slot] = []
var _roster_order: Array[int] = []
var _configured := false
var _vel := PackedVector2Array()
var _front := PackedVector2Array()
var _locked := PackedVector2Array()
var _target := PackedVector2Array()
var _hit_direction := PackedVector2Array()
var _meta := PackedFloat64Array()
var _flags := PackedInt32Array()
var _last_clock := -INF
var _pose_checks := 0
var _pose_mismatches := 0
var _fallback_frames := 0
var _pre_draws := 0
var _post_draws := 0
var _slot_moves := 0
var _pre_reuses := 0
var _post_reuses := 0
const ATLASES := [SkeletonPose.ATLAS,TroopPose.SHIELD_ATLAS,TroopPose.SKELETON_SHIELD_ATLAS,TroopPose.ROYAL_ARCHER_ATLAS,TroopPose.SKELETON_ARCHER_ATLAS,TroopPose.ROYAL_MAGE_ATLAS,TroopPose.SKELETON_MAGE_ATLAS,TroopPose.ROYAL_CLERIC_ATLAS,TroopPose.SKELETON_CLERIC_ATLAS]

func attach(arena: Node2D) -> void:
	super.attach(arena)
	use_native_pose = true
	var rids: Array[RID] = []
	var sizes := PackedVector2Array()
	for atlas: Texture2D in ATLASES:
		rids.append(atlas.get_rid())
		sizes.append(atlas.get_size())
	_configured = _unified.configure(rids,sizes)
	if direct_skeleton_source:
		_unified.set_skeleton_source(_arena.battle.native_skeletons.runtime)

func release_native() -> void:
	_unified.clear()
	super.release_native()

func _ensure_slot(unit: BattalionBattle.Soldier) -> Slot:
	var id := unit.get_instance_id()
	if _slots.has(id):
		return _slots[id]
	var slot := Slot.new()
	slot.unit = unit
	slot.root = Node2D.new()
	add_child(slot.root)
	move_child(_overlay,get_child_count()-1)
	slot.pre = Node2D.new()
	slot.root.add_child(slot.pre)
	slot.body = Node2D.new()
	slot.root.add_child(slot.body)
	slot.post = Node2D.new()
	slot.root.add_child(slot.post)
	slot.pre.draw.connect(_draw_before.bind(slot))
	slot.post.draw.connect(_draw_after.bind(slot))
	_slots[id] = slot
	return slot

func _supported(squad: BattalionBattle.Squad, unit: BattalionBattle.Soldier) -> bool:
	if unit.hp <= 0.0 or (not unit.active and unit.undead):
		return false
	if squad.role == BattalionBattle.Role.SKELETON:
		return unit.skeleton != null
	if squad.role == BattalionBattle.Role.SHIELD:
		return true
	return squad.role in [BattalionBattle.Role.RANGED,BattalionBattle.Role.MAGE,BattalionBattle.Role.CLERIC] and (unit.undead or unit.team == 1)

func _pre_effect(unit: BattalionBattle.Soldier, squad: BattalionBattle.Squad, clock: float, point: Vector2) -> bool:
	return not _arena.use_batched_troop_rings or clock < unit.stun_until or unit.pursuit_assigned or (squad.role == BattalionBattle.Role.MAGE and not unit.undead) or (unit.team == 0 and _arena.player_shield.protects(player,point)) or unit.victory_healed_at > clock-ResurrectionFx.RECOVERY_DURATION

func _post_effect(unit: BattalionBattle.Soldier, squad: BattalionBattle.Squad, clock: float) -> bool:
	if squad.role == BattalionBattle.Role.MAGE:
		var formation_aim := not unit.pursuit_assigned and squad.state == BattalionBattle.State.AIM and not unit.firing_blocked and (unit.cover_slot < 0 or unit.peeking)
		var pursuit_aim := unit.pursuit_assigned and unit.responding
		var planted := unit.evade_point == Vector2.ZERO and (unit.lead_aim != Vector2.INF or formation_aim or pursuit_aim)
		var aiming := clock >= unit.stun_until and not unit.firing_blocked and (unit.mobile_warning != null or planted)
		if not unit.ward_points.is_empty() or clock < unit.ward_ready or (unit.ward_ready > 0.0 and clock-unit.ward_ready < BarrierCastFx.READY_FLASH_TIME) or (clock >= unit.stun_until and (aiming or unit.shot_flash_until > clock)):
			return true
	elif squad.role == BattalionBattle.Role.CLERIC:
		if unit.undead:
			if (unit.grave_cast_at < INF and unit.grave_target != null) or clock < unit.grave_ready:
				return true
		elif clock < unit.heal_ready or unit.heal_at >= 0.0 or (clock >= maxf(unit.stun_until,unit.blink_until) and unit.heal_ready > 0.0 and clock-unit.heal_ready < 0.22):
			return true
	return clock-unit.cleric_heal_at < 0.48 or unit.support.shielded(clock) or clock < unit.support.absorb_flash_until or clock < unit.support.heal_until or clock < unit.support.power_until or unit.support.aura_power or unit.slowed_until > clock

func _pack(slot: Slot, squad: BattalionBattle.Squad, index: int, clock: float) -> void:
	var unit := slot.unit
	var role := squad.role
	var flags := int(unit.undead) | (2 if unit.shield_hit else 0) | (4 if clock < unit.stun_until else 0)
	var front := squad.facing
	if unit.pursuit_heading != Vector2.ZERO:
		front = unit.pursuit_heading
	var locked := unit.attack_direction
	var target := Vector2.ZERO
	var swing := -INF
	var strike := -INF
	var pull := 0.0
	var recoil := 0.0
	if role == BattalionBattle.Role.SKELETON:
		var brain := unit.skeleton
		# A successful native commit publishes the exact brain state for
		# this tick. Legacy resets/interrupts increment its revision.
		# Do not copy facing or attack timers in this case.
		if direct_skeleton_source and brain.native_pose_clock == clock and brain.native_pose_revision == brain.native_revision:
			flags |= 512
		else:
			front = brain.facing
			swing = brain.swing_at
			strike = brain.strike_until
	elif role == BattalionBattle.Role.CLERIC:
		if unit.undead:
			if unit.grave_cast_at < INF and unit.grave_target != null:
				flags |= 128
				target = unit.position.direction_to(unit.grave_target.position)
				var progress := clampf(1.0-(unit.grave_cast_at-clock)/GravePriest.WINDUP,0.0,1.0)
				if progress >= ResurrectionFx.PRIEST_RELEASE:
					flags |= 64
		elif unit.heal_at >= 0.0 and unit.heal_patient != null:
			flags |= 32
			if clock >= unit.heal_at:
				flags |= 64
			if unit.heal_patient != unit and not unit.position.is_equal_approx(unit.heal_patient.position):
				target = unit.position.direction_to(unit.heal_patient.position)
	else:
		var glance := 0.0
		if squad.state == BattalionBattle.State.WATCH:
			var turn := sin(clock*0.93+unit.formation_index*1.17+unit.squad_index*0.81)
			glance = turn*turn*turn*0.14
			front = front.rotated(glance)
		if unit.ranged_facing != Vector2.ZERO:
			front = unit.ranged_facing
		if locked == Vector2.ZERO:
			locked = front
		if role == BattalionBattle.Role.SHIELD:
			front = unit.guard_facing if unit.guard_facing != Vector2.ZERO else front.rotated(-glance)
		else:
			var formation_aim := not unit.pursuit_assigned and squad.state == BattalionBattle.State.AIM and not unit.firing_blocked and (unit.cover_slot < 0 or unit.peeking)
			var pursuit_aim := unit.pursuit_assigned and unit.responding
			var planted := unit.evade_point == Vector2.ZERO and (unit.lead_aim != Vector2.INF or formation_aim or pursuit_aim)
			var about_to_release := clock >= unit.stun_until and unit.ward_points.is_empty() and (unit.mobile_warning != null or planted)
			var aiming := about_to_release and not unit.firing_blocked
			if aiming:
				flags |= 8
			var fire_time := unit.response_fire_at if unit.responding or unit.mobile_warning != null else squad.volley_at
			recoil = clampf((unit.shot_flash_until-clock)/0.12,0.0,1.0)
			if role == BattalionBattle.Role.RANGED:
				pull = clampf(1.0-(fire_time-clock)/BattalionBattle.windup(role),0.0,1.0) if about_to_release else 0.0
				if aiming or recoil > 0.0:
					front = locked
			elif not unit.ward_points.is_empty():
				flags |= 16
				target = unit.ward_points[unit.ward_points.size() >> 1]
	# Batching is allowed only across adjacent slots without any preceding
	# or following effects. Player shield can change between physics ticks.
	if not slot.before and not slot.after and not _arena.player_shield.active:
		flags |= 256
	_ids.append(unit.get_instance_id())
	_parents.append(slot.body.get_canvas_item())
	_previous.append(unit.previous)
	_current.append(unit.position)
	_vel.append(unit.velocity)
	_front.append(front)
	_locked.append(locked)
	_target.append(target)
	_hit_direction.append(unit.hit_direction)
	_meta.append(float(role))
	_meta.append(float(unit.team))
	_meta.append(float(unit.formation_index))
	_meta.append(float(unit.squad_index))
	_meta.append(unit.hit_at)
	_meta.append(swing)
	_meta.append(strike)
	_meta.append(pull)
	_meta.append(recoil)
	_meta.append(float(index))
	_flags.append(flags)
	_native_slots.append(slot)

func _sync_snapshot(battle: BattalionBattle) -> bool:
	_layer = _collect_single_slice(fraction)
	_ids.clear()
	_parents.clear()
	_previous.clear()
	_current.clear()
	_vel.clear()
	_front.clear()
	_locked.clear()
	_target.clear()
	_hit_direction.clear()
	_meta.clear()
	_flags.clear()
	_native_slots.clear()
	_ordered.clear()
	_health.clear()
	_warnings.clear()
	var order: Array[int] = []
	for index in _layer.soldiers.size():
		var unit: BattalionBattle.Soldier = _layer.soldiers[index]
		var squad := battle.squads[unit.squad_index]
		var slot := _ensure_slot(unit)
		slot.point = _layer.points[index]
		slot.native = _configured and _supported(squad,unit)
		slot.before = not slot.native or _pre_effect(unit,squad,battle.clock,slot.point)
		slot.after = slot.native and _post_effect(unit,squad,battle.clock)
		slot.root.show()
		order.append(unit.get_instance_id())
		_ordered.append(slot)
		if slot.native:
			_pack(slot,squad,index,battle.clock)
		if unit.hp > 0.0 and (unit.active or not unit.undead):
			if unit.lead_aim != Vector2.INF and (unit.mobile_warning != null or battle.clock <= unit.aim_lock_until):
				_warnings.append(unit)
			if CombatHealthView.is_visible(unit,battle.clock):
				_health.append(index)
	if order != _roster_order:
		var visible_ids := {}
		for index in order.size():
			visible_ids[order[index]] = true
			var slot: Slot = _slots[order[index]]
			if slot.root.get_index() != index:
				move_child(slot.root,index)
				_slot_moves += 1
		for id in _slots:
			if not visible_ids.has(id):
				_slots[id].root.hide()
		move_child(_overlay,get_child_count()-1)
		_roster_order.assign(order)
	return _configured and _unified.sync(_ids,_parents,_previous,_current,_vel,_front,_locked,_target,_hit_direction,_meta,_flags,battle.clock)

func prepare(frame_fraction: float, player_point: Vector2) -> void:
	var started: int = _arena._combat_profile.stamp()
	fraction = frame_fraction
	player = player_point
	_now = CombatEffects.now()
	_arena.spells.resurrection_fx.begin_draw()
	var battle: BattalionBattle = _arena.battle
	var view: Rect2 = _arena._view_bounds()
	var reuse: bool = snapshot_enabled and _prepared and _last_clock == battle.clock and _floor_view == view and view.grow(30.0).encloses(battle.field) and not _arena.player_shield.active and _layer.rise_markers.is_empty()
	if reuse:
		_snapshot_frames += 1
		for i in _ordered.size():
			var slot := _ordered[i]
			var unit := slot.unit
			slot.point = unit.previous.lerp(unit.position,fraction) if unit.hp > 0.0 else unit.position
			_layer.points[i] = slot.point
		for i in _layer.healers.size():
			var healer: BattalionBattle.Soldier = _layer.healers[i]
			_layer.healer_points[i] = healer.previous.lerp(healer.position,fraction)
	else:
		_last_clock = -INF
		if _sync_snapshot(battle):
			_last_clock = battle.clock
		else:
			_submit_failures += 1
			_unified.clear()
			_native_slots.clear()
			for slot in _ordered:
				slot.native = false
				slot.before = true
				slot.after = false
	if _last_clock != -INF and not _unified.render(fraction,_now,native_batch):
		_submit_failures += 1
		_last_clock = -INF
		_unified.clear()
		_native_slots.clear()
		for slot in _ordered:
			slot.native = false
			slot.before = true
			slot.after = false
	if pose_shadow and _last_clock != -INF:
		for i in _native_slots.size():
			var slot := _native_slots[i]
			var unit := slot.unit
			var ref := TroopPose.capture_plain_body(battle.squads[unit.squad_index],unit,slot.point,battle.clock,_now)
			var actual := _unified.pose_packet(i)
			_pose_checks += 1
			if ref.size() != 5 or actual.size() != 5:
				_pose_mismatches += 1
				continue
			var expected_transform: Transform2D = ref[3]
			var expected_color: Color = ref[4]
			if ref[0] != ATLASES[int(actual[0])] or ref[1] != actual[1] or ref[2] != actual[2] or not expected_transform.is_equal_approx(actual[3]) or not expected_color.is_equal_approx(actual[4]):
				_pose_mismatches += 1
	for slot in _ordered:
		_refresh_effects(slot,battle)
		if not slot.native:
			_fallback_frames += 1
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

# Keep effect commands when only translation changes. Do not translate
# world-anchored ward/priest casts, live hit flashes or dynamic protection.
func _refresh_effects(slot: Slot, battle: BattalionBattle) -> void:
	var unit := slot.unit
	var squad := battle.squads[unit.squad_index]
	var clock := battle.clock
	var cacheable: bool = slot.native and _now-unit.hit_at >= 0.12 and not _arena.player_shield.active
	var aura_only: bool = cacheable and squad.role == BattalionBattle.Role.MAGE and not unit.undead and _arena.use_batched_troop_rings and clock >= unit.stun_until and not unit.pursuit_assigned and unit.victory_healed_at <= clock-ResurrectionFx.RECOVERY_DURATION
	if slot.before and slot.was_before and cacheable and slot.pre_cacheable and ((aura_only and slot.pre_aura_only) or slot.pre_clock == clock):
		slot.pre.position = slot.point-slot.pre_anchor
		_pre_reuses += 1
	elif slot.before or slot.was_before:
		slot.pre.position = Vector2.ZERO
		slot.pre_anchor = slot.point
		slot.pre_clock = clock
		slot.pre_cacheable = cacheable
		slot.pre_aura_only = aura_only
		slot.pre.queue_redraw()
	var post_cacheable: bool = cacheable and unit.ward_points.is_empty() and not (unit.grave_cast_at < INF and unit.grave_target != null)
	if slot.after and slot.was_after and post_cacheable and slot.post_cacheable and slot.post_clock == clock:
		slot.post.position = slot.point-slot.post_anchor
		_post_reuses += 1
	elif slot.after or slot.was_after:
		slot.post.position = Vector2.ZERO
		slot.post_anchor = slot.point
		slot.post_clock = clock
		slot.post_cacheable = post_cacheable
		slot.post.queue_redraw()
	slot.was_before = slot.before
	slot.was_after = slot.after

func _draw_before(slot: Slot) -> void:
	if not _prepared or not slot.before:
		return
	var started: int = _arena._combat_profile.stamp()
	if slot.native:
		_arena._draw_unified_pre(slot.pre,slot.unit,slot.pre_anchor,player,_now)
		_pre_draws += 1
	else:
		_arena._draw_engine2_member(slot.pre,slot.unit,slot.pre_anchor,player,_now)
	_arena._combat_profile.record("engine2_render_fallback",started)

func _draw_after(slot: Slot) -> void:
	if not _prepared or not slot.after:
		return
	var started: int = _arena._combat_profile.stamp()
	_arena._draw_unified_post(slot.post,slot.unit,slot.post_anchor,_now)
	_post_draws += 1
	_arena._combat_profile.record("engine2_render_fallback",started)

func statistics() -> Dictionary:
	var result := _unified.statistics()
	result["last_native_soldiers"] = _native_slots.size()
	result["fallback_draws"] = _fallback_frames
	result["pre_draws"] = _pre_draws
	result["post_draws"] = _post_draws
	result["pre_reuses"] = _pre_reuses
	result["post_reuses"] = _post_reuses
	result["slot_moves"] = _slot_moves
	result["run_pool"] = _slots.size()
	result["floor_redraws"] = _floor_redraws
	result["snapshot_frames"] = _snapshot_frames
	result["pose_checks"] = _pose_checks
	result["pose_mismatches"] = _pose_mismatches
	result["submit_failures"] = _submit_failures
	return result

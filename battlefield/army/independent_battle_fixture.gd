extends Node2D
## Experimental independent native simulation. Intentionally isolated
## from campaign and labeled non-parity in every performance report.
const ATLASES := [SkeletonPose.ATLAS,TroopPose.SHIELD_ATLAS,TroopPose.SKELETON_SHIELD_ATLAS,TroopPose.ROYAL_ARCHER_ATLAS,TroopPose.SKELETON_ARCHER_ATLAS,TroopPose.ROYAL_MAGE_ATLAS,TroopPose.SKELETON_MAGE_ATLAS,TroopPose.ROYAL_CLERIC_ATLAS,TroopPose.SKELETON_CLERIC_ATLAS]
var host := IndependentBattleHost.new()
var valid := false
var pending_ticks := 0
var requested_ticks := 0
var max_pending_ticks := 0
var current_clock := 0.0
var current_counts := Vector2i.ZERO
var current_bullets := 0
var current_player_hp := -1.0
var draw_troops := true
var setup_error := ""
var terrain_edges := 0
var centralized := false

func _reject_setup(reason: String) -> bool:
	setup_error = reason
	valid = false
	host.shutdown()
	push_error("Independent battle diagnostic setup failed: " + reason)
	return false

func setup(battle: BattalionBattle, refill: bool, threaded: bool, render_units: bool, director := false) -> bool:
	centralized = director
	draw_troops = render_units
	setup_error = ""
	terrain_edges = 0
	var ids := PackedInt64Array()
	var points := PackedVector2Array()
	var facings := PackedVector2Array()
	var meta := PackedFloat64Array()
	for squad in battle.squads:
		for unit in squad.soldiers:
			# Native IDs are positive and local to this diagnostic roster.
			# RefCounted instance IDs can have the high bit set.
			ids.append(ids.size() + 1)
			points.append(unit.position)
			facings.append(squad.facing)
			meta.append(float(unit.team))
			meta.append(float(squad.role))
			meta.append(float(unit.squad_index))
			meta.append(float(unit.formation_index))
			meta.append(1.0 if unit.undead else 0.0)
			meta.append(unit.max_hp)
			meta.append(unit.hit_radius)
	var textures: Array[RID] = []
	for atlas: Texture2D in ATLASES:
		textures.append(atlas.get_rid())
	if not host.setup(ids,points,facings,meta,battle.field,refill,threaded,director):
		return _reject_setup("native roster rejected (%d units, field %s)" % [ids.size(),str(battle.field)])
	host.present(0.0,false)
	var frame: Dictionary = host.frame_info()
	current_counts = Vector2i(int(frame.get("allies",0)),int(frame.get("enemies",0)))
	if current_counts != battle.counts or current_counts.x <= 0 or current_counts.y <= 0:
		return _reject_setup("native roster %s does not match expected %s" % [str(current_counts),str(battle.counts)])
	if draw_troops and not host.configure_render(get_canvas_item(),textures):
		return _reject_setup("native renderer rejected atlas or canvas resources")
	valid = true
	return true

func advance_tick() -> void:
	if not valid:
		return
	requested_ticks += 1
	pending_ticks += 1
	# Bounded catch-up; rejected work is retried, never silently lost.
	max_pending_ticks = maxi(max_pending_ticks,pending_ticks)
	for i in mini(pending_ticks,3):
		if not host.request_tick():
			break
		pending_ticks -= 1

func configure_terrain(footprints: Array[PackedVector2Array], enable_detours := false, block_attacks := false, improve_motion := false) -> bool:
	var edges := PackedVector2Array()
	for polygon in footprints:
		for i in polygon.size():
			edges.append(polygon[i])
			edges.append(polygon[(i+1)%polygon.size()])
	if not valid or edges.is_empty() or not host.configure_terrain(edges,enable_detours,block_attacks,improve_motion):
		return false
	terrain_edges = edges.size()/2
	return true

func fire_player(origin: Vector2, direction: Vector2) -> bool:
	return valid and host.queue_player_shot(origin,direction)

func update_player_body(position: Vector2, radius: float) -> bool:
	return valid and host.queue_player_body(position,radius)

func present(fraction: float) -> void:
	if not valid:
		return
	host.present(fraction,draw_troops)
	var frame: Dictionary = host.frame_info()
	current_clock = float(frame.get("clock",0.0))
	current_counts = Vector2i(int(frame.get("allies",0)),int(frame.get("enemies",0)))
	current_bullets = int(frame.get("bullets",0))
	current_player_hp = float(frame.get("player_hp",-1.0))

func statistics() -> Dictionary:
	var result: Dictionary = host.statistics()
	result["fixture_valid"] = valid
	result["setup_error"] = setup_error
	result["requested_ticks"] = requested_ticks
	result["pending_ticks"] = pending_ticks
	result["max_pending_ticks"] = max_pending_ticks
	result["workload"] = "central_director_non_parity" if centralized else "independent_open_field_non_parity"
	result["terrain_edges"] = terrain_edges
	return result

func shutdown() -> void:
	valid = false
	host.shutdown()
	hide()

func _exit_tree() -> void:
	host.shutdown()

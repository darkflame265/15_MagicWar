extends "res://tests/engine6_resource_lifecycle_profile.gd"
var results: Array=[]
func sample(label: String) -> Dictionary:
	await settle()
	var row:=memory_state(label)
	var atlas=a._village_depth.resident_atlas
	row["atlas_bytes"]=atlas.bytes
	row["atlas_build_ms"]=atlas.build_ms
	row["atlas_ready"]=a._village_depth.resident_atlas_ready
	results.append(row)
	print("RESIDENT_LIFETIME ",JSON.stringify(row))
	return row

func run() -> void:
	a=load("res://battlefield/arena.tscn").instantiate()
	root.add_child(a)
	a.set_process(false)
	a.set_physics_process(false)
	a.set_process_input(false)
	a.set_process_unhandled_input(false)
	a.unlocks.saves_enabled=false
	if DisplayServer.get_name()=="headless" or a._development_maps==null:
		a.free()
		quit(2)
		return
	await drawn()
	a._close_development_maps()
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_NO_FOCUS,true)
	DisplayServer.window_set_size(Vector2i(2560,1440))
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps=0
	check(setup_normal(LOC.FOREST_PATH,0),"cold forest")
	await sample("forest_cold")
	check(setup_normal(LOC.VILLAGE_ENTRANCE,0),"entrance")
	await sample("entrance")
	# Actual adjacent-stage activation (without resetting the campaign).
	var entrance_id: int=a._village_depth.resident_atlas.texture.get_instance_id()
	a._activate_village_from(a.village.area,VillageA.new(),VillageA.ENTRY)
	check(a._village_depth.resident_atlas_ready and a._village_depth.resident_atlas.texture.get_instance_id()==entrance_id,"adjacent civilian stage reuses atlas")
	await sample("village")
	var old_atlas: WeakRef=weakref(a._village_depth.resident_atlas.texture)
	var raw_bytes: int=a._village_depth.resident_atlas.bytes
	a._activate_village_from(a.village.area,LordGate.new(),LordGate.APPROACH_START)
	var released:=await sample("gate_released")
	check(old_atlas.get_ref()==null and not released.atlas_ready,"noncivilian entry releases resident atlas")
	# Recreate the previous policy at exactly this unchanged gate state,
	# then release again; compare render memory, not raw image byte count.
	var atlas:=preload("res://ui/combat/resident_render_atlas.gd").new()
	var sources: Array[Texture2D]=[VillageA.ATLAS,VillageA.WORK,CivilianPose.ATLAS,CivilianPose.RESIDENTS,CivilianPose.FARMCOOK,CivilianPose.ENTRANCE_ATLAS,CivilianPose.ENTRANCE_PROFESSIONS,CivilianPose.STABLEHAND_B_TRAVEL]
	check(atlas.build(sources,[BattalionBattle.INFANTRY_HIT_RADIUS,CombatTarget.DEFAULT_HIT_RADIUS]),"pinned comparison atlas")
	a._village_depth.resident_atlas=atlas
	a._village_depth.resident_atlas_ready=true
	a._village_depth.resident_atlas_attempted=true
	atlas=null
	var retained:=await sample("gate_pinned_control")
	a._village_depth.release_resident_atlas()
	var after:=await sample("gate_released_again")
	check(retained.texture_bytes-after.texture_bytes>=retained.atlas_bytes,"render allocation released")
	check(after.texture_bytes==released.texture_bytes,"memory returns to original gate allocation")
	check(setup_normal(LOC.VILLAGE_ENTRANCE,0),"reenter")
	var rebuilt:=await sample("entrance_rebuilt")
	check(rebuilt.atlas_ready and rebuilt.atlas_bytes==raw_bytes,"rebuild same atlas size")
	check(setup_normal(LOC.FOREST_PATH,0),"reset to forest")
	var forest:=await sample("forest_reset")
	check(not forest.atlas_ready and forest.atlas_bytes==0,"reset releases atlas")
	a.free()
	await drawn()
	var output:=FileAccess.open("user://engine6_resident_atlas_lifetime.json",FileAccess.WRITE)
	if output!=null:
		output.store_string(JSON.stringify({"rows":results,"checks":checks,"failed":failed},"  "))
		output.close()
	else:failed=true
	print("RESIDENT_ATLAS_LIFETIME checks=",checks," failed=",failed)
	quit(int(failed))

extends Node2D
## Real-map native ownership boundary. The old roster is a dormant stage
## transfer record, NOT a second combat simulation. Import once, export once.
## Unsupported skills/bosses use the explicitly labeled previous engine.
const ATLASES := [SkeletonPose.ATLAS,TroopPose.SHIELD_ATLAS,TroopPose.SKELETON_SHIELD_ATLAS,TroopPose.ROYAL_ARCHER_ATLAS,TroopPose.SKELETON_ARCHER_ATLAS,TroopPose.ROYAL_MAGE_ATLAS,TroopPose.SKELETON_MAGE_ATLAS,TroopPose.ROYAL_CLERIC_ATLAS,TroopPose.SKELETON_CLERIC_ATLAS,GiantSkeletonPose.ATLAS,KnightPose.ATLAS,SkeletonPose.WARRIOR_ATLAS]
var host := IndependentBattleHost.new()
# Explicit diagnostic only. Both F5 and F10 reach this shared owner.
# Production remains Engine 6 until strict composition and scale approval.
const ResidentComposition=preload("res://battlefield/rendering/engine7/resident_composition.gd")
var _resident_requested:=false
var _resident_reference:Node2D
var _resident:ResidentComposition
var _resident_assets:Array[RID]=[]
var _resident_field:=Rect2()
var _resident_batch_mode:=-1
var _resident_error:=""
var _resident_accepts:=0
var _resident_fallbacks:=0
var records: Array[BattalionBattle.Soldier]=[]
var ids_by_unit: Dictionary={}
var valid:=false
var clock_offset:=0.0
var current_clock:=0.0
var counts:=Vector2i.ZERO
var bullet_count:=0
var raising:=false
var player_hp:=0.0
var shield_mana:=0.0
var auto_shield_active:=false
var _player_body_radius:=CombatTarget.DEFAULT_HIT_RADIUS
var import_count:=0
var terrain_segment_count:=0
var export_count:=0
var step_count:=0
var event_count:=0
var death_count:=0
var _last_events: Array=[]
var _battle_ref: WeakRef
var _legacy_tick_at_import:=0
var civilian_records: Array[BattalionBattle.Soldier]=[]
var specialist_mirror_count:=0
var specialist_intent_count:=0
var use_duel_batch:=true
var use_packed_mirror:=true
var duel_boss_id:=0
var duel_shots:=0
var duel_melee_hits:=0
var duel_escape_intents:=0
var _duel_beam_goals: Dictionary = {}
var _duel_beam_revision := -1
var duel_finalized:=false
var live_portal_release:=false
var _portal_wave: Array=[]
# Opt-in, bounded diagnostic for F5/F10. No roster scans on the default path.
var _knight_trace_ids: Array[int]=[]
var _knight_trace_state: Dictionary={}
var _knight_trace_lines:=0


func setup(battle: BattalionBattle,point: Vector2,hp: float,radius: float,boss: FieldBoss=null,ring_assets: Array[RID]=[],allow_pending:=false, director_recovery:=true, body_radius:float=-1.0) -> bool:
	if not host.has_method("campaign_sync") or not host.has_method("campaign_presentation_revision") or host.campaign_presentation_revision()<4 or battle.cover==null or hp<=0.0:
		return false
	live_portal_release=allow_pending and boss==null and host.has_method("campaign_portal_release") and host.has_method("campaign_portal_pending") and host.has_method("campaign_portal_clearance")
	if allow_pending and not live_portal_release:return false
	var ids:=PackedInt64Array()
	var points:=PackedVector2Array()
	var facings:=PackedVector2Array()
	var meta:=PackedFloat64Array()
	var ring_caps:=Vector2i.ZERO
	# Keep the existing 17/18-field protocol for ordinary formations.
	var specialized:=false
	for group in battle.squads:
		if not group.soldiers.is_empty() and group.soldiers[0].specialty!=BattalionBattle.Specialty.REGULAR:
			specialized=true
			break
	var knight_trace_enabled:=OS.get_environment("MAGICWAR_KNIGHT_TRACE")=="1"
	for squad in battle.squads:
		for unit in squad.soldiers:
			if (unit.deployment_pending and not live_portal_release) or unit.resurrection_pending or unit.max_hp<=0.0:
				return false
			var id:=records.size()+1
			records.append(unit)
			if unit.field_role!=BattalionBattle.Role.TRAVELER:
				ring_caps[unit.team]+=1
			if unit.field_role==BattalionBattle.Role.TRAVELER:
				civilian_records.append(unit)
			ids_by_unit[unit]=id
			if knight_trace_enabled and unit.field_role==BattalionBattle.Role.KNIGHT and _knight_trace_ids.size()<8:
				_knight_trace_ids.append(id)
			ids.append(id)
			points.append(unit.position)
			facings.append(unit.attack_direction if unit.field_role==BattalionBattle.Role.TRAVELER else (unit.skeleton.facing if unit.skeleton!=null else squad.facing))
			meta.append_array(PackedFloat64Array([unit.team,unit.field_role,unit.squad_index,unit.formation_index,int(unit.undead),unit.max_hp,unit.hit_radius,unit.hp,int(unit.active),1.0,-1,0,0,unit.army_rank,1.0,squad.escort,squad.rear_depth]))
			if specialized or live_portal_release:meta.append(float(unit.deployment_pending))
			if specialized:meta.append(float(unit.specialty))
	if boss!=null:
		duel_boss_id=records.size()+1
		ids.append(duel_boss_id)
		points.append(boss.position)
		facings.append(boss.aim)
		# BossProxy is a target in the army grid, not a second boss AI.
		meta.append_array(PackedFloat64Array([1,9,0,0,0,boss.max_hp,boss.hit_radius,boss.hp,int(boss.active),1.0,-1,0,0,0,1,-1,100]))
		if specialized:meta.append_array(PackedFloat64Array([0,0]))
	if ids.is_empty() or not host.setup(ids,points,facings,meta,battle.field,false,false,true,true):
		return false
	if not director_recovery and not host.configure_director_recovery(false):return false
	# Import ordinary support state once, never scan the dormant roster per tick.
	for i in records.size():
		var status := records[i].support
		if status.shield>0.0 or status.power_until>battle.clock:
			if not host.campaign_unit_support(i+1,status.shield,maxf(0.0,status.shield_until-battle.clock),maxf(0.0,status.power_until-battle.clock)):
				return false
	var edges:=PackedVector2Array()
	# FormationCover already registers footprint edges as ruins.
	for wall in battle.cover.ruins:
		edges.append_array(wall.points)
	if not host.configure_terrain(edges,true,true,true):
		return false
	terrain_segment_count=edges.size()/2
	if not host.campaign_landing_footprints(battle.cover.solid_footprints):
		return false
	var textures: Array[RID]=[]
	var sizes:=PackedVector2Array()
	for atlas: Texture2D in ATLASES:
		textures.append(atlas.get_rid())
		sizes.append(atlas.get_size())
	textures.append(BulletField.projectile_atlas().get_rid())
	var render_root:=get_canvas_item()
	# Shared default for normal campaign and Practice; headless and unsupported
	# renderer/build retain the native reference. Explicit reference wins.
	var renderer_args:=OS.get_cmdline_user_args()
	var resident_supported:=DisplayServer.get_name()!="headless" and RenderingServer.get_current_rendering_method()=="gl_compatibility" and ring_assets.size()==3 and host.has_method("engine7_present_layers") and host.has_method("engine7_resident_body_packet") and host.has_method("engine7_snapshot_matches")
	_resident_requested="--engine6-renderer" not in renderer_args and (resident_supported or "--engine7-resident" in renderer_args)
	if _resident_requested and resident_supported:
		_resident_reference=Node2D.new()
		_resident_reference.name="Engine6ReferenceCanvas"
		add_child(_resident_reference)
		render_root=_resident_reference.get_canvas_item()
		_resident_assets=ring_assets.duplicate()
		_resident_field=battle.field
	elif _resident_requested:
		_resident_error="unsupported renderer or native build"
	if not host.configure_render(render_root,textures) or not host.configure_body_batch(sizes):
		return false
	# Same capability policy in normal campaign and Practice. The native
	# host selects by visible workload, and keeps local rendering as fallback.
	if host.has_method("set_gpu_info_policy") and DisplayServer.get_name()!="headless" and RenderingServer.get_current_rendering_method()=="gl_compatibility":
		host.set_gpu_info_policy(2)
	if not ring_assets.is_empty() and not host.configure_team_rings(ring_assets,ring_caps.x,ring_caps.y,battle.field):
		return false
	_player_body_radius=body_radius if body_radius>0.0 else radius
	if not host.campaign_player_init(point,hp,_player_body_radius,radius):
		return false
	# Single native policy: ordinary stages cannot accidentally omit the
	# shared feature through a map-local default. Legacy switches exist
	# exclusively for explicit diagnostic comparison.
	var args:=OS.get_cmdline_user_args()
	if duel_boss_id==0 and "--legacy-pursuit" not in args and "--historical-director-fixture" not in args:
		battle.pursuit_enabled=true
		if not host.has_method("campaign_set_dynamic_pursuit"):
			push_error("Individual threat response requires the matching native DLL")
			return false
		if not host.call("campaign_set_dynamic_pursuit",true):
			return false
	elif not host.campaign_set_pursuit(battle.pursuit_enabled):
		return false
	# New mage projectiles are shared by ordinary campaign and boss support.
	# Keep the legacy path only for explicitly requested historical diagnostics.
	if "--legacy-mage-projectiles" not in args and "--historical-director-fixture" not in args:
		if not host.has_method("campaign_set_mage_projectiles") or not host.call("campaign_set_mage_projectiles",true):
			push_error("Mage projectiles require the matching native DLL")
			return false
	clock_offset=battle.clock
	current_clock=battle.clock
	player_hp=hp
	host.campaign_sync()
	_sync_frame()
	import_count+=1
	_battle_ref=weakref(battle)
	_legacy_tick_at_import=battle._tick
	valid=true
	return true

func _sync_frame() -> void:
	var frame: Dictionary=host.frame_info()
	current_clock=clock_offset+float(frame.get("clock",0.0))
	counts=Vector2i(int(frame.get("allies",0)),int(frame.get("enemies",0)))
	bullet_count=int(frame.get("bullets",0))
	raising=bool(frame.get("raising",false))
	shield_mana=float(frame.get("shield_mana",0.0))
	auto_shield_active=bool(frame.get("auto_shield_active",false))
	var hp:=float(frame.get("player_hp",-1.0))
	if hp>=0.0:
		player_hp=hp

func fire(point: Vector2,axis: Vector2,damage: float) -> bool:
	return valid and host.campaign_player_shot(point,axis,damage)

func weapon(type: int,point: Vector2,axis: Vector2,damage: float,speed: float,life: float,width: float=0.0) -> bool:
	return valid and host.campaign_player_weapon(type,point,axis,damage,speed,life,width)

func configure_shield(radius: float,mana: float,automatic:=false) -> bool:
	return valid and (bool(host.call("campaign_auto_shield",radius,mana)) if automatic else host.campaign_player_shield(radius,mana))

func advance(point: Vector2,radius: float,protected: bool,dash_time: float=0.0) -> bool:
	if not valid or not host.campaign_player_body(point,_player_body_radius,protected,dash_time,radius) or not host.request_tick():
		return false
	step_count+=1
	host.campaign_sync()
	_sync_frame()
	_trace_knight_combo()
	_last_events=host.campaign_events()
	event_count+=_last_events.size()
	return true

func _trace_knight_combo() -> void:
	if _knight_trace_ids.is_empty() or _knight_trace_lines>=256:
		return
	for id in _knight_trace_ids:
		var row: Array=host.campaign_special_visual(id)
		if row.size()<11:
			continue
		var state: Array=[row[0],row[6],row[7],row[8],row[9]]
		if _knight_trace_state.get(id,[])==state:
			continue
		_knight_trace_state[id]=state
		print("KNIGHT_COMBO_TRACE time=",current_clock," id=",id," mode=",row[0]," started=",row[6]," completed=",row[7]," reason=",row[8]," target=",row[9]," distance=",row[10])
		_knight_trace_lines+=1
		if _knight_trace_lines>=256:
			break

# The small specialist encounters retain their authored script decisions.
# Only their movement and attack intents cross the boundary; no legacy
# BattalionBattle.advance or legacy projectile simulation executes.
func civilian_hit(attacker: BattalionBattle.Soldier,target: CombatTarget,amount: float,point: Vector2,axis: Vector2) -> void:
	var id: int=ids_by_unit.get(attacker,0)
	var target_id: int=ids_by_unit.get(target,0)
	if target_id==0:
		var battle: BattalionBattle=_battle_ref.get_ref() as BattalionBattle
		if battle==null or target!=battle.player_target:
			return
	if host.campaign_external_hit(id,target_id,amount,point,axis):
		specialist_intent_count+=1

func submit_civilians() -> bool:
	for unit in civilian_records:
		if unit.hp>0.0 and unit.active:
			if not host.campaign_external_pose(ids_by_unit[unit],unit.position,unit.velocity,unit.attack_direction):
				return false
	return true

func mirror_specialist(battle: BattalionBattle) -> bool:
	if use_packed_mirror and host.has_method("campaign_roster_packet"):
		var packet: Array=host.campaign_roster_packet()
		var ids: PackedInt64Array=packet[0]
		var values: PackedFloat64Array=packet[1]
		if ids.size()!=records.size()+(1 if duel_boss_id>0 else 0) or values.size()!=ids.size()*16:return false
		for i in ids.size():
			if duel_boss_id>0 and ids[i]==duel_boss_id:continue
			var unit:=record_for(ids[i])
			if unit==null:return false
			var k:=i*16
			unit.previous=Vector2(values[k+13],values[k+14])
			unit.position=Vector2(values[k],values[k+1])
			unit.velocity=Vector2(values[k+2],values[k+3])
			if values[k+6]<unit.hp:
				unit.last_damage_at=battle.clock
				unit.hit_at=CombatEffects.now()
			unit.hp=values[k+6]
			unit.active=bool(values[k+7])
			unit.support.shield=values[k+8]
			unit.support.shield_until=clock_offset+values[k+9]
			unit.support.power_until=clock_offset+values[k+10]
			unit.stun_until=clock_offset+values[k+11]
			unit.slowed_until=clock_offset+values[k+12]
			var facing:=Vector2(values[k+4],values[k+5])
			unit.attack_direction=facing
			if unit.skeleton!=null:unit.skeleton.facing=facing
			if unit.field_role==BattalionBattle.Role.SHIELD:unit.guard_facing=facing
		specialist_mirror_count+=1
		return true
	var roster: Array=host.campaign_roster()
	if roster.size()!=records.size()+(1 if duel_boss_id>0 else 0):
		return false
	for row: Array in roster:
		if duel_boss_id>0 and row[0]==duel_boss_id:
			continue
		var unit:=record_for(row[0])
		if unit==null:
			return false
		unit.previous=row[11]
		unit.position=row[1]
		unit.velocity=row[2]
		if row[4]<unit.hp:
			unit.last_damage_at=battle.clock
			unit.hit_at=CombatEffects.now()
		unit.hp=row[4]
		unit.active=bool(row[5])
		unit.support.shield=row[6]
		unit.support.shield_until=clock_offset+float(row[7])
		unit.support.power_until=clock_offset+float(row[8])
		unit.stun_until=clock_offset+float(row[9])
		unit.slowed_until=clock_offset+float(row[10])
		unit.attack_direction=row[3]
		if unit.skeleton!=null:
			unit.skeleton.facing=row[3]
		if unit.field_role==BattalionBattle.Role.SHIELD:
			unit.guard_facing=row[3]
	specialist_mirror_count+=1
	return true

# The duel's existing C++ BulletSimulation is the only projectile owner.
# Sync its resolved HP/status, boss target and authored hazard escape requests
# into the native army loop; never run BattalionBattle.advance concurrently.
func submit_duel(battle: BattalionBattle,boss: FieldBoss,player: Vector2,hp: float,radius: float) -> bool:
	if duel_boss_id<=0:
		return false
	if not host.campaign_player_init(player,hp,_player_body_radius,radius):
		return false
	# Keep the old path available for diagnostic parity and older DLLs.
	var batch: bool=use_duel_batch and host.has_method("campaign_duel_batch")
	var rows: Array=[]
	var boss_row: Array=[duel_boss_id,boss.position,Vector2.ZERO,boss.aim,boss.hp,boss.active,Vector3.ZERO,Vector3.ZERO,Vector2.ZERO]
	if batch:
		rows.append(boss_row)
	elif not host.campaign_duel_state(duel_boss_id,boss.position,Vector2.ZERO,boss.aim,boss.hp,boss.active,Vector3.ZERO,Vector3.ZERO,Vector2.ZERO):
		return false
	var escape_count:=0
	var beam_hazard: bool=boss.has_method("beam_hazard_active") and boss.beam_hazard_active(battle.clock)
	if beam_hazard:
		if _duel_beam_revision!=boss._beam_path_revision:
			_duel_beam_revision=boss._beam_path_revision
			_duel_beam_goals.clear()
	elif not _duel_beam_goals.is_empty():
		_duel_beam_goals.clear()
		_duel_beam_revision=-1
	for unit in records:
		var id: int=ids_by_unit[unit]
		var status:=Vector3(maxf(0.0,maxf(unit.stun_until,unit.blink_until)-battle.clock),maxf(0.0,unit.slowed_until-battle.clock),float(is_finite(unit.last_damage_at)))
		var support:=Vector3(unit.support.shield,maxf(0.0,unit.support.shield_until-battle.clock),maxf(0.0,unit.support.power_until-battle.clock))
		var facing:=unit.guard_facing if unit.field_role==BattalionBattle.Role.SHIELD else unit.attack_direction
		var escape_status := Vector2.ZERO
		if unit.field_role == BattalionBattle.Role.CLERIC:
			escape_status = Vector2(clampf(unit.priest_escape_ready-battle.clock,0.0,BattalionBattle.PRIEST_ESCAPE_COOLDOWN),clampf(unit.priest_recover_until-battle.clock,0.0,BattalionBattle.PRIEST_ESCAPE_RECOVERY))
		var row: Array=[]
		if batch:
			row=[id,unit.position,unit.velocity,facing,unit.hp,unit.active,status,support,escape_status]
			rows.append(row)
		elif not host.campaign_duel_state(id,unit.position,unit.velocity,facing,unit.hp,unit.active,status,support,escape_status):
			return false
		if unit.team==0 and unit.hp>0.0 and unit.active and boss.hp>0.0:
			var hazard := Vector2.INF
			if beam_hazard:
				hazard = _duel_beam_goals.get(id,Vector2.INF)
				if not hazard.is_finite():
					hazard=boss.beam_escape_goal(unit.position,unit.hit_radius,battle.clock,battle.cover)
					if hazard.is_finite():
						_duel_beam_goals[id]=hazard
			if not hazard.is_finite():
				hazard=boss.pattern_field.escape_goal(unit.position,unit.hit_radius,battle.clock)
			if hazard.is_finite():
				if batch:
					row.append(hazard)
				elif not host.campaign_duel_escape(id,hazard):
					return false
				escape_count+=1
	if batch and not bool(host.call("campaign_duel_batch",rows)):
		return false
	duel_escape_intents+=escape_count
	return true

func apply_duel_events(battle: BattalionBattle,boss: FieldBoss,bullets: BulletField,spells: BattleSpells,now: float) -> bool:
	for event: Array in take_events():
		var kind: int=event[0]
		var unit:=record_for(event[1] if kind==19 else event[2])
		if kind==18:
			boss.take_damage(event[3],battle.clock)
			duel_melee_hits+=1
		elif kind==19 and unit!=null:
			var mage:=unit.field_role==BattalionBattle.Role.MAGE
			var contribution:=1 << (ArmyFormation.MAGE if mage else ArmyFormation.ARCHER) if unit.team==0 and unit.undead else 0
			var projectile_kind:=CounterEncounter.CHARGE_KIND if mage else CounterEncounter.ARROW_KIND
			if mage and int(event[2]) in [BulletField.MAGE_ORB_HUMAN,BulletField.MAGE_ORB_UNDEAD]:
				projectile_kind=int(event[2])
			bullets.spawn(event[4],event[5],unit.team,event[3],event[6],projectile_kind,false,Vector3.ZERO,contribution)
			duel_shots+=1
		elif kind==4 and unit!=null:
			unit.rise_until=battle.clock+SkeletonInfantry.RISE_TIME
			unit.last_damage_at=-INF
			unit.player_raised=event.size()>5 and event[1]==0
			if unit.player_raised:
				spells.resurrection_fx.add_player_landing(event[5],event[4],now)
		elif kind==12 and event[3]==0:
			spells.ready[2]=now
	if not mirror_specialist(battle):
		return false
	for squad in battle.squads:
		squad.count=0
		var best:=INF
		var point: Vector2=squad.center
		for unit in squad.soldiers:
			if unit.hp>0.0:
				squad.count+=1
				if not unit.deployment_pending and not unit.pursuit_assigned:
					var distance:=unit.position.distance_squared_to(squad.center)
					if distance<best:
						best=distance
						point=unit.position
		squad.center=point
	return true

func finalize_duel(battle: BattalionBattle) -> void:
	# The specialist records already contain the final boss projectile batch.
	# Do not overwrite it with the earlier native AI snapshot.
	for unit in records:
		if unit.hp<=0.0 and unit.team==0 and unit.undead and is_finite(unit.last_damage_at):
			unit.active=true
		if unit.hp>0.0 and not unit.active and not unit.deployment_pending and not battle._rising.has(unit):
			battle._rising.append(unit)
	duel_finalized=true

func take_events() -> Array:
	var events:=_last_events
	_last_events=[]
	return events

func record_for(id: int) -> BattalionBattle.Soldier:
	return records[id-1] if id>0 and id<=records.size() else null

func _release_resident(restore:=true)->void:
	if is_instance_valid(_resident):
		_resident.release(restore)
		_resident.free()
	_resident=null

func _prepare_resident(batch:bool)->void:
	if not is_instance_valid(_resident_reference):return
	var mode:=int(batch)
	if _resident_batch_mode==mode:return
	_release_resident()
	_resident_batch_mode=mode
	_resident=ResidentComposition.new()
	_resident.name="Engine7ResidentCanvas"
	add_child(_resident)
	var source:Array[Texture2D]=[]
	for atlas:Texture2D in ATLASES:source.append(atlas)
	if not _resident.configure(host,_resident_reference,_resident_field,source,_resident_assets,BulletField.projectile_atlas().get_size(),not batch):
		_resident_error=_resident.error if not _resident.error.is_empty() else "configure"
		_release_resident()

func present(fraction: float, view: Rect2=Rect2(),batch:=false, shield_center:=Vector2.ZERO,shield_radius:=0.0,warning_limit:=4) -> void:
	if valid:
		host.set_campaign_shield_visual(shield_center,shield_radius)
		if host.has_method("set_ranged_warning_limit"):
			host.call("set_ranged_warning_limit",warning_limit)
		if is_instance_valid(_resident_reference):
			_prepare_resident(batch)
			if is_instance_valid(_resident):
				if _resident.present(fraction,view):
					_resident_accepts+=1
					_resident_error=""
				else:
					_resident_fallbacks+=1
					_resident_error=_resident.error
				return # Composition already refreshed the reference on rejection.
		host.present(fraction,true,view,batch)

func handoff(battle: BattalionBattle,allow_portal_reserve:=false) -> bool:
	if not valid or not _portal_wave.is_empty() or (allow_portal_reserve and not live_portal_release):
		return false
	host.campaign_sync()
	var roster: Array=host.campaign_roster()
	if roster.size()!=records.size():
		return false
	# Preflight the whole roster before modifying the dormant records.
	# The explicit post-clear reserve exception is never an active body.
	for row: Array in roster:
		var unit:=record_for(row[0])
		if unit==null:return false
		if live_portal_release and bool(host.call("campaign_portal_pending",row[0]))!=unit.deployment_pending:return false
		if unit.deployment_pending and (not allow_portal_reserve or row[5] or row[4]<=0.0):return false
	# Export at the stage boundary ONLY. Native owns all HP/poses until here.
	for row: Array in roster:
		var unit:=record_for(row[0])
		unit.position=row[1]
		unit.previous=unit.position
		unit.velocity=row[2]
		unit.hp=row[4]
		unit.support.shield=row[6]
		unit.support.shield_until=clock_offset+float(row[7])
		unit.support.power_until=clock_offset+float(row[8])
		# Fallen undead remain deployed graves. Living units still rising
		# must finish their original timer in the legacy victory phase.
		unit.active=bool(row[5]) or (unit.hp<=0.0 and unit.team==0 and unit.undead and is_finite(unit.last_damage_at))
		if unit.hp>0.0 and not unit.active and not unit.deployment_pending and not battle._rising.has(unit):
			battle._rising.append(unit)
		if unit.skeleton!=null:
			unit.skeleton.facing=row[3]
			unit.skeleton.interrupt_attack()
		if unit.field_role==BattalionBattle.Role.SHIELD:
			unit.guard_facing=row[3]
	battle.clock=current_clock
	battle.counts=counts
	for squad in battle.squads:
		squad.count=0
		for unit in squad.soldiers:
			if unit.hp>0.0:
				squad.count+=1
		squad.center=battle._live_center(squad)
	export_count+=1
	return true

func statistics() -> Dictionary:
	var result: Dictionary=host.statistics()
	if _resident_requested:
		result["engine7_resident_requested"]=true
		result["engine7_resident_active"]=is_instance_valid(_resident) and _resident.active
		result["engine7_resident_accepted_frames"]=_resident_accepts
		result["engine7_resident_fallback_frames"]=_resident_fallbacks
		result["engine7_resident_error"]=_resident_error
	result["imports"]=import_count
	result["terrain_segments"]=terrain_segment_count
	result["exports"]=export_count
	result["script_steps"]=step_count
	result["script_events"]=event_count
	result["script_deaths"]=death_count
	result["roster_size"]=records.size()
	result["specialist_mirrors"]=specialist_mirror_count
	result["civilian_intents"]=specialist_intent_count
	result["civilian_count"]=civilian_records.size()
	result["duel_adapter"]=duel_boss_id>0
	result["duel_shots"]=duel_shots
	result["duel_melee_hits"]=duel_melee_hits
	result["duel_escape_intents"]=duel_escape_intents
	result["duel_finalized"]=duel_finalized
	var battle: BattalionBattle=_battle_ref.get_ref() as BattalionBattle if _battle_ref!=null else null
	result["legacy_ai_ticks"]=battle._tick-_legacy_tick_at_import if battle!=null else -1
	return result

func shutdown() -> void:
	valid=false
	_release_resident(false)
	host.shutdown()
	records.clear()
	civilian_records.clear()
	ids_by_unit.clear()
	_last_events.clear()
	hide()

func _exit_tree() -> void:
	host.shutdown()

func propose_portal_release(deployment,battle: BattalionBattle,point: Vector2,clock: float) -> bool:
	if not live_portal_release:return true
	if not _portal_wave.is_empty():return false
	if deployment.live_wave_due(clock):
		_portal_wave=deployment.propose_live_wave(battle,point,clock,host.campaign_occupants())
	if _portal_wave.is_empty() and deployment.live_clearance_due(clock):
		var id: int=ids_by_unit.get(deployment.queue[deployment.index],0)
		if id==0 or not host.call("campaign_portal_clearance",id,deployment.live_clearance_points,deployment.forward):return false
		deployment.live_yield_requests+=1
	for row in _portal_wave:
		var id: int=ids_by_unit.get(row[0],0)
		if id==0 or not host.call("campaign_portal_release",id,row[2],deployment.forward,deployment.exit_spread(row[1],row[2])):return false
	return true

func confirm_portal_release(deployment,battle:BattalionBattle) -> bool:
	if not live_portal_release or _portal_wave.is_empty():return true
	var accepted:=0
	var rejected:=false
	for row in _portal_wave:
		if host.call("campaign_portal_pending",ids_by_unit[row[0]]):
			rejected=true
		else:
			if rejected:return false
			accepted+=1
	var ok: bool=deployment.commit_live_wave(_portal_wave,accepted,current_clock,battle)
	_portal_wave.clear()
	return ok

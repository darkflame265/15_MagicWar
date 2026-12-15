extends SceneTree
# Authored-map fixed physics workload. No process/draw loop or GPU measurements.
const Ledger=preload("res://systems/operation_ledger.gd")
const Recorder=preload("res://systems/render_command_recorder.gd")
const Probe=preload("res://tests/engine6_native_render_probe.gd")
const LOC=DevelopmentMapMenu.Location
const CASES=[["forest",LOC.FOREST_PATH,0],["entrance",LOC.VILLAGE_ENTRANCE,0],["village",LOC.VILLAGE_A,0],["gate",LOC.LORD_GATE,0],["courtyard",LOC.LORD_COURTYARD,0],["hall",LOC.LORD_HALL,0],["boss1",LOC.LORD_DUEL,1],["boss2",LOC.LORD_DUEL,2]]
const SEED:=20261210
const TICKS:=240
const ROUTE=["route.initializations","route.selection_slots","route.expansions","route.link_slots","route.visibility_requests","route.static_link_requests","route.static_link_misses","route.clear_travel_calls"]
const NATIVE=["candidate_checks","projectile_candidates","director_updates","director_cells","director_commands","buffer_reallocations","completed","detour_requests","detour_found","terrain_projectile_blocks","terrain_melee_blocks","specialist_mirrors","civilian_intents","duel_shots","duel_melee_hits","duel_escape_intents"]
const EXTRA=["map.escape_work","map.movement_work","map.shield_samples","map.bullet_samples","map.weapon_requests"]
var checks:=0
var failures:=0
var rows: Array=[]
var native_probe:=false
# Companion schema keeps historical operation evidence unchanged.
var work_cost:=false
var projectile_style_pair:=false
var projectile_pool_pair:=false
var collision_bounds_pair:=false
var shield_bounds_pair:=false
var fx_geometry_pair:=false
var fx_geometry_rows: Array=[]
var collision_bounds_rows: Array=[]
var projectile_style_rows: Array=[]
var fixed_route_budget:=false
var work_rows: Array=[]
const PRESENT_FRACTIONS=[0.0,0.25,0.5,0.75]
const TIME_SUFFIXES=["samples","cpu_samples","cycle_samples","cpu_ns","cycles"]

func clock_totals() -> Dictionary:
	return {"samples":0,"cpu_samples":0,"cycle_samples":0,"cpu_ns":0,"cycles":0,"wall_us":0}

func accumulate_clock(totals: Dictionary,before: PackedInt64Array,after: PackedInt64Array,wall_us: int) -> void:
	totals.samples+=1
	totals.wall_us+=wall_us
	var flags: int=before[0]&after[0]
	if (flags&1)!=0 and after[1]>=before[1]:
		totals.cpu_samples+=1
		totals.cpu_ns+=after[1]-before[1]
	if (flags&2)!=0 and after[2]>=before[2]:
		totals.cycle_samples+=1
		totals.cycles+=after[2]-before[2]

func counter_delta(before: Dictionary,after: Dictionary) -> Dictionary:
	var result: Dictionary={}
	for k in after:
		result[k]=int(after[k])-int(before[k])
	return result

func counter_add(total: Dictionary,delta: Dictionary) -> void:
	for k in delta:
		total[k]=int(total.get(k,0))+int(delta[k])

var native_rows: Array=[]
var probe_checks:=0
var route_detail_probe:=false
var route_detail_rows: Array=[]
func _initialize() -> void:
	run.call_deferred()
func check(ok: bool,label: String) -> bool:
	checks+=1
	if not ok:
		failures+=1
		printerr("FAIL ",label)
	return ok
func probe_check(ok: bool,label: String) -> void:
	probe_checks+=1
	if not ok:
		failures+=1
		printerr("FAIL native probe ",label)

func probe_shield(s: PlayerShield,center: Vector2,now: float,ledger: RefCounted,h: HashingContext) -> void:
	var actual:=Probe.capture(s,center,now)
	var reference:=Recorder.new()
	s.draw_impact_reference(reference,center,now)
	probe_check(actual.reset and actual.counts==reference.ledger.snapshot() and Probe.parity(reference.primitives,actual.primitives).ok,"shield command parity")
	for metric in Recorder.METRICS:ledger.add(metric,actual.counts[metric])
	h.update(var_to_bytes(actual.raw))

func digest(value: Variant) -> String:
	var h:=HashingContext.new()
	h.start(HashingContext.HASH_SHA256)
	h.update(var_to_bytes(value))
	return h.finish().hex_encode()
func shield_state(s: PlayerShield) -> Array:
	return [s.active,s.radius,s.ink,s.enhanced,s._raised_at,s._released_at,s._shattered_at,s._ripples.duplicate(),s._purges.duplicate()]
func snapshot(a,phase: int) -> Array:
	var stats: Dictionary=a._engine6.statistics()
	var civ: Array=[]
	if a.village!=null:
		for person in a.village.civilians:
			civ.append([person.state,person.body.position,person.body.hp,person.goal,person.shelter_slot,person.body.travel.path])
	var travelers: Array=[]
	if a.forest_start:
		for t in a.forest.travelers:travelers.append([t.body.position,t.body.hp,t.body.travel.path])
	var state: Array=[stats.checksum,stats.snapshot_tick,a._engine6.host.campaign_roster(),a.player_hp,a.bodies[0],a.battle.counts,a.barriers.clock,a.barriers.mana,shield_state(a.player_shield),civ,travelers,a._engine6.bullet_count]
	if phase>0:
		var b=a.field_boss
		state.append([b.hp,b.phase,b.awakening,b.spell,b.wave,b.next_at,b._pattern_rng.state,b.blades.rng.state,b.pattern_field.hazards,shield_state(b.personal_shield.shield),a.bullets.count])
	return state
func step(a) -> void:
	CombatEffects._profile_clock_usec+=16667
	a._physics_process(1.0/60.0)
# On each real boss physics snapshot compare both render-buffer policies.
# Alternate call order; compare raw bytes, not just float equality.
# Paired native buffer production + real MultiMesh API submissions on the
# same active physics state. Headless measures caller CPU, not GPU upload.
func measure_projectile_pool(sim: BulletSimulation,capacity: int,tick: int,totals: Array,meshes: Array,host: IndependentBattleHost) -> void:
	var outputs: Array=[[],[]]
	for k in 2:
		var mode: int=(tick+k+int("--reverse-order" in OS.get_cmdline_user_args()))%2
		var mesh: MultiMesh=meshes[mode]
		if mesh.instance_count!=capacity:mesh.instance_count=capacity
		var before: Dictionary=sim.work_statistics()
		var stamp:=host.work_thread_stamp()
		outputs[mode]=sim.render_buffers(capacity,mode)
		mesh.set_buffer_interpolated(outputs[mode][0],outputs[mode][1])
		var finish:=host.work_thread_stamp()
		var after: Dictionary=sim.work_statistics()
		var total: Dictionary=totals[mode]
		total["submit_cycles"]=int(total.get("submit_cycles",0))+int(finish[2])-int(stamp[2])
		for key in ["buffer_calls","buffer_live_rows","buffer_capacity_rows","buffer_bytes","buffer_cycles","buffer_cycle_samples","buffer_resize_calls","buffer_storage_reuses","buffer_cow_relocations","buffer_tail_rows_written"]:
			total[key]=int(total.get(key,0))+int(after[key])-int(before[key])
	check(outputs[0][0].to_byte_array()==outputs[1][0].to_byte_array() and outputs[0][1].to_byte_array()==outputs[1][1].to_byte_array(),"exact current/previous pooled bytes tick "+str(tick))

func measure_projectile_style(sim: BulletSimulation,capacity: int,tick: int,totals: Array) -> void:
	var outputs: Array=[[],[]]
	for k in 2:
		var mode: int=(tick+k+int("--reverse-order" in OS.get_cmdline_user_args()))%2
		sim.set_projectile_style_table(mode==1)
		var before: Dictionary=sim.work_statistics()
		outputs[mode]=sim.render_buffers(capacity,0)
		var after: Dictionary=sim.work_statistics()
		var total: Dictionary=totals[mode]
		for key in ["buffer_calls","buffer_live_rows","buffer_capacity_rows","buffer_bytes","buffer_cycles","buffer_cycle_samples"]:
			total[key]=int(total.get(key,0))+int(after[key])-int(before[key])
	check(outputs[0][0].to_byte_array()==outputs[1][0].to_byte_array() and outputs[0][1].to_byte_array()==outputs[1][1].to_byte_array(),"exact current/previous projectile bytes tick "+str(tick))
	# Leave the production policy selected outside the timed comparison.
	sim.set_projectile_style_table(true)

func visit(spec: Array) -> void:
	var label: String=spec[0]
	var phase: int=spec[2]
	seed(SEED)
	CombatEffects._profile_clock_usec=100000000
	var a=load("res://battlefield/arena.tscn").instantiate()
	root.add_child(a)
	a.set_process(false)
	a.set_physics_process(false)
	a.set_process_input(false)
	a.set_process_unhandled_input(false)
	a.unlocks.saves_enabled=false
	a.rng.seed=SEED
	a._recruitment_session_seed=SEED
	a._development_maps._campaign_ai.select(5)
	a._development_maps._campaign_record.button_pressed=false
	a._start_development_map(spec[1],true)
	# Freeze the authored measurement input, not the production scheduler.
	a._entry_map().deployment.use_reference_timing=not (projectile_style_pair or projectile_pool_pair or collision_bounds_pair or shield_bounds_pair or fx_geometry_pair)
	a.set_process(false)
	a.set_physics_process(false)
	a.combat_fx._rng.seed=SEED
	if "--compact-projectile-buffer" in OS.get_cmdline_user_args():a.bullets.use_compact_render_capacity=true
	if "--legacy-projectile-buffer" in OS.get_cmdline_user_args():a.bullets.use_compact_render_capacity=false
	if "--candidate-terrain" in OS.get_cmdline_user_args():
		a.battle.cover.use_extended_sweep_grid=not "--legacy-sweep-grid" in OS.get_cmdline_user_args()
	a.battle.cover.reuse_navigation_wall_list=not "--legacy-navigation-scope" in OS.get_cmdline_user_args()
	if "--candidate-terrain" in OS.get_cmdline_user_args():
		a.battle.cover.use_prepared_footprint_edges=not "--legacy-footprint-edges" in OS.get_cmdline_user_args()
	a.bullets._simulation.set_wall_filtering(not "--legacy-wall-scan" in OS.get_cmdline_user_args())
	a.bullets._simulation.set_touched_grid(not "--legacy-grid-clear" in OS.get_cmdline_user_args())
	a.bullets._simulation.set_sparse_grid(not "--legacy-grid-traversal" in OS.get_cmdline_user_args())
	a.bullets._simulation.set_row_span(not "--legacy-row-span" in OS.get_cmdline_user_args())
	if "--wall-rows" in OS.get_cmdline_user_args():a.bullets._simulation.set_wall_rows(true)
	if "--legacy-wall-rows" in OS.get_cmdline_user_args():a.bullets._simulation.set_wall_rows(false)
	if "--legacy-shield-terms" in OS.get_cmdline_user_args():a.bullets._simulation.set_shield_term_reuse(false)
	var civilian: bool=label in ["entrance","village"]
	var budget_fixture: bool=civilian and (not work_cost or fixed_route_budget)
	if budget_fixture:
		a.village.use_escape_operation_budget=true
		a.battle.cover.use_route_operation_budget=true
	a.player_target.max_hp=10000.0
	a.player_hp=10000.0
	for squad in a.battle.squads:
		for u in squad.soldiers:
			u.max_hp=10000.0
			u.hp=10000.0
	a._director_recovery_for_fixture = not "--historical-director-fixture" in OS.get_cmdline_user_args()
	a._begin_entry_combat()
	var deployment_ticks:=0
	# Finish authored pre-import landing queues before the common warmup.
	while not is_instance_valid(a._engine6) and deployment_ticks<720 and not a._engine6_failed:
		step(a)
		deployment_ticks+=1
	if not check(is_instance_valid(a._engine6),"native ready "+label):
		a.free()
		return
	if phase>0:
		a.field_boss._pattern_rng.seed=SEED
		a.field_boss.blades.rng.seed=SEED+1
		a.field_boss.max_hp=20000.0
		a.field_boss.hp=20000.0
	var warmup:=60
	if phase==2:
		a.field_boss.begin_awakening(a.barriers.clock)
		warmup=165
	for i in warmup:step(a)
	if phase>0:check(a.field_boss.phase==phase and not a.field_boss.awakening,"phase ready "+label)
	var ledger:=Ledger.new()
	ledger.initialize(ROUTE+EXTRA+Recorder.METRICS)
	a.battle.cover.operation_ledger=ledger
	var detail:=Ledger.new()
	if route_detail_probe:
		detail.initialize(FormationCover.ROUTE_DETAIL_METRICS)
		a.battle.cover.route_detail_ledger=detail
	var initial: Dictionary=a._engine6.statistics()
	var host: IndependentBattleHost=a._engine6.host
	if "--batch-overlay-rects" in OS.get_cmdline_user_args():host.set_overlay_rect_batch(true)
	if "--prepared-health" in OS.get_cmdline_user_args():host.set_health_style_cache(true)
	if "--legacy-sprite-lookup" in OS.get_cmdline_user_args():host.set_sprite_lookup_reuse(false)
	if "--snapshot-cache-off" in OS.get_cmdline_user_args():host.set_snapshot_render_cache(false)
	var main_step:=clock_totals()
	var main_present:=clock_totals()
	var native_before: Dictionary={}
	var bullet_work: Dictionary={}
	if work_cost:
		if not check(host.has_method("work_statistics") and a.bullets._simulation.has_method("work_statistics"),"work profiling ABI "+label):
			a.free()
			return
		host.set_work_profiling(true)
		a.bullets._simulation.set_work_profiling(true)
		native_before=host.work_statistics()
		check(host.work_thread_stamp()[0]==3,"Windows thread clocks available "+label)

	var probe_ledger:=Ledger.new()
	var probe_hash:=HashingContext.new()
	if native_probe:
		probe_ledger.initialize(Recorder.METRICS)
		probe_hash.start(HashingContext.HASH_SHA256)
	if native_probe or work_cost:a.bullets._simulation.set_operation_counting(true)
	var start_state:=snapshot(a,phase)
	var target:=Vector2.INF
	for u in a._engine6.records:
		if u.team==1:
			target=a._engine6.host.campaign_unit(a._engine6.ids_by_unit[u])[1]
			break
	var trace:=HashingContext.new()
	trace.start(HashingContext.HASH_SHA256)
	var visuals:=HashingContext.new()
	visuals.start(HashingContext.HASH_SHA256)
	var peak:=0
	var peak_escape:=0
	var peak_move:=0
	var min_units: int=a.battle.counts.x+a.battle.counts.y
	var processed:=0
	var style_totals: Array=[{},{}]
	var fx_totals: Array=[{},{}]
	if fx_geometry_pair:
		check(host.fx_geometry_enabled(),"production FX geometry default "+label)
		host.set_work_profiling(true)
	var pool_meshes: Array=[]
	var collision_peer: BulletSimulation
	if collision_bounds_pair or shield_bounds_pair:
		var sim: BulletSimulation=a.bullets._simulation
		collision_peer=BulletSimulation.new()
		if shield_bounds_pair:
			check(sim.shield_bounds_enabled(),"production shield bounds default "+label)
			collision_peer.set_shield_bounds(false)
		else:
			check(sim.body_bounds_enabled(),"production bounds default "+label)
			collision_peer.set_body_bounds(false)
		for b in [sim,collision_peer]:
			b.set_operation_counting(not "--uncounted" in OS.get_cmdline_user_args())
			b.set_work_profiling(true)
		sim.set_collision_probe(collision_peer,"--reverse-order" in OS.get_cmdline_user_args())
	if projectile_pool_pair:
		check(a.bullets._simulation.render_buffer_pool_enabled(),"default projectile pool policy active "+label)
		a.bullets._simulation.set_work_profiling(true)
		a.bullets._simulation.set_render_buffer_pool(false)
		for i in 2:
			var m:=MultiMesh.new()
			m.transform_format=MultiMesh.TRANSFORM_2D
			m.use_colors=true
			var quad:=QuadMesh.new()
			quad.size=Vector2.ONE*BulletField.DISPLAY_DIAMETER
			m.mesh=quad
			pool_meshes.append(m)
	if projectile_style_pair:
		a.bullets._simulation.set_work_profiling(true)
		check(a.bullets._simulation.projectile_style_table_enabled(),"default projectile style policy active "+label)
	var previous_route_clock: float=a.battle.cover._route_tick
	var window_start:=host.work_thread_stamp() if work_cost else PackedInt64Array()
	var window_wall:=Time.get_ticks_usec() if work_cost else 0
	for tick in TICKS:
		if tick==90:a.player_shield.press(a.barriers.mana[0])
		if tick==150:a.player_shield.release()
		if phase==0 and target.is_finite() and tick%36==0 and a.barriers.clock>=a.fire_at:
			a.weapons.selected=BattleWeapons.Weapon.LASER
			a._engine6_fire_weapon(a.bodies[0].direction_to(target))
			ledger.add("map.weapon_requests")
		var bullet_before: Dictionary={}
		var cpu_before:=PackedInt64Array()
		var wall_before:=0
		if work_cost:
			bullet_before=a.bullets._simulation.work_statistics()
			cpu_before=host.work_thread_stamp()
			wall_before=Time.get_ticks_usec()
		step(a)
		if work_cost:
			var elapsed:=Time.get_ticks_usec()-wall_before
			accumulate_clock(main_step,cpu_before,host.work_thread_stamp(),elapsed)
			counter_add(bullet_work,counter_delta(bullet_before,a.bullets._simulation.work_statistics()))
		if not is_instance_valid(a._engine6) or a.player_hp<=0:break
		processed+=1
		if fx_geometry_pair:
			var shield_radius: float=a.player_shield.radius if a.player_shield.active else 0.0
			for k in 2:
				var mode: int=(k+tick+int("--reverse-order" in OS.get_cmdline_user_args()))%2
				host.set_fx_geometry(mode==1)
				a._engine6.present(0.0,a.battle.field,a._engine6.records.size()>=1000,a.old_player,shield_radius)
				var before: Dictionary=host.work_statistics()
				var geom: Dictionary=host.fx_geometry_statistics()
				for fraction in [.25,.5,.75,1.0]:
					a._engine6.present(fraction,a.battle.field,a._engine6.records.size()>=1000,a.old_player.lerp(a.bodies[0],fraction),shield_radius)
				var after: Dictionary=host.work_statistics()
				var g: Dictionary=host.fx_geometry_statistics()
				for key in ["present_cycles","present_cycle_samples","render_draw_commands","render_clears","render_polyline_points"]:
					fx_totals[mode][key]=int(fx_totals[mode].get(key,0))+int(after[key])-int(before[key])
				for key in geom:
					fx_totals[mode][key]=int(fx_totals[mode].get(key,0))+int(g[key])-int(geom[key])
		if projectile_style_pair:
			measure_projectile_style(a.bullets._simulation,a.bullets._capacity,tick,style_totals)
		if projectile_pool_pair:
			measure_projectile_pool(a.bullets._simulation,a.bullets._capacity,tick,style_totals,pool_meshes,host)
		if work_cost:
			# Real native renderer command generation, fixed full-field view,
			# four authored fractions per tick. No GPU draw or wall-rate scheduling.
			var shield_radius: float=a.player_shield.radius if a.player_shield.active else 0.0
			var pre:=host.work_thread_stamp()
			var wall:=Time.get_ticks_usec()
			for fraction: float in PRESENT_FRACTIONS:
				a._engine6.present(fraction,a.battle.field,a._engine6.records.size()>=1000,a.old_player.lerp(a.bodies[0],fraction),shield_radius)
			var elapsed:=Time.get_ticks_usec()-wall
			accumulate_clock(main_present,pre,host.work_thread_stamp(),elapsed)
		trace.update(var_to_bytes(snapshot(a,phase)))
		peak=maxi(peak,a.bullets.count if phase>0 else a._engine6.bullet_count)
		min_units=mini(min_units,a.battle.counts.x+a.battle.counts.y)
		if civilian:
			var escape: int=a.village.last_escape_work
			var move: int=a.battle.cover._route_work.spent if a.battle.cover._route_tick!=previous_route_clock and a.battle.cover._route_work!=null else 0
			previous_route_clock=a.battle.cover._route_tick
			ledger.add("map.escape_work",escape)
			ledger.add("map.movement_work",move)
			peak_escape=maxi(peak_escape,escape)
			peak_move=maxi(peak_move,move)
		# Sample authored script reference commands and actual live projectile
		# render-buffer data; these are extra diagnostic reads, not draw calls.
		if tick%12==0:
			var sink:=Recorder.new()
			a.player_shield.draw_impact_reference(sink,a.bodies[0],CombatEffects.now())
			if phase>0:
				a.field_boss.personal_shield.shield.draw_impact_reference(sink,a.field_boss.anchor+a.field_boss.BODY_OFFSET,CombatEffects.now())
				var buffers: Array=a.bullets._simulation.render_buffers(a.bullets.count)
				visuals.update(var_to_bytes(buffers))
				ledger.add("map.bullet_samples",a.bullets.count)
			visuals.update(var_to_bytes(sink.raw))
			for metric in Recorder.METRICS:ledger.add(metric,sink.ledger.snapshot()[metric])
			ledger.add("map.shield_samples")
			if native_probe:
				probe_shield(a.player_shield,a.bodies[0],CombatEffects.now(),probe_ledger,probe_hash)
				if phase>0:probe_shield(a.field_boss.personal_shield.shield,a.field_boss.anchor+a.field_boss.BODY_OFFSET,CombatEffects.now(),probe_ledger,probe_hash)
	var window:=clock_totals()
	if work_cost:
		var elapsed:=Time.get_ticks_usec()-window_wall
		accumulate_clock(window,window_start,host.work_thread_stamp(),elapsed)
	check(processed==TICKS,"complete ticks "+label)
	var final: Dictionary=a._engine6.statistics()
	check(final.legacy_ai_ticks==0,"native ownership "+label)
	check(final.completed-initial.completed==TICKS,"native completed ticks "+label)
	var counts:=ledger.snapshot()
	for metric in NATIVE:
		if check(initial.has(metric) and final.has(metric) and typeof(final[metric])==TYPE_INT and final[metric]>=initial[metric],"native counter "+metric):
			counts["native."+metric]=final[metric]-initial[metric]
	if not work_cost or fixed_route_budget:check(peak_escape<=512 and peak_move<=512,"budget bound "+label)
	check(counts["map.shield_samples"]==20,"sample coverage "+label)
	if phase>0:check(peak>0 and counts["map.bullet_samples"]>0,"boss projectile coverage "+label)
	var row={"label":label,"location":spec[1],"phase":phase,"ticks":processed,"warmup_ticks":warmup,"deployment_ticks":deployment_ticks,"seed":SEED,"civilian_budget_fixture":budget_fixture,"input_sha256":digest([spec,SEED,deployment_ticks,warmup,TICKS,start_state,target,90,150,36,12]),"trace_sha256":trace.finish().hex_encode(),"visual_sha256":visuals.finish().hex_encode(),"start_units":int(start_state[5].x+start_state[5].y),"min_units":min_units,"end_units":int(a.battle.counts.x+a.battle.counts.y),"peak_bullets":peak,"peak_escape":peak_escape,"peak_move":peak_move,"counts":counts}
	rows.append(row)
	if fx_geometry_pair:
		for key in ["present_cycle_samples","render_draw_commands","render_clears","render_polyline_points"]:
			check(fx_totals[0][key]==fx_totals[1][key],"same FX work "+label+" "+key)
		check(fx_totals[0].present_cycle_samples==TICKS*4,"paired presentation coverage "+label)
		var fx_row: Dictionary={"label":label,"reference":fx_totals[0],"candidate":fx_totals[1],"input":row.input_sha256,"trace":row.trace_sha256,"visual":row.visual_sha256,"peak_bullets":peak}
		fx_geometry_rows.append(fx_row)
		print("FX_GEOMETRY_MAP ",JSON.stringify(fx_row))
		host.set_work_profiling(false)
	if collision_bounds_pair or shield_bounds_pair:
		var sim: BulletSimulation=a.bullets._simulation
		var parity: Dictionary=sim.collision_probe_statistics()
		check(parity.ticks==TICKS and parity.mismatches==0,"paired full collision state exact "+label)
		check(sim.work_statistics().projectile_cycle_samples==TICKS and collision_peer.work_statistics().projectile_cycle_samples==TICKS,"paired CPU samples "+label)
		var old: Dictionary=collision_peer.operation_statistics()
		var fresh: Dictionary=sim.operation_statistics()
		for key in old:
			if key not in (["player_shield_circle_tests","boss_shield_circle_tests"] if shield_bounds_pair else ["grid_row_queries","grid_cell_visits","body_candidates"]):
				check(old[key]==fresh[key],"identical narrow phase/count "+label+" "+key)
		if shield_bounds_pair:
			check(fresh.player_shield_circle_tests<=old.player_shield_circle_tests and fresh.boss_shield_circle_tests<=old.boss_shield_circle_tests,"no added shield tests "+label)
		else:
			check(fresh.grid_cell_visits<=old.grid_cell_visits and fresh.body_candidates<=old.body_candidates,"no added candidates "+label)
		var bound_row: Dictionary={"label":label,"peak_bullets":peak,"input":row.input_sha256,"trace":row.trace_sha256,"visual":row.visual_sha256,"parity":parity,"bounds":sim.shield_bounds_statistics() if shield_bounds_pair else sim.body_bounds_statistics(),"reference":old,"candidate":fresh,"old_work":collision_peer.work_statistics(),"new_work":sim.work_statistics(),"counted":not "--uncounted" in OS.get_cmdline_user_args()}
		collision_bounds_rows.append(bound_row)
		print("SHIELD_BOUNDS_PAIR " if shield_bounds_pair else "COLLISION_BOUNDS_PAIR ",JSON.stringify(bound_row))
		sim.set_collision_probe(null,false)
		sim.set_work_profiling(false)
		sim.set_operation_counting(false)
	if projectile_style_pair or projectile_pool_pair:
		for total: Dictionary in style_totals:
			check(total.buffer_calls==TICKS and total.buffer_cycle_samples==TICKS,"paired buffer sample coverage "+label)
		for key in ["buffer_live_rows","buffer_capacity_rows","buffer_bytes"]:
			check(style_totals[0][key]==style_totals[1][key],"exact paired "+key+" "+label)
		var style_row: Dictionary={"label":label,"ticks":processed,"peak_bullets":peak,"reference":style_totals[0],"candidate":style_totals[1],"input":row.input_sha256,"trace":row.trace_sha256,"visual":row.visual_sha256}
		projectile_style_rows.append(style_row)
		print("PROJECTILE_POOL_PAIR " if projectile_pool_pair else "PROJECTILE_STYLE_PAIR ",JSON.stringify(style_row))
		a.bullets._simulation.set_work_profiling(false)
	if work_cost:
		var native:=counter_delta(native_before,host.work_statistics())
		var timings: Dictionary={"main_physics":main_step,"main_present_group":main_present,"main_fixture_window":window}
		var work: Dictionary={}
		for prefix in ["compute","publish","present"]:
			var timer: Dictionary={}
			for suffix in TIME_SUFFIXES:timer[suffix]=native[prefix+"_"+suffix]
			if prefix=="compute" or prefix=="publish":
				timer["wall_us"]=int(final[prefix+"_us"])-int(initial[prefix+"_us"])
			timings["native_"+prefix]=timer
		for prefix in ["projectile","buffer"]:
			var timer: Dictionary={}
			for suffix in TIME_SUFFIXES:timer[suffix]=int(bullet_work.get(prefix+"_"+suffix,0))
			timings["boss_"+prefix]=timer
		for k in native:
			if k.begins_with("render_"):work["native."+k]=native[k]
		for k in ["buffer_calls","buffer_live_rows","buffer_capacity_rows","buffer_bytes"]:
			work["boss."+k]=int(bullet_work.get(k,0))
		for k in a.bullets._simulation.operation_statistics():
			work["projectile."+k]=int(a.bullets._simulation.operation_statistics()[k])
		for k in ["fx_arc_calls","fx_arc_hits","fx_arc_points","fx_pose_builds","fx_pose_reuses","fx_underlay_rebuilds","fx_underlay_reuses","command_updates","transforms","ring_uploads"]:
			work["native."+k]=int(final[k])-int(initial[k])
		check(native.render_frames==TICKS*PRESENT_FRACTIONS.size(),"render frame coverage "+label)
		check(native.compute_samples==TICKS and native.publish_samples==TICKS,"native timing coverage "+label)
		check(native.present_samples==native.render_frames,"presentation timing coverage "+label)
		check(work["native.render_draw_commands"]>0 or final.presented_bodies==0,"native draw command coverage "+label)
		check(work["boss.buffer_bytes"]==work["boss.buffer_capacity_rows"]*96,"both boss buffer payloads "+label)
		check(work["boss.buffer_live_rows"]<=work["boss.buffer_capacity_rows"],"boss capacity coverage "+label)
		if phase>0:check(work["boss.buffer_calls"]>0 and work["projectile.ticks"]==TICKS,"real boss buffer production "+label)
		for timer: Dictionary in timings.values():
			check(timer.cpu_samples==timer.samples and timer.cycle_samples==timer.samples,"thread clock coverage "+label)
		var work_row: Dictionary={"label":label,"work":work,"timings":timings}
		work_rows.append(work_row)
		print("ROW_SPAN_WORK ",label," ",JSON.stringify(a.bullets._simulation.row_span_statistics()))
		print("WALL_ROW_WORK ",label," ",JSON.stringify(a.bullets._simulation.wall_row_statistics()))
		print("HEALTH_STYLE_WORK ",label," ",JSON.stringify(host.health_style_statistics()))
		print("SPRITE_LOOKUP_WORK ",label," ",host.sprite_lookup_count())
		print("SNAPSHOT_RENDER_CACHE ",label," ",JSON.stringify({"map_lookups":host.sprite_lookup_count(),"index_hits":final.sprite_index_hits,"ring_builds":final.target_ring_style_builds,"ring_hits":final.target_ring_style_hits}))
		print("SHIELD_TERM_WORK ",label," ",a.bullets._simulation.shield_term_reuse_count())
		var recovery: Dictionary={}
		for k in ["anchors","attachments","projection_rays","queries","candidates","targets","threats","replans","los_checks","geometry_checks","cells","pruned_cells"]:
			var name: String="recovery_"+k
			recovery[k]=int(final[name]) if k in ["anchors","geometry_checks"] else int(final[name])-int(initial[name])
		print("DIRECTOR_RECOVERY_WORK ",label," ",JSON.stringify(recovery))
		print("WORK_COST ",JSON.stringify(work_row))
		host.set_work_profiling(false)
		a.bullets._simulation.set_work_profiling(false)
	if route_detail_probe:
		var detail_row={"label":label,"footprints":a.battle.cover.solid_footprints.size(),"counts":detail.snapshot()}
		route_detail_rows.append(detail_row)
		print("ROUTE_DETAIL ",JSON.stringify(detail_row))
	if native_probe:
		var collision: Dictionary=a.bullets._simulation.operation_statistics()
		probe_check(collision.ticks==TICKS if phase>0 else collision.ticks==0,"script projectile tick coverage "+label)
		probe_check(collision.contacts_queued==collision.contact_resolutions,"contact resolution coverage "+label)
		probe_check(collision.body_tests<=collision.body_bounds_passes and collision.body_bounds_passes<=collision.body_candidates,"body coverage "+label)
		probe_check(collision.bullet_visits==collision.removal_visits,"bullet traversal coverage "+label)
		probe_check(collision.wall_segment_tests>=collision.wall_bounds_passes,"wall coverage "+label)
		if phase>0:probe_check(collision.bullet_visits>0 and collision.body_candidates>0 and collision.body_tests>0,"boss collision coverage "+label)
		var native_row={"label":label,"render_counts":probe_ledger.snapshot(),"render_sha256":probe_hash.finish().hex_encode(),"collision":collision}
		native_rows.append(native_row)
		print("NATIVE_MAP_OPERATION ",JSON.stringify(native_row))
	print("MAP_OPERATION ",JSON.stringify(row))
	a.free()
	CombatEffects._profile_clock_usec=-1
	await process_frame
func run() -> void:
	if DisplayServer.get_name()!="headless":
		quit(2)
		return
	projectile_style_pair="--projectile-style-pair" in OS.get_cmdline_user_args()
	projectile_pool_pair="--projectile-pool-pair" in OS.get_cmdline_user_args()
	collision_bounds_pair="--collision-bounds-pair" in OS.get_cmdline_user_args()
	shield_bounds_pair="--shield-bounds-pair" in OS.get_cmdline_user_args()
	fx_geometry_pair="--fx-geometry-pair" in OS.get_cmdline_user_args()
	work_cost="--work-cost" in OS.get_cmdline_user_args() and not (projectile_style_pair or projectile_pool_pair or collision_bounds_pair or shield_bounds_pair or fx_geometry_pair)
	fixed_route_budget="--fixed-route-budget" in OS.get_cmdline_user_args()
	native_probe="--native-operation-probe" in OS.get_cmdline_user_args()
	route_detail_probe="--route-detail-probe" in OS.get_cmdline_user_args()
	var order:=CASES.duplicate()
	if projectile_style_pair or projectile_pool_pair or collision_bounds_pair or shield_bounds_pair:order=order.filter(func(spec):return spec[2]>0)
	if fx_geometry_pair:order=order.filter(func(spec):return spec[0] in ["hall","boss2"])
	if "--reverse-order" in OS.get_cmdline_user_args():order.reverse()
	for spec in order:
		await visit(spec)
		if failures>0:break
	CombatEffects._profile_clock_usec=-1
	var file:=FileAccess.open("user://engine6_fx_geometry_pair.json" if fx_geometry_pair else "user://engine6_shield_bounds_pair.json" if shield_bounds_pair else "user://engine6_collision_bounds_pair.json" if collision_bounds_pair else "user://engine6_projectile_pool_pair.json" if projectile_pool_pair else "user://engine6_projectile_style_pair.json" if projectile_style_pair else "user://engine6_work_cost.json" if work_cost else "user://engine6_map_operation_profile.json",FileAccess.WRITE)
	if file==null:check(false,"write evidence")
	else:
		var data: Dictionary={"schema":1,"checks":checks,"failures":failures,"rows":rows}
		if work_cost:
			data["work_schema"]=1
			data["present_fractions"]=PRESENT_FRACTIONS
			data["view_policy"]="full_field"
			data["route_policy"]="fixed_operations" if fixed_route_budget else "production_wall_time"
			data["clock_source"]="windows_GetThreadTimes_and_QueryThreadCycleTime"
			data["cpu_time_scope_warning"]="coarse OS accounting; short disjoint scopes are approximate; use cycles and exact counters"
			data["work_rows"]=work_rows
		if native_probe:
			data["native_rows"]=native_rows
			data["probe_checks"]=probe_checks
		if route_detail_probe:data["route_detail_rows"]=route_detail_rows
		if projectile_style_pair or projectile_pool_pair:data["projectile_style_rows"]=projectile_style_rows
		if collision_bounds_pair or shield_bounds_pair:data["collision_bounds_rows"]=collision_bounds_rows
		if fx_geometry_pair:data["fx_geometry_rows"]=fx_geometry_rows
		file.store_string(JSON.stringify(data,"  "))
		file.close()
	print("MAP_OPERATION_PROFILE checks=",checks," failures=",failures," rows=",rows.size())
	quit(int(failures>0 or rows.size()!=order.size()))

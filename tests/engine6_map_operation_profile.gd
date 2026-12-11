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
	a._development_maps._campaign_ai.select(5)
	a._development_maps._campaign_record.button_pressed=false
	a._start_development_map(spec[1])
	a.set_process(false)
	a.set_physics_process(false)
	a.combat_fx._rng.seed=SEED
	if "--candidate-terrain" in OS.get_cmdline_user_args():
		a.battle.cover.use_extended_sweep_grid=not "--legacy-sweep-grid" in OS.get_cmdline_user_args()
	a.battle.cover.reuse_navigation_wall_list=not "--legacy-navigation-scope" in OS.get_cmdline_user_args()
	if "--candidate-terrain" in OS.get_cmdline_user_args():
		a.battle.cover.use_prepared_footprint_edges=not "--legacy-footprint-edges" in OS.get_cmdline_user_args()
	a.bullets._simulation.set_wall_filtering(not "--legacy-wall-scan" in OS.get_cmdline_user_args())
	a.bullets._simulation.set_touched_grid(not "--legacy-grid-clear" in OS.get_cmdline_user_args())
	a.bullets._simulation.set_sparse_grid(not "--legacy-grid-traversal" in OS.get_cmdline_user_args())
	var civilian: bool=label in ["entrance","village"]
	if civilian:
		a.village.use_escape_operation_budget=true
		a.battle.cover.use_route_operation_budget=true
	a.player_target.max_hp=10000.0
	a.player_hp=10000.0
	for squad in a.battle.squads:
		for u in squad.soldiers:
			u.max_hp=10000.0
			u.hp=10000.0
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
	var probe_ledger:=Ledger.new()
	var probe_hash:=HashingContext.new()
	if native_probe:
		probe_ledger.initialize(Recorder.METRICS)
		probe_hash.start(HashingContext.HASH_SHA256)
		a.bullets._simulation.set_operation_counting(true)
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
	var previous_route_clock: float=a.battle.cover._route_tick
	for tick in TICKS:
		if tick==90:a.player_shield.press(a.barriers.mana[0])
		if tick==150:a.player_shield.release()
		if phase==0 and target.is_finite() and tick%36==0 and a.barriers.clock>=a.fire_at:
			a.weapons.selected=BattleWeapons.Weapon.LASER
			a._engine6_fire_weapon(a.bodies[0].direction_to(target))
			ledger.add("map.weapon_requests")
		step(a)
		if not is_instance_valid(a._engine6) or a.player_hp<=0:break
		processed+=1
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
	check(processed==TICKS,"complete ticks "+label)
	var final: Dictionary=a._engine6.statistics()
	check(final.legacy_ai_ticks==0,"native ownership "+label)
	check(final.completed-initial.completed==TICKS,"native completed ticks "+label)
	var counts:=ledger.snapshot()
	for metric in NATIVE:
		if check(initial.has(metric) and final.has(metric) and typeof(final[metric])==TYPE_INT and final[metric]>=initial[metric],"native counter "+metric):
			counts["native."+metric]=final[metric]-initial[metric]
	check(peak_escape<=512 and peak_move<=512,"budget bound "+label)
	check(counts["map.shield_samples"]==20,"sample coverage "+label)
	if phase>0:check(peak>0 and counts["map.bullet_samples"]>0,"boss projectile coverage "+label)
	var row={"label":label,"location":spec[1],"phase":phase,"ticks":processed,"warmup_ticks":warmup,"deployment_ticks":deployment_ticks,"seed":SEED,"civilian_budget_fixture":civilian,"input_sha256":digest([spec,SEED,deployment_ticks,warmup,TICKS,start_state,target,90,150,36,12]),"trace_sha256":trace.finish().hex_encode(),"visual_sha256":visuals.finish().hex_encode(),"start_units":int(start_state[5].x+start_state[5].y),"min_units":min_units,"end_units":int(a.battle.counts.x+a.battle.counts.y),"peak_bullets":peak,"peak_escape":peak_escape,"peak_move":peak_move,"counts":counts}
	rows.append(row)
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
	native_probe="--native-operation-probe" in OS.get_cmdline_user_args()
	route_detail_probe="--route-detail-probe" in OS.get_cmdline_user_args()
	var order:=CASES.duplicate()
	if "--reverse-order" in OS.get_cmdline_user_args():order.reverse()
	for spec in order:
		await visit(spec)
		if failures>0:break
	CombatEffects._profile_clock_usec=-1
	var file:=FileAccess.open("user://engine6_map_operation_profile.json",FileAccess.WRITE)
	if file==null:check(false,"write evidence")
	else:
		var data: Dictionary={"schema":1,"checks":checks,"failures":failures,"rows":rows}
		if native_probe:
			data["native_rows"]=native_rows
			data["probe_checks"]=probe_checks
		if route_detail_probe:data["route_detail_rows"]=route_detail_rows
		file.store_string(JSON.stringify(data,"  "))
		file.close()
	print("MAP_OPERATION_PROFILE checks=",checks," failures=",failures," rows=",rows.size())
	quit(int(failures>0 or rows.size()!=CASES.size()))

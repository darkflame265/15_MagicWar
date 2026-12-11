extends "res://tests/engine6_fixed_trace_profile.gd"
# Paired replay within the current build. Switch only the accepted
# algorithms, not the native shield renderer or scheduling candidates.
# Fixed physical and effect clock; physics timing separate from rendering.
var optimized:=true

func _initialize() -> void:
	case_specs=[]
	for spec in [["forest",LOC.FOREST_PATH,0],["village",LOC.VILLAGE_A,0],["boss1",LOC.LORD_DUEL,1],["boss2",LOC.LORD_DUEL,2]]:
		for enabled in [false,true]:
			case_specs.append([spec[0]+("_on" if enabled else "_off"),spec[1],0.0,spec[2]])
	run.call_deferred()

func setup_normal(location: int,phase: int) -> bool:
	seed(SEED)
	a.rng.seed=SEED
	a._development_maps._campaign_ai.select(5)
	a._development_maps._campaign_record.button_pressed=false
	a._start_development_map(location)
	a.set_process(false)
	a.set_physics_process(false)
	a.unlocks.saves_enabled=false
	a.player_target.max_hp=10000.0
	a.player_hp=10000.0
	configure_algorithms()
	a.combat_fx._rng.seed=SEED
	for squad in a.battle.squads:
		for u in squad.soldiers:
			u.max_hp=10000.0
			u.hp=10000.0
	a._begin_entry_combat()
	if not wait_native():return false
	if phase>0:
		prepare_fixture_boss()
		a.field_boss.max_hp=20000.0
		a.field_boss.hp=20000.0
		if phase==2:
			a.field_boss.begin_awakening(a.barriers.clock)
			ticks(165)
		else:ticks(60)
		return a.field_boss.phase==phase and not a.field_boss.awakening
	ticks(60)
	return is_instance_valid(a._engine6)

func configure_algorithms() -> void:
	var cover: FormationCover=a.battle.cover
	cover.use_extended_sweep_grid=optimized
	cover.reuse_navigation_wall_list=optimized
	cover.use_prepared_footprint_edges=optimized
	# Only for replay: exclude wall-clock NPC scheduling variation.
	cover.use_route_operation_budget=true
	if a.village!=null:a.village.use_escape_operation_budget=true
	a.bullets._simulation.set_wall_filtering(optimized)
	a.bullets._simulation.set_touched_grid(optimized)
	a.bullets._simulation.set_sparse_grid(optimized)

func snapshot(phase: int) -> Array:
	var state:=super.snapshot(phase)
	var civilians: Array=[]
	for person in a.village.civilians if a.village!=null else []:
		civilians.append([person.state,person.body.position,person.body.hp,person.goal,person.shelter_slot,person.body.travel.path.duplicate()])
	state.append(var_to_bytes(civilians).hex_encode().sha256_text())
	if phase>0:
		state.append(var_to_bytes(a.bullets._simulation.render_buffers(a.bullets.count)).hex_encode().sha256_text())
	return state

func fixed_sample(spec: Array) -> void:
	optimized=spec[0].ends_with("_on")
	await super.fixed_sample(spec)
	if not failed:fixed_rows[-1]["optimized"]=optimized

extends Node2D

const ARENA := Rect2(48, 130, 1824, 902)
const LegacyProfileCatalog = preload("res://battlefield/diagnostics/legacy_profile_catalog.gd")
const LegacyWarOptions = preload("res://battlefield/diagnostics/legacy_war_options.gd")
const CampaignRoute = preload("res://battlefield/campaign_route.gd")
const StageResourceCache = preload("res://battlefield/stage_resource_cache.gd")
var _stage_resources := StageResourceCache.new()
var _practice_load_generation := 0
const PracticeStart = preload("res://battlefield/diagnostics/practice_start.gd")
const BODY_RADIUS := CombatTarget.DEFAULT_HIT_RADIUS
const DUEL_OPPONENT_HP := 52.0
const FLIGHT_SPEED := 380.0
const FLIGHT_ACCELERATION := 2350.0
const FLIGHT_BRAKING := 1900.0
const COVER_COLOR := Color("#9fffe1")
const PLAYER_COLOR := Color("#57dfff")
const PLAYER_RING := Color("#64ff91")
const ENEMY_COLOR := Color("#ff697f")
const FOCUS_DURATION := 700000
const FOCUS_SCALE := 0.3
const FOCUS_REUSE := 350000
const CAMERA_ZOOM_MAX := 1.75
const CAMERA_ZOOM_STEP := 1.1
const CAMERA_ZOOM_TIME := 0.12
const BLINK_CAMERA_TIME := 0.10
const BLINK_CAMERA_DISTANCE := 180.0
const HUD_MARGIN := 22.0
const HUD_CLEAR_NOTICE_TIME := 3.5
const WORK_SOUNDS := [
	preload("res://art/audio/work/wood.wav"),
	preload("res://art/audio/work/anvil.wav"),
	preload("res://art/audio/work/hay.wav"),
	preload("res://art/audio/work/soil.wav"),
	preload("res://art/audio/work/cook.wav"),
	preload("res://art/audio/work/wood.wav")]


var barriers := BarrierSystem.new()
var battle: BattalionBattle
var field_boss: FieldBoss
var stage := BattleStage.Stage.MAP_A
var maps: Array[BattleStage] = [null, null]
var forest_start := false
const FOREST := preload("res://battlefield/forest_path.gd")
var forest: ForestPath
const VILLAGE := preload("res://battlefield/village_a.gd")
const ENTRANCE := preload("res://battlefield/village_entrance.gd")
const OCCLUSION := preload("res://battlefield/scenery_occlusion.gd")
var village: VillageA
var _village_active := false
var _gate_campaign := false
const ExitZone = preload("res://battlefield/stage_exit_zone.gd")
var _exit_zone := ExitZone.new()
var _practice := false
var _practice_power_notice_until := -INF
var field_counter_point := Vector2.ZERO
var field_counter_until := 0.0
var field_next_counter := 0.0
var encounter: CounterEncounter
var tactics: TacticalTrial
var _resurrection_render_pool := ResurrectionFx.RenderPool.new()
var spells := BattleSpells.new()
var counter_feedback := CounterFeedback.new()
var combat_fx := CombatEffects.new()
var _player_damaged_targets: Dictionary[int, bool] = {}
var _damage_visual := Node2D.new()
var damage_numbers := preload("res://ui/combat/damage_numbers.gd").new()
var camera := Camera2D.new()
var _zoom_default := 1.0
var _zoom_target := 1.0
var _zoom_origin := 1.0
var _zoom_elapsed := CAMERA_ZOOM_TIME
var _blink_camera_offset := Vector2.ZERO
var _blink_camera_elapsed := BLINK_CAMERA_TIME
var hud := Node2D.new()
var skill_hud := Node2D.new()
var _hud_margins := Node2D.new()
var _hud_motion := Node2D.new()
var _hud_hit_marker:=Node2D.new()
var _perf_retain_hit_marker:=true
var _hud_hit_key: Array=[]
var _hud_hit_draws:=0
var _hud_motion_commands_live:=false
var _hud_icon_base:=Node2D.new()
var _hud_icon_signature:=-1
var _hud_icon_size:=Vector2.ZERO
var _resource_hud := Node2D.new()
var _hud_backdrop := Node2D.new()
const HUD_OCCLUDED_ALPHA:=0.30
const HUD_OCCLUSION_MARGIN:=8.0
const HUD_FADE_IN:=0.10
const HUD_FADE_OUT:=0.20
const HUD_RESTORE_DELAY:=0.15
var _hud_occlusion_alpha:=1.0
var _hud_occlusion_hold:=0.0
var _hud_occlusion_world:=Rect2()
var _hud_occlusion_local:=false
var _health_feedback := preload("res://ui/skill_bar/health_feedback.gd").new()
var _perf_legacy_hud := false
var _resource_redraw_at := 0
var _resource_last_size := Vector2.ZERO
var _resource_last_hp := Vector2.INF
var _resource_last_mana := -1.0
var _resource_last_dash := -1.0
var _resource_last_shield := false
var _resource_effect_live := false
var bullets := BulletField.new()
var bodies := PackedVector2Array()
var old_player := Vector2.ZERO
var old_boss := Vector2.ZERO
var player_target := CombatTarget.new()
var player_pose := PlayerPose.new()
var player_hp: float:
	get: return player_target.hp
	set(value): player_target.hp = value
var dash := FlightDash.new()
var player_shield := PlayerShield.new()
var player_support := SupportStatus.new()
var weapons := BattleWeapons.new()
var unlocks := BattleUnlocks.new()
var shop_open := false
var _battle_rewarded := false
var _wait_for_attack_release := false
# Editor-only convenience, never enabled by an exported debug build or CLI flag.
# Editor runs opt in via --dev-maps. Exported debug builds need no launch flags.
var _developer_build := OS.has_feature("editor") or OS.is_debug_build()
var _dev_z_enabled := _developer_build
var _skip_prologue := _developer_build and "--skip-prologue" in OS.get_cmdline_user_args()
var _dev_z_aim := Vector2.INF
var _dev_z_refresh_at := -INF
var _dev_z_last_aim := Vector2.INF
const DEV_Z_REFRESH := 0.08
var _blocked_player_hit := false
const PLAYER_HIT_INVULNERABILITY := 0.5
var _player_hit_immune_until := -INF
var _ignored_player_hit := false

func _player_hit_immune() -> bool:
	return barriers.clock < _player_hit_immune_until
var support_ready_at := PackedFloat32Array([0.0, 0.0, 0.0])
var support_cast_at := PackedFloat32Array([-10.0, -10.0, -10.0])
var support_centers := PackedVector2Array([Vector2.ZERO, Vector2.ZERO, Vector2.ZERO])
var player_velocity := Vector2.ZERO
var responsive_flight := false
var lightning_field_enabled := false
var lightning_aiming := false
var boss_hp := DUEL_OPPONENT_HP
var stroke: BarrierStroke
var pending_path := PackedVector2Array()
var _inspected_target: CombatTarget
var _inspection_native_row: Array=[]
var _navigation_debug_id:=0
var _inspection_cache_key:Array=[]
var _inspection_cached_info:Dictionary={}
var _inspection_visible := false
var focus_paid := false
var focus_deadline := 0
var focus_ready_at := 0
var fire_at := 0.0
var boss_fire_at := 1.0
var boss_aim := Vector2.ZERO
var boss_volley := 0
var circles: Array[Vector3] = []
var arcane_fx := ArcaneVolleyFx.new()
var _arcane_lock_target: CombatTarget
var _native_arcane_lock_id := 0
var _native_arcane_lock_radius := 0.0
var _arcane_lock_until := -INF
var _arcane_charge_aim := Vector2.INF
var stress := false
var benchmark := false
var _combat_profile := preload("res://battlefield/army/battle_performance.gd").new()
var _profile_fixture := false
var _war_test := false
var _war_baseline := false
var _war_total := 200
var _war_mode := "optimized"
var _war_uncapped := true
var _war_replenish := true
var _war_auto: Array[String] = []
var _war_scale_counts: Array[int] = []
var _war_suite_total := 1
var _war_suite_kind := ""
var _war_suite_offset := 0
var _war_run_token := ""
var _war_wall_usec := 0
var _war_seed := 20261207
var _war_spawn_points: Dictionary = {}
var _war_replenished := 0

var _war_last_ms := 0.0
var _war_peak_ms := 0.0
var _war_report := false
var _campaign_profile := false
var _interactive_engine6_performance := false
var _campaign_director_selected := false
var _director_execution_selected := true
var _director_resident_selected := false
var _director_melee_selected := false
var _engine6_selected := false
var _engine6_pending_q := Vector2.INF
var _engine6_duel_raise_requested:=false
var _engine6_duel_raise_origin := Vector2.INF
var _engine6: Node2D
var _engine6_failed := false
var _engine6_last_stats: Dictionary={}
var _campaign_durable_roster:=false

var _campaign_render_batch_selected := false
var _live_profile_requested := false
var _live_profile_active := false
var _crowd_spacing_preview := false
var _group_ai_preview := true
var _group_fire_preview := false
var _group_movement_preview := true
var _native_motion_preview := false
var _campaign_profile_hidden := false
var _campaign_profile_frozen := false
var _courtyard_core_play := false
var _campaign_gpu_instance_uploads := 0
var _campaign_gpu_instance_reuses := 0
var _campaign_profile_stage := ""
var _campaign_profile_mode := "baseline"
var _campaign_visible := 0
var _campaign_visible_alive := 0
var _campaign_drawn := 0
# Tick-local rendering roster: no native simulation replacement.
var _campaign_snapshot_battle: BattalionBattle
var _campaign_snapshot_tick := -1
var _campaign_snapshot_clock := -INF
var _campaign_snapshot_units: Array[BattalionBattle.Soldier] = []
var _campaign_snapshot_flags := PackedInt32Array()
var _campaign_snapshot_previous := PackedVector2Array()
var _campaign_snapshot_current := PackedVector2Array()
var _campaign_snapshot_aims: Array[BattalionBattle.Squad] = []
var _campaign_snapshot_poses: Dictionary = {}
var _campaign_snapshot_builds := 0
var _campaign_snapshot_hits := 0
var _campaign_pose_hits := 0
var _campaign_snapshot_active := false
var show_battle_debug := false
var _forest_prop_alpha := {}
var _forest_prop_pixels := {}
var frame_times := PackedFloat64Array()
var benchmark_start := 0
var last_frame := 0
var benchmark_focus_at := 3000000
var worst_tick := 0.0
var rng := RandomNumberGenerator.new()
var _font: Font
var _battle_skill_bar := BattleSkillBar.new()
var _combat_hud_scale := BattleSkillBar.HUD_SCALE
var upgrade_menu := UpgradeMenu.new()
const RunItems = preload("res://player/run_items.gd")
const RunExchange = preload("res://ui/upgrades/run_exchange.gd")
var run_items := RunItems.new()
var run_exchange := RunExchange.new()
var _exchange_visit: Dictionary = {}
const ExchangeRoom=preload("res://ui/upgrades/dimensional_exchange_room.gd")
var exchange_room:=ExchangeRoom.new()
var _room_visit:Dictionary={}
var _room_source:BattleStage
# Current campaign's only predecessor of a boss: Hall.
const EXCHANGE_PORTAL_CENTER:=Vector2(1380,720)
const EXCHANGE_PORTAL_RADIUS:=ExitZone.EXCHANGE_RADIUS

var pause_menu := preload("res://ui/pause/pause_menu.gd").new()
const StatusIcons=preload("res://ui/upgrades/run_item_icons.gd")
var _status_from_pause:=false
var _development_maps: DevelopmentMapMenu
var _development_location := DevelopmentMapMenu.Location.CAMPAIGN
# Explicit measurement fixtures only. Interactive Practice tests real progression.
var _fixed_work_progression_disabled := false
var _campaign_unlocks: BattleUnlocks
@onready var _forest_scenery: Node2D = $ForestScenery
@onready var _chopping_tree: Sprite2D = $ForestScenery/ChoppingTree
@onready var _trade_cart: Sprite2D = $ForestScenery/TradeCart
@onready var _forest_ground: Sprite2D = $ForestScenery/ForestGround
@onready var _forest_roots: Array[Sprite2D] = [$ForestScenery/RoadsideFern, $ForestScenery/NorthFern, $ForestScenery/EastFern]

const WorldLayers = preload("res://ui/combat/world_layers.gd")
var _ground_response := preload("res://battlefield/ground_response.gd").new()
var _world_ground_packet:=Node2D.new()
var _world_skill_packet:=Node2D.new()
var _world_attack_packet:=Node2D.new()
var _world_impact_packet:=Node2D.new()
var _world_control_hint_packet=preload("res://ui/combat/world_control_hint_packet.gd").new()
# Diagnostic reference preserves the previous per-frame scheduling.
var _perf_retain_world_commands:=true
var _common_ground_was_active:=true
var _common_ground_callbacks:=0
var _perf_retain_dynamic_commands:=true
var _dynamic_was_active: Array[bool]=[true,true,true]
var _dynamic_draws: Array[int]=[0,0,0]
var _native_world_background_draws:=0
var _native_world_background_key: Array=[]

func _setup_world_layers() -> void:
	for packet in [_world_ground_packet,_world_skill_packet,_world_attack_packet,_world_impact_packet]:
		packet.physics_interpolation_mode=Node.PHYSICS_INTERPOLATION_MODE_OFF
		add_child(packet)
	_world_ground_packet.name="WorldGround"
	_world_skill_packet.name="WorldGroundSkills"
	_world_attack_packet.name="WorldAttacks"
	_world_impact_packet.name="WorldImpacts"
	WorldLayers.apply(_world_ground_packet,WorldLayers.GROUND_DETAILS)
	WorldLayers.apply(_world_skill_packet,WorldLayers.GROUND_SKILLS)
	WorldLayers.apply(_world_attack_packet,WorldLayers.PROJECTILES)
	WorldLayers.apply(_world_impact_packet,WorldLayers.IMPACTS)
	_world_ground_packet.draw.connect(_draw_common_ground)
	_world_skill_packet.draw.connect(_draw_common_ground_skills)
	_world_attack_packet.draw.connect(_draw_common_attacks)
	_world_impact_packet.draw.connect(_draw_common_impacts)

func _ready() -> void:
	# Same z as the arena: immediately after its inline draw and before
	# other same-z children. Higher world layers keep their original order.
	add_child(_world_control_hint_packet)
	move_child(_world_control_hint_packet,0)
	_setup_world_layers()
	_retained_ground.name = "RetainedGround"
	_retained_ground.show_behind_parent = true
	WorldLayers.apply(_retained_ground,WorldLayers.RETAINED_FLOOR)
	_retained_ground.hide()
	add_child(_retained_ground)
	_retained_ground.draw.connect(_draw_retained_ground)
	_peaceful_ground_details.name="PeacefulGroundDetails"
	_retained_ground.add_child(_peaceful_ground_details)
	_peaceful_ground_details.draw.connect(_draw_peaceful_ground_details)
	_peaceful_ground_details.hide()
	_village_depth.name="VillageDepth"
	_village_depth.arena=self
	_village_depth.show_behind_parent=true
	_village_depth.hide()
	add_child(_village_depth)
	add_child(_ground_response)
	_setup_native_world_packets()
	_troop_rings.prepare()
	combat_fx.prepare_batched_sparks()
	ResurrectionFx.prepare_batches()
	_font = ThemeDB.fallback_font
	WorldLayers.apply(bullets,WorldLayers.PROJECTILES)
	add_child(bullets)
	add_child(counter_feedback)
	_damage_visual.name = "DamageNumbers"
	WorldLayers.apply(_damage_visual,WorldLayers.DAMAGE)
	add_child(_damage_visual)
	_damage_visual.draw.connect(_draw_damage_visual)

	camera.name = "BattleCamera"
	camera.enabled = false
	camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(camera)
	var hud_layer := CanvasLayer.new()
	hud_layer.name = "HudLayer"
	hud_layer.layer = 2
	add_child(hud_layer)
	_hud_margins.name="ArenaMargins"
	hud_layer.add_child(_hud_margins)
	_hud_margins.draw.connect(_draw_lord_arena_margins)
	hud.name = "Hud"
	hud_layer.add_child(hud)
	hud.draw.connect(_draw_hud)
	_hud_motion.name="CombatMotionOverlay"
	hud_layer.add_child(_hud_motion)
	_hud_motion.draw.connect(_draw_hud_motion)
	_hud_hit_marker.physics_interpolation_mode=Node.PHYSICS_INTERPOLATION_MODE_OFF
	_hud_hit_marker.name="RetainedPrecisionMarker"
	_hud_hit_marker.show_behind_parent=true
	_hud_motion.add_child(_hud_hit_marker)
	_hud_hit_marker.draw.connect(_draw_retained_hit_marker)
	_hud_hit_marker.hide()
	_hud_backdrop.name="CombatHudBackdrop"
	_hud_backdrop.scale=Vector2.ONE*_combat_hud_scale
	hud_layer.add_child(_hud_backdrop)
	_hud_backdrop.draw.connect(_draw_hud_backdrop)
	_resource_hud.name="CombatResources"
	_resource_hud.scale=Vector2.ONE*_combat_hud_scale
	hud_layer.add_child(_resource_hud)
	_resource_hud.draw.connect(_draw_resource_hud)
	_hud_icon_base.visible=false
	_hud_icon_base.name="RetainedSkillIcons"
	_hud_icon_base.scale=Vector2.ONE*_combat_hud_scale
	hud_layer.add_child(_hud_icon_base)
	_hud_icon_base.draw.connect(_draw_hud_icon_base)
	skill_hud.name = "SkillHud"
	skill_hud.scale = Vector2.ONE * _combat_hud_scale
	hud_layer.add_child(skill_hud)
	skill_hud.draw.connect(_draw_skill_hud)
	_reaper_presentation.name="ReaperPresentation"
	hud_layer.add_child(_reaper_presentation)
	var menu_layer := CanvasLayer.new()
	menu_layer.name = "UpgradeLayer"
	menu_layer.layer = 10
	add_child(menu_layer)
	upgrade_menu.read_only = true
	upgrade_menu.name = "StatusMenu"
	menu_layer.add_child(upgrade_menu)
	upgrade_menu.close_requested.connect(_close_upgrade_menu)
	exchange_room.name="DimensionalExchangeRoom"
	menu_layer.add_child(exchange_room)
	exchange_room.interaction.connect(_room_interaction)
	exchange_room.status_requested.connect(_open_upgrade_menu)
	exchange_room.z_index=0
	upgrade_menu.z_index=2
	run_exchange.name="RunExchange"
	menu_layer.add_child(run_exchange)
	run_exchange.option_requested.connect(_exchange_option)
	run_exchange.refresh_requested.connect(_exchange_refresh)
	run_exchange.close_requested.connect(_close_run_exchange)

	pause_menu.name = "PauseMenu"
	menu_layer.add_child(pause_menu)
	pause_menu.resume_requested.connect(_close_pause_menu)
	pause_menu.status_requested.connect(_open_status_from_pause)
	pause_menu.restart_requested.connect(_restart_from_pause)
	pause_menu.new_run_requested.connect(_new_run_from_pause)
	pause_menu.prologue_requested.connect(_replay_prologue_from_pause)
	pause_menu.quit_requested.connect(get_tree().quit)
	GameSettings.changed.connect(hud.queue_redraw)
	GameSettings.changed.connect(_refresh_combat_hud_scale)
	_refresh_combat_hud_scale()
	rng.randomize()
	unlocks.load_profile()
	_campaign_unlocks=unlocks
	var args := OS.get_cmdline_user_args() if _developer_build else PackedStringArray()
	_crowd_spacing_preview = "--crowd-spacing" in args
	_group_ai_preview = "--no-group-ai" not in args
	_group_fire_preview = "--group-fire-stagger" in args
	_group_movement_preview = "--no-group-movement" not in args
	_native_motion_preview = "--native-motion" in args
	if "--engine5-courtyard-play" in args:
		_play_engine5_courtyard()
		return
	for arg in args:
		if arg.begins_with("--campaign-profile="):
			_start_campaign_profile(arg.get_slice("=",1),args)
			return
	if _developer_build and (not OS.has_feature("editor") or "--dev-maps" in args or "--engine5-playtest" in args):
		_development_maps = DevelopmentMapMenu.new()
		_development_maps.name = "DevelopmentMapMenu"
		menu_layer.add_child(_development_maps)
		_development_maps.map_selected.connect(_request_development_map)
		_development_maps.performance_requested.connect(_start_engine6_performance)
		_development_maps.close_requested.connect(_close_development_maps)
		if _development_maps._campaign_ai != null:
			_development_maps.crowd_spacing_changed.connect(_set_crowd_spacing_preview)
			_development_maps._crowd_spacing.set_pressed_no_signal(_crowd_spacing_preview)
			_development_maps.group_ai_changed.connect(_set_group_ai_preview)
			_development_maps.group_fire_changed.connect(_set_group_fire_preview)
			_development_maps._group_ai.set_pressed_no_signal(_group_ai_preview)
			_development_maps._group_fire.set_pressed_no_signal(_group_fire_preview)
			_development_maps.group_movement_changed.connect(_set_group_movement_preview)
			_development_maps._group_movement.set_pressed_no_signal(_group_movement_preview)
			_development_maps.native_motion_changed.connect(_set_native_motion_preview)
			_development_maps._native_motion.set_pressed_no_signal(_native_motion_preview)
	if "--engine5-playtest" in args:
		_start_war_options(200,"engine5_playable",true,true)
		return
	benchmark = "--benchmark" in args
	var profile_count := 0
	var profile_mode := ""
	for arg in args:
		if arg.begins_with("--combat-profile="):
			profile_count = clampi(int(arg.get_slice("=",1)),25,2000)
		elif arg.begins_with("--combat-profile-mode="):
			var requested := arg.get_slice("=",1)
			if LegacyProfileCatalog.valid_single_mode(requested):
				profile_mode = requested
		elif arg.begins_with("--profile-suite="):
			_war_run_token = arg.trim_prefix("--profile-suite=")
		elif arg.begins_with("--profile-size="):
			var parts := arg.get_slice("=",1).split("x")
			if parts.size() == 2:
				_profile_size = Vector2i(clampi(int(parts[0]),640,7680),clampi(int(parts[1]),480,4320))
		elif arg.begins_with("--profile-output="):
			_combat_profile.report_directory = arg.trim_prefix("--profile-output=")
	if benchmark:
		GameSettings.begin_benchmark(0 if "--uncapped" in args else 120,Vector2i(1920,1080))
	get_window().focus_exited.connect(_lose_focus)
	get_viewport().size_changed.connect(_resize_forest_camera)
	var use_stress := "--stress" in args or benchmark
	var use_counter := "--counter" in args and not use_stress
	var use_tactics := "--tactics" in args and not use_stress and not use_counter and not "--duel" in args and not "--battle" in args
	var use_battle := not use_counter and not use_tactics and not "--duel" in args
	var start_stage := BattleStage.Stage.MAP_B if "--stage-2" in args else BattleStage.Stage.MAP_A
	var start_campaign := use_battle and not use_stress and start_stage == BattleStage.Stage.MAP_A and not "--battle" in args
	if profile_count > 0:
		if _war_run_token.is_empty():
			_war_run_token = Time.get_datetime_string_from_system().replace(":","-")+"_"+str(Time.get_ticks_usec())
		_start_combat_profile(profile_count,"--uncapped" in args,"--baseline-ai" in args,false,profile_mode,"--replenish" in args)
		return
	# F5 selects Engine 6 for all supported campaign encounters. Shared
	# preparation, civilian routines and authored boss patterns remain in script.
	if start_campaign:
		_select_campaign_engine(0 if "--legacy-campaign" in args else 5,false)
		_start_campaign_run(DevelopmentMapMenu.Location.CAMPAIGN)
		if _development_maps != null:
			_open_development_maps()
	else:
		_reset(use_stress, use_battle, use_counter, use_tactics, start_stage)

# Uses the actual campaign map factory, stage geometry, boss, AI, effects,
# collision and weapon paths. Only the initial roster and entry preparation
# are controlled; no replenishment, invulnerability or combat substitution.
func _start_campaign_profile(location: String, args: PackedStringArray) -> void:
	var count := 10
	var seconds := 5.0
	var cap := 0
	var seed_value := 20261208
	var mode := "baseline"
	var output := ""
	for arg in args:
		if arg.begins_with("--campaign-count="):
			count = int(arg.get_slice("=",1))
		elif arg.begins_with("--campaign-mode="):
			mode = arg.get_slice("=",1)
		elif arg.begins_with("--campaign-seconds="):
			seconds = clampf(float(arg.get_slice("=",1)),5.0,60.0)
		elif arg.begins_with("--campaign-cap="):
			cap = int(arg.get_slice("=",1))
		elif arg.begins_with("--profile-output="):
			output = arg.trim_prefix("--profile-output=")
	var native_stage := mode in LegacyProfileCatalog.ENGINE5_STAGE_MODES
	_campaign_director_selected = mode in ["director_campaign","director_execution","director_resident","director_native_melee"]
	_director_execution_selected = mode in ["director_execution","director_resident","director_native_melee"]
	_director_resident_selected = mode=="director_resident"
	_director_melee_selected = mode=="director_native_melee"
	_engine6_selected = mode=="engine6"
	_campaign_render_batch_selected = "--campaign-render-batch" in args
	if location not in ["duel","courtyard"] or (count not in [10,50,100,200,500,1000,2000] and not (mode=="engine6" and count==5000)) or (not native_stage and mode not in ["baseline","optimized","hidden","render","ai","safe","batch","roster","roster_batch","gpu_instances","shared_roster","exact_queries","shared_queries","director_campaign","director_execution","director_resident","director_native_melee","engine6"]) or (mode=="engine6" and (location!="courtyard" or "--campaign-freeze-roster" in args)) or cap not in [0,120] or (native_stage and (location != "courtyard" or "--campaign-freeze-roster" in args)):
		push_error("Invalid campaign profile arguments")
		get_tree().quit(2)
		return
	unlocks = BattleUnlocks.new()
	unlocks.saves_enabled = false
	_reset_forest()
	_practice = true
	seed(seed_value)
	rng.seed = seed_value
	var destination: VillageA = CampaignRoute.create(DevelopmentMapMenu.Location.LORD_DUEL if location=="duel" else DevelopmentMapMenu.Location.LORD_COURTYARD)
	var map := _new_area()
	destination.setup(map)
	var roster := map.battle
	# The test roster replaces only the initial stage soldiers. Discard their
	# registered emitters and bookkeeping before creating the fixed role mix.
	roster.squads.clear()
	roster.knights.clear()
	roster.rear_safety = RearSafety.new()
	roster.counts = Vector2i.ZERO
	roster.allied_deployed = 0
	var roles: Array[BattalionBattle.Role] = [BattalionBattle.Role.SKELETON,BattalionBattle.Role.SHIELD,BattalionBattle.Role.RANGED,BattalionBattle.Role.MAGE,BattalionBattle.Role.CLERIC]
	var teams := 1 if location == "duel" else 2
	var per_role: int = count / (roles.size()*teams)
	var bounds := roster.field
	for team in teams:
		for role_index in roles.size():
			var remaining := per_role
			var group := 0
			while remaining > 0:
				var amount := mini(remaining,3 if roles[role_index] == BattalionBattle.Role.CLERIC else 5)
				var center := bounds.get_center()
				if location == "duel":
					center += Vector2((role_index-2)*155.0,(group+1)*54.0+95.0)
				else:
					center += Vector2((-1.0 if team == 0 else 1.0)*(185.0+group*55.0),(role_index-2)*77.0)
				if count>200:
					var group_count:=ceili(float(per_role)/(3.0 if roles[role_index]==BattalionBattle.Role.CLERIC else 5.0))
					var columns:=maxi(1,ceili(sqrt(float(group_count)*0.9)))
					var rows:=maxi(1,ceili(float(group_count)/columns))
					var side_width:=bounds.size.x/float(teams)
					var usable_width:=maxf(80.0,side_width-120.0)
					var px:=bounds.position.x+side_width*team+60.0+usable_width*(float(group%columns)+0.5)/columns
					var py:=bounds.position.y+60.0+(bounds.size.y-120.0)*(float(role_index)+(float(floori(float(group)/columns))+0.5)/rows)/roles.size()
					center=Vector2(px,py)
				roster._add_squad(team,roles[role_index],center,Vector2.ZERO,amount,team == 0)
				for soldier in roster.squads[-1].soldiers:
					soldier.position = roster.cover.outside_ruins(soldier.position,soldier.position,soldier.movement_clearance)
					soldier.position = soldier.position.clamp(bounds.position+Vector2.ONE*24.0,bounds.end-Vector2.ONE*24.0)
					soldier.previous = soldier.position
				remaining -= amount
				group += 1
	# Start in the real map with deployment already completed. The regular
	# combat loop owns every subsequent movement, hit, death and resurrection.
	village = destination
	forest_start = false
	_village_active = true
	map.entry_initialized = true
	map.combat_started = true
	_activate_area(map,destination.entry_point,Vector2.UP,true)
	_campaign_profile = true
	_campaign_profile_stage = location
	_campaign_profile_mode = mode
	_campaign_durable_roster="--campaign-durable-roster" in args
	if _campaign_durable_roster:
		for squad in roster.squads:
			for unit in squad.soldiers:
				unit.max_hp=10000.0
				unit.hp=10000.0
	_campaign_profile_hidden = mode == "hidden"
	_campaign_profile_frozen = "--campaign-freeze-roster" in args
	_courtyard_core_play = native_stage and "--engine5-courtyard-play" in args
	_configure_campaign_paths()
	if native_stage:
		_engine5_fixture = preload("res://battlefield/army/independent_battle_fixture.gd").new()
		add_child(_engine5_fixture)
		_engine5_fixture.z_index = 1
		if not _engine5_fixture.call("setup",battle,false,false,true,mode=="director_courtyard"):
			get_tree().quit(2)
			return
		if mode != "engine5_stage" and not _engine5_fixture.call("configure_terrain",battle.cover.solid_footprints,mode != "engine5_terrain",mode in ["engine5_cover","engine5_player","engine5_tactical","director_courtyard"],mode in ["engine5_tactical","director_courtyard"]):
			push_error("Engine 5 failed to load courtyard terrain")
			get_tree().quit(2)
			return
		fire_at = 0.0
		if _courtyard_core_play:
			_combat_profile.enabled = false
			return
	GameSettings.begin_benchmark(cap)
	if "--campaign-headless" in args and DisplayServer.get_name() == "headless":
		Engine.max_fps = 120
	_combat_profile.report_directory = output
	_combat_profile.begin(seconds)
	_combat_profile.campaign_detail = true
	_combat_profile.deep_ai = "--campaign-deep-ai" in args
	_combat_profile.initial_metadata["campaign_troop_wards"] = battle.wards.enabled
	_combat_profile.initial_units = count
	_combat_profile.variant = "campaign_%s_%s_%s" % [location,mode,"uncapped" if cap == 0 else "120"]
	if _campaign_profile_frozen:
		_combat_profile.variant += "_frozen"
	_combat_profile.initial_metadata["campaign_frozen"] = _campaign_profile_frozen
	_combat_profile.initial_metadata["crowd_spacing"] = roster.crowd_spacing
	_combat_profile.initial_metadata["group_ai"] = roster.individual.use_group_ai
	_combat_profile.initial_metadata["group_fire_stagger"] = roster.individual.group_fire_stagger
	_combat_profile.initial_metadata["group_movement"] = roster.individual.use_group_movement
	_combat_profile.initial_metadata["campaign_native_motion"] = roster.use_campaign_native_motion
	_combat_profile.initial_metadata["campaign_headless"] = DisplayServer.get_name() == "headless"
	if _combat_profile.initial_metadata["campaign_headless"]:
		_combat_profile.variant += "_headless"
	_combat_profile.initial_metadata["campaign_stage"] = location
	_combat_profile.initial_metadata["campaign_mode"] = mode
	_combat_profile.initial_metadata["durable_roster"]=_campaign_durable_roster
	_combat_profile.initial_metadata["render_batch"]=_campaign_render_batch_selected
	if native_stage:
		_combat_profile.initial_metadata["campaign_workload"] = "director_courtyard_non_parity" if mode=="director_courtyard" else "engine5_courtyard_non_parity"
		_combat_profile.initial_metadata["engine5_terrain"] = mode != "engine5_stage"
		_combat_profile.initial_metadata["engine5_detours"] = mode in ["engine5_detour","engine5_cover","engine5_player","engine5_tactical","director_courtyard"]
		_combat_profile.initial_metadata["engine5_terrain_combat"] = mode in ["engine5_cover","engine5_player","engine5_tactical","director_courtyard"]
		_combat_profile.initial_metadata["engine5_player_collision"] = mode in ["engine5_player","engine5_tactical","director_courtyard"]
	_combat_profile.initial_metadata["campaign_revision"] = 2
	_combat_profile.initial_metadata["campaign_fast_geometry"] = roster.cover.campaign_fast_geometry
	_combat_profile.initial_metadata["campaign_fast_targets"] = roster.campaign_fast_paths
	_combat_profile.initial_metadata["campaign_shared_roster"] = roster.campaign_shared_roster
	_combat_profile.initial_metadata["campaign_snapshot"] = _campaign_cache_enabled()
	_combat_profile.initial_metadata["campaign_atlas_batch"] = mode in ["batch","roster_batch","gpu_instances"]
	_combat_profile.initial_metadata["campaign_seed"] = seed_value
	_combat_profile.initial_metadata["campaign_target_units"] = count
	_combat_profile.initial_metadata["campaign_custom_roster"] = true
	_combat_profile.initial_metadata["campaign_initial_alive"] = roster.counts.x+roster.counts.y
	_combat_profile.initial_metadata["campaign_obstacles"] = roster.cover.solid_footprints.size()
	_combat_profile.initial_metadata["campaign_camera"] = str(camera.position)
	_combat_profile.initial_metadata["campaign_zoom"] = str(camera.zoom)
	_combat_profile.initial_metadata["campaign_no_draw"] = _campaign_profile_hidden
	_combat_profile.initial_metadata["physics_hz"] = Engine.physics_ticks_per_second
	roster.performance = _combat_profile
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(),true)
	print("CAMPAIGN PROFILE ",location," ",mode," units=",count," window=",DisplayServer.window_get_size()," debug=",OS.is_debug_build())

# A real, non-stress AI fixture. No persistent rewards or campaign writes.
func _start_combat_profile(total: int, uncapped: bool, baseline: bool, interactive := false, mode := "", replenish := false) -> void:
	unlocks = BattleUnlocks.new()
	unlocks.saves_enabled = false
	_reset(false,true,false,false,BattleStage.Stage.MAP_A)
	_profile_fixture = true
	_war_test = interactive
	_war_baseline = baseline
	_war_total = total
	_war_mode = mode if not mode.is_empty() else ("baseline" if baseline else "optimized")
	_war_uncapped = uncapped
	_war_replenish = replenish
	_war_wall_usec = 0
	_war_replenished = 0
	_war_spawn_points.clear()
	seed(_war_seed)
	_war_last_ms = 0.0
	_war_peak_ms = 0.0
	_war_report = false
	_practice = true
	GameSettings.begin_benchmark(0 if uncapped else 120,Vector2i.ZERO if interactive else _profile_size)
	var map := maps[stage]
	battle = BattalionBattle.new()
	var extra_columns := maxi(0,ceili(total/100.0)-1)
	var bounds := Rect2(0,0,1920+extra_columns*240,1080)
	battle.setup_gate_room(bounds,barriers,spells)
	battle.pursuit_enabled = true
	var plan := LegacyWarOptions.before_renderer(battle,_war_mode)
	var core_diagnostic := plan.core_diagnostic
	var bridge_profile := plan.bridge_profile
	var engine4 := plan.engine4
	var engine3 := plan.engine3
	var engine2 := plan.engine2
	_engine2_frame_only = plan.engine2_frame_only
	_engine2_no_troops = plan.engine2_no_troops
	_engine2_frozen = plan.engine2_frozen
	_engine2_freeze_clock = plan.engine2_freeze_clock
	_engine3_freeze_started = plan.engine3_freeze_started
	if plan.renderer != null:
		if plan.renderer.kind == "retained":
			_engine2_layer = preload("res://ui/combat/retained_battle_layer.gd").new()
			_engine2_layer.use_native_pose = plan.renderer.use_native_pose
		else:
			_engine2_layer = preload("res://ui/combat/unified_troop_layer.gd").new()
			_engine2_layer.snapshot_enabled = plan.renderer.snapshot_enabled
			_engine2_layer.pose_shadow = plan.renderer.pose_shadow
			_engine2_layer.native_batch = plan.renderer.native_batch
			_engine2_layer.direct_skeleton_source = plan.renderer.direct_skeleton_source
		_engine2_layer.attach(self)
	LegacyWarOptions.after_renderer(battle,_war_mode,plan)
	use_retained_troop_packets = plan.use_retained_troop_packets
	use_retained_troop_mesh = plan.use_retained_troop_mesh
	use_ordered_troop_triangles = plan.use_ordered_troop_triangles
	_troop_bodies.prepare_shared_atlas(plan.shared_atlas)
	use_batched_troop_bodies = plan.use_batched_troop_bodies
	map = _map_from_current()
	maps[stage] = map
	map.cleared = false
	map.entry_initialized = true
	map.combat_started = true
	bodies[0] = Vector2(bounds.get_center().x,930)
	old_player = bodies[0]
	player_target.position = bodies[0]
	player_target.max_hp = 1000000.0
	player_hp = player_target.max_hp
	var roles := [BattalionBattle.Role.SKELETON,BattalionBattle.Role.SHIELD,BattalionBattle.Role.RANGED,BattalionBattle.Role.MAGE,BattalionBattle.Role.CLERIC]
	for team in 2:
		var half := floori(total/2.0)
		var remaining := half if team == 0 else total-half
		var group_index := 0
		while remaining > 0:
			var role: BattalionBattle.Role = roles[group_index%roles.size()]
			var amount := mini(remaining,3 if role == BattalionBattle.Role.CLERIC else (16 if role == BattalionBattle.Role.SKELETON else 8))
			var x := bounds.get_center().x + (-240.0 if team == 0 else 240.0)
			var y := 170.0+float(group_index%6)*130.0
			x += (-1.0 if team == 0 else 1.0)*float(floori(group_index/6.0))*105.0
			battle._add_squad(team,role,Vector2(x,y),Vector2.ZERO,amount,team==0)
			for soldier in battle.squads[-1].soldiers:
				_war_spawn_points[soldier] = soldier.position
			remaining -= amount
			group_index += 1
	if _war_mode=="campaign_current":
		_configure_campaign_paths()
	if core_diagnostic:
		_engine5_fixture = preload("res://battlefield/army/independent_battle_fixture.gd").new()
		_engine5_fixture.name = "IndependentBattleDiagnostic"
		add_child(_engine5_fixture)
		_engine5_fixture.z_index = 1
		_engine5_fixture.call("setup",battle,replenish,_war_mode in ["engine5_core_thread","engine5_core_no_troops","director_thread"],_war_mode != "engine5_core_no_troops",_war_mode in ["director_serial","director_thread"])
		if _war_mode == "engine5_playable":
			fire_at = 0.0
	battle.collect_bodies(bodies[0])
	_fit_forest_camera()
	camera.force_update_scroll()
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(),true)
	BulletSimulation.reset_ward_counters()
	SkeletonPose.reset_retained_counters()
	var war_seconds := 20.0
	if not interactive:
		for arg in OS.get_cmdline_user_args():
			if arg.begins_with("--war-seconds="):
				war_seconds = clampf(float(arg.get_slice("=",1)),5.0,120.0)
	_combat_profile.begin(war_seconds)
	_combat_profile.detailed = not _engine2_frame_only
	var deep_war := ("--war-deep-ai" in OS.get_cmdline_user_args()) or (interactive and is_instance_valid(_development_maps) and is_instance_valid(_development_maps._war_deep_ai) and _development_maps._war_deep_ai.button_pressed)
	_combat_profile.deep_ai = deep_war and _combat_profile.detailed
	_combat_profile.campaign_detail = _combat_profile.deep_ai
	_combat_profile.initial_metadata["deep_ai"] = _combat_profile.deep_ai
	_combat_profile.initial_units = total
	_combat_profile.variant = _war_mode
	_combat_profile.initial_metadata["native_ward_victims"] = battle.wards.use_native_victims
	_combat_profile.initial_metadata["native_ward_score"] = battle.wards.use_native_score
	_combat_profile.initial_metadata["ward_batch_plan"] = battle.wards.use_batch_plan
	_combat_profile.initial_metadata["native_army"] = battle.individual.use_native_army
	_combat_profile.initial_metadata["ward_workers"] = battle.wards.native_workers
	_combat_profile.initial_metadata["ordered_triangles"] = use_ordered_troop_triangles
	_combat_profile.initial_metadata["seed"] = _war_seed
	_combat_profile.initial_metadata["replenish"] = replenish
	_combat_profile.initial_metadata["suite"] = _war_run_token
	_combat_profile.initial_metadata["profile_revision"] = 8
	_combat_profile.initial_metadata["independent_core"] = core_diagnostic
	_combat_profile.initial_metadata["core_parity_verified"] = false if core_diagnostic else null
	_combat_profile.initial_metadata["bridge_profile"] = bridge_profile
	_combat_profile.initial_metadata["render_bridge_revision"] = 3
	_combat_profile.initial_metadata["engine4"] = engine4
	_combat_profile.initial_metadata["skeleton_state"] = battle.native_skeletons.enabled
	_combat_profile.initial_metadata["skeleton_state_shadow"] = battle.native_skeletons.shadow
	_combat_profile.initial_metadata["skeleton_resident"] = battle.native_skeletons.resident_brains
	_combat_profile.initial_metadata["skeleton_planned"] = battle.native_skeletons.native_planned
	_combat_profile.initial_metadata["skeleton_thread"] = battle.native_skeletons.threaded
	_combat_profile.initial_metadata["engine3"] = engine3
	_combat_profile.initial_metadata["async_planning"] = battle.native_world.async_planning
	_combat_profile.initial_metadata["persistent_motion"] = battle.native_world.persistent_motion
	_combat_profile.initial_metadata["unified_renderer"] = plan.renderer != null and plan.renderer.kind == "unified"
	_combat_profile.initial_metadata["suite_kind"] = _war_suite_kind
	_combat_profile.initial_metadata["suite_step"] = _war_suite_offset + _war_suite_total - _war_auto.size()
	_combat_profile.initial_metadata["suite_total"] = _war_suite_offset + _war_suite_total
	_combat_profile.initial_metadata["engine2"] = engine2
	_combat_profile.initial_metadata["native_world"] = battle.native_world.enabled
	_combat_profile.initial_metadata["world_workers"] = battle.native_world.workers
	_combat_profile.initial_metadata["world_shadow"] = battle.native_world.shadow
	_combat_profile.initial_metadata["world_motion"] = battle.native_world.motion_enabled
	_combat_profile.initial_metadata["world_motion_shadow"] = battle.native_world.motion_shadow
	_combat_profile.initial_metadata["open_navigation"] = battle.cover.use_empty_navigation
	_combat_profile.initial_metadata["native_skeleton_pose"] = _engine2_layer.use_native_pose if _engine2_layer != null else false
	_combat_profile.initial_metadata["persistent_canvas"] = _engine2_layer != null
	_combat_profile.initial_metadata["diagnostic"] = _war_mode if core_diagnostic or _engine2_frame_only or _engine2_no_troops or _engine2_frozen else ""
	_combat_profile.initial_metadata["instrumentation"] = "frame_only" if _engine2_frame_only else "detailed"
	_combat_profile.initial_metadata["debug_build"] = OS.is_debug_build()
	_combat_profile.initial_metadata["editor_feature"] = OS.has_feature("editor")
	_combat_profile.initial_metadata["ward_grouped"] = battle.wards.use_grouped_victims
	_combat_profile.initial_metadata["squad_melee"] = battle.individual.use_squad_melee
	_combat_profile.initial_metadata["native_approach"] = battle.individual.use_native_approach
	_combat_profile.initial_metadata["squad_motion"] = battle.individual.use_squad_motion
	_combat_profile.initial_metadata["campaign_native_motion"] = battle.use_campaign_native_motion
	_combat_profile.initial_metadata["group_ai"] = battle.individual.use_group_ai
	_combat_profile.initial_metadata["group_movement"] = battle.individual.use_group_movement
	_combat_profile.initial_metadata["group_fire_stagger"] = battle.individual.group_fire_stagger
	_combat_profile.initial_metadata["crowd_spacing"] = battle.crowd_spacing
	_combat_profile.initial_metadata["local_queries"] = battle.individual.use_local_query_reuse
	_combat_profile.initial_metadata["native_screened"] = battle.cover.use_native_screened
	_combat_profile.initial_metadata["retained_pose"] = use_retained_troop_packets
	_combat_profile.initial_metadata["retained_mesh"] = use_retained_troop_mesh
	var dll_path := "res://native/bullet_simulation.dll"
	if not FileAccess.file_exists(dll_path):
		dll_path = OS.get_executable_path().get_base_dir().path_join("bullet_simulation.dll")
	_combat_profile.initial_metadata["native_dll_sha256"] = FileAccess.get_sha256(dll_path) if FileAccess.file_exists(dll_path) else ""
	_combat_profile.initial_metadata["shared_atlas"] = _troop_bodies.use_shared_atlas
	_combat_profile.initial_metadata["health_batch"] = (use_batched_troop_bodies and not use_ordered_troop_triangles) or _war_mode == "health_only"
	_combat_profile.initial_metadata["flags"] = {"target_grid":battle.individual.use_target_grid,"native_scores":battle.individual.use_native_scores,"rear":battle.rear_safety.use_native_pressure,"movement":battle.use_native_steering,"ward":battle.wards.use_native_contacts,"bodies":use_batched_troop_bodies,"atlas":use_batched_troop_bodies and not use_ordered_troop_triangles and _war_mode!="mesh"}
	battle.performance = _combat_profile

func _play_engine5_courtyard() -> void:
	_start_campaign_profile("courtyard",PackedStringArray(["--campaign-mode=engine5_tactical","--campaign-count=200","--engine5-courtyard-play"]))

# A single public map selector action: native campaign workload, isolated from saves.
func _start_engine6_performance() -> void:
	if not is_instance_valid(_development_maps):
		return
	_close_development_maps()
	_development_maps.set_performance_result("")
	var args := PackedStringArray(["--campaign-mode=engine6", "--campaign-count=200", "--campaign-seconds=20", "--campaign-durable-roster"])
	if DisplayServer.get_name() == "headless":
		args.append("--campaign-headless")
		args.append("--campaign-cap=120")
	_start_campaign_profile("courtyard", args)
	_interactive_engine6_performance = true
	_development_location = DevelopmentMapMenu.Location.WAR_TEST
	if _engine6_failed:
		_finish_interactive_engine6_performance("성능 테스트 실패: Engine 6.0 초기화 오류")

func _finish_interactive_engine6_performance(message: String, details := "") -> void:
	_combat_profile.enabled = false
	GameSettings.end_benchmark()
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), false)
	_development_maps.set_performance_result(message, details)
	_open_development_maps()

func _start_war_options(total: int, mode: String, uncapped: bool, replenish: bool) -> void:
	_close_development_maps()
	if mode == "director_courtyard":
		_start_campaign_profile("courtyard",PackedStringArray(["--campaign-mode=director_courtyard","--campaign-count=200","--engine5-courtyard-play"]))
		return
	if mode == "engine5_terrain":
		_play_engine5_courtyard()
		return
	_war_auto.clear()
	_war_scale_counts.clear()
	_war_suite_total = 1
	_war_suite_kind = mode
	_war_suite_offset = 0
	_war_run_token = Time.get_datetime_string_from_system().replace(":","-")+"_"+str(Time.get_ticks_usec())
	var plan := LegacyProfileCatalog.suite(mode)
	_war_auto.assign(plan.modes)
	_war_scale_counts.assign(plan.counts)
	_war_suite_offset = plan.offset
	if not _war_auto.is_empty():
		_war_suite_total = _war_auto.size()
		mode = _war_auto.pop_front()
		if not _war_scale_counts.is_empty():
			total = _war_scale_counts.pop_front()
	_start_combat_profile(total,uncapped,mode=="baseline",true,mode,replenish)
	_development_location = DevelopmentMapMenu.Location.WAR_TEST

func _next_war_profile(token: String) -> void:
	if not _war_test or token != _war_run_token or _war_auto.is_empty():
		return
	var mode: String = _war_auto.pop_front()
	var count: int = _war_total if _war_scale_counts.is_empty() else _war_scale_counts.pop_front()
	_start_combat_profile(count,_war_uncapped,mode=="baseline",true,mode,_war_replenish)

# Reuse fallen slots rather than grow squads indefinitely. Test-only replacement
# copies a fresh unit state and replaces pressure-emitter ownership.
func _replenish_war_units() -> void:
	if not _profile_fixture or not _war_replenish:
		return
	for squad in battle.squads:
		for soldier in squad.soldiers:
			if soldier.hp > 0.0:
				continue
			soldier.hp = soldier.max_hp
			soldier.active = true
			soldier.position = _war_spawn_points.get(soldier,squad.home)
			soldier.previous = soldier.position
			soldier.velocity = Vector2.ZERO
			soldier.last_damage_at = -INF
			soldier.slowed_until = -INF
			soldier.stun_until = -INF
			soldier.ward_points.clear()
			soldier.heal_at = -1.0
			soldier.heal_patient = null
			soldier.mobile_warning = null
			soldier.lead_aim = Vector2.INF
			soldier.close_escape_until = -INF
			if soldier.skeleton != null:
				soldier.skeleton.swing_at = -INF
				soldier.skeleton.mark_native_dirty()
				soldier.skeleton.strike_until = -INF
				soldier.skeleton.mark_native_dirty()
			_war_replenished += 1

func _set_crowd_spacing_preview(enabled: bool) -> void:
	_crowd_spacing_preview = enabled
	if _group_preview_allowed() and not _war_test:
		battle.set_crowd_spacing(enabled)

func _group_preview_allowed() -> bool:
	return battle!=null and not stress and (not _profile_fixture or _war_mode=="campaign_current") and (not _war_test or _war_mode=="campaign_current") and not _courtyard_core_play

func _set_group_ai_preview(enabled: bool) -> void:
	_group_ai_preview=enabled
	if _group_preview_allowed() and not _war_test:
		battle.individual.use_group_ai=enabled
		battle.individual.begin_group_phase(-1)

func _set_group_fire_preview(enabled: bool) -> void:
	_group_fire_preview=enabled
	if _group_preview_allowed() and not _war_test:
		battle.individual.group_fire_stagger=enabled

func _set_group_movement_preview(enabled: bool) -> void:
	_group_movement_preview=enabled
	if _group_preview_allowed() and not _war_test:
		battle.individual.use_group_movement=enabled
		battle.cover.use_group_open_navigation=enabled
		battle.rear_safety.use_group_pressure_clear=enabled

func _set_native_motion_preview(enabled: bool) -> void:
	_native_motion_preview=enabled
	if _group_preview_allowed() and not _war_test:
		battle.use_campaign_native_motion=enabled

func _open_development_maps() -> void:
	_exit_zone.reset()
	_pause_combat()
	_development_maps.open()

func _close_development_maps() -> void:
	_practice_load_generation += 1
	_development_maps.hide()
	_resume_combat()
	_restore_stage_prefetch.call_deferred(_practice_load_generation)

const LORD_DUEL = preload("res://battlefield/lord_duel_arena.gd")

# Keep the practice menu responsive while the selected entry textures load.
# A newer selection or closing the menu invalidates the old continuation.
func _request_development_map(location: int) -> void:
	# Headless scripted menu fixtures assert the immediate canonical entry.
	if DisplayServer.get_name() == "headless":
		_start_development_map(location)
		return
	_practice_load_generation += 1
	var generation := _practice_load_generation
	var paths := CampaignRoute.entry_resource_paths(location)
	if CampaignRoute.ORDER.has(location) and location != DevelopmentMapMenu.Location.FOREST_PATH:
		for path in CampaignRoute.entry_resource_paths(DevelopmentMapMenu.Location.FOREST_PATH):
			if not paths.has(path):
				paths.append(path)
	_stage_resources.prepare(paths)
	while not _stage_resources.ready():
		await get_tree().process_frame
		if generation != _practice_load_generation or not _development_maps.visible:
			return
		_stage_resources.poll()
	if generation == _practice_load_generation and _development_maps.visible:
		_start_development_map(location)

func _restore_stage_prefetch(generation: int) -> void:
	if generation == _practice_load_generation and not _development_maps.visible:
		_prefetch_next_stage(_campaign_location() if forest_start or _village_active else -1)

func _prefetch_next_stage(location: int) -> void:
	# Fixed headless fixtures have no presentation interval to hide I/O.
	# The same entry manifest/cache is tested independently in headless.
	if DisplayServer.get_name() == "headless":
		_stage_resources.prepare(PackedStringArray())
		return
	_stage_resources.prepare(CampaignRoute.entry_resource_paths(CampaignRoute.next(location)))

func _start_development_map(location: int, fixed_work_fixture := false) -> void:
	_health_feedback.reset()
	_battle_skill_bar.reset_feedback()
	_resource_last_hp=Vector2.INF
	if _development_maps == null:
		return
	var choice := location as DevelopmentMapMenu.Location
	var locations := DevelopmentMapMenu.Location
	# Practice uses Engine 6.0; only explicit historical script fixtures can override it.
	var diagnostic_ai: OptionButton = _development_maps._campaign_ai
	var args:=OS.get_cmdline_user_args()
	var diagnostic_allowed:=DisplayServer.get_name()=="headless" or "--script" in OS.get_cmdline_args() or "--engine5-playtest" in args
	var selected_engine:=0 if "--legacy-campaign" in args else 5
	if diagnostic_allowed and is_instance_valid(diagnostic_ai):
		selected_engine=diagnostic_ai.selected
	_select_campaign_engine(selected_engine,diagnostic_allowed and is_instance_valid(_development_maps._campaign_render_batch) and _development_maps._campaign_render_batch.button_pressed)
	if choice in [locations.WAR_TEST,locations.WAR_TEST_BASELINE]:
		_close_development_maps()
		_war_auto.clear()
		_war_scale_counts.clear()
		_war_suite_total = 1
		_war_suite_offset = 0
		_war_suite_kind = ""
		_war_run_token = Time.get_datetime_string_from_system().replace(":","-")+"_"+str(Time.get_ticks_usec())
		if _war_test:
			_start_combat_profile(_war_total,_war_uncapped,_war_baseline,true,_war_mode,_war_replenish)
		else:
			_start_combat_profile(100,true,choice == locations.WAR_TEST_BASELINE,true)
		_development_location = choice
		return
	_close_development_maps()
	_start_campaign_run(choice,fixed_work_fixture)
	_live_profile_requested = is_instance_valid(_development_maps._campaign_record) and _development_maps._campaign_record.button_pressed

# F5 and Practice use the same run loader. Practice supplies only start data;
# its mode flag must never decide combat mechanics.
func _select_campaign_engine(selected_engine: int,render_batch: bool) -> void:
	_campaign_director_selected = selected_engine in [1,2,3,4]
	_director_execution_selected = selected_engine in [1,3,4]
	_director_resident_selected = selected_engine == 3
	_director_melee_selected = selected_engine == 4
	_engine6_selected = selected_engine == 5
	_campaign_render_batch_selected = render_batch

const ReaperCorridor=preload("res://battlefield/reaper_corridor.gd")
var _reaper_corridor: ReaperCorridor
const ReaperOpening=preload("res://ui/combat/reaper_opening.gd")
var _reaper_opening:=ReaperOpening.new()
const ReaperPresentation=preload("res://ui/combat/reaper_presentation.gd")
var _reaper_presentation:=ReaperPresentation.new()

func _finish_reaper_opening() -> void:
	_reaper_presentation.finish_story()
	_reaper_opening.clear()
	_wait_for_attack_release=true
	hud.queue_redraw()

func _start_campaign_run(location: int,fixed_work_fixture:=false,skip_corridor:=false,replay_prologue:=false) -> void:
	var practice:=location!=DevelopmentMapMenu.Location.CAMPAIGN
	unlocks=_campaign_unlocks if not practice else BattleUnlocks.new()
	if practice:unlocks.saves_enabled=false
	if location==DevelopmentMapMenu.Location.REAPER_CORRIDOR:
		_reset(false,true,false,false,BattleStage.Stage.MAP_A,false,true)
		_practice=true
		_development_location=location
		_reaper_presentation.start_corridor()
		return
	if not practice and not skip_corridor and (replay_prologue or not unlocks.prologue_completed) and not _skip_prologue:
		_reset(false,true,false,false,BattleStage.Stage.MAP_A,false,true)
		_reaper_opening.start()
		_reaper_presentation.start_corridor()
		return
	_reset_forest()
	_development_location=location
	_fixed_work_progression_disabled=fixed_work_fixture
	_practice=practice
	if location in [DevelopmentMapMenu.Location.CAMPAIGN,DevelopmentMapMenu.Location.FOREST_PATH]:
		_prefetch_next_stage(DevelopmentMapMenu.Location.FOREST_PATH)
		# Fixed headless script fixtures compare battle ticks, not presentation time.
		# The dedicated arrival test explicitly opts in; normal F5/5 use the same path.
		var diagnostic:=DisplayServer.get_name()=="headless" and "--script" in OS.get_cmdline_args() and "--test-reaper-arrival" not in OS.get_cmdline_user_args()
		if not skip_corridor and not fixed_work_fixture and not diagnostic and not _skip_prologue:
			_begin_forest_arrival(false)
		return
	# The snapshot contains starting resources, not a second scenario.
	var snapshot:=PracticeStart.build(location)
	_souls.grant(snapshot.souls)
	# Preserve the historical fixture's old seed order, but interactive
	# Practice uses the same stage ordinal as the canonical route.
	if not fixed_work_fixture and "--historical-director-fixture" not in OS.get_cmdline_user_args():
		_recruitment_stage_index=CampaignRoute.ordinal(location)
	_enter_campaign_stage(forest.area,location,snapshot.roster)

var _souls: SoulEconomy
var _soul_flash_at := -INF
var _soul_display_balance := 0
# Isolated session seed: restarting the same route within this instance
# cannot reroll the same eligible pool. New game launches vary the seed.
var _recruitment_session_seed := _new_recruitment_seed()

static func _new_recruitment_seed() -> int:
	var random := RandomNumberGenerator.new()
	random.randomize()
	return random.randi()
var _recruitment_history: Dictionary = {}
var _recruitment_stage_index := 0
var _retry_notice_until := -INF
const RESTART_HOLD_SECONDS:=0.8
var _restart_hold_started:int=-1
var _restart_key_latched:=false
var _restart_hold_progress:=0.0

func _protected_restart_enabled()->bool:
	return not _campaign_profile and not _profile_fixture and not _war_test and not _courtyard_core_play and not stress and not benchmark and (_reaper_corridor!=null or _run_progression_active())

func _restart_input_available()->bool:
	return _protected_restart_enabled() and not get_tree().paused and not shop_open and not pause_menu.visible and not upgrade_menu.visible and not run_exchange.visible and not exchange_room.visible and (_development_maps==null or not _development_maps.visible)

func _cancel_restart_hold()->void:
	if _restart_hold_started<0 and _restart_hold_progress==0.0:return
	_restart_hold_started=-1
	_restart_hold_progress=0.0
	_hud_redraw_at=0

func _handle_protected_restart(event:InputEventKey)->void:
	if not event.pressed:
		_restart_key_latched=false
		_cancel_restart_hold()
		return
	if event.echo or event.ctrl_pressed or event.alt_pressed or event.meta_pressed or not _restart_input_available():return
	if _restart_key_latched:return
	_restart_key_latched=true
	if player_hp<=0.0:
		_restart_from_keyboard()
		return
	_restart_hold_started=Time.get_ticks_usec()
	_restart_hold_progress=0.0
	_hud_redraw_at=0

func _advance_restart_hold(now:int,held:bool)->void:
	if _restart_hold_started<0:return
	if not held or player_hp<=0.0 or not _restart_input_available():
		_cancel_restart_hold()
		return
	_restart_hold_progress=clampf(float(now-_restart_hold_started)/1000000.0/RESTART_HOLD_SECONDS,0.0,1.0)
	if _restart_hold_progress>=1.0:
		_cancel_restart_hold()
		_restart_from_keyboard()

func _can_start_new_run()->bool:
	return _run_progression_active() and not _practice and _development_location==DevelopmentMapMenu.Location.CAMPAIGN and _reaper_corridor==null

func _new_run_from_pause()->void:
	if not pause_menu.visible or not _can_start_new_run():return
	_close_pause_menu()
	_start_campaign_run(DevelopmentMapMenu.Location.CAMPAIGN)
var _campaign_defeat_frozen := false
# Run-local hook for future effects, never saved as an acquired item.
var _recruitment_override_percent := -1

func _bind_recruitment(map: BattleStage) -> void:
	map.recruitment_seed = hash([_recruitment_session_seed, _recruitment_stage_index])
	_recruitment_stage_index += 1
	map.recruitment_history = _recruitment_history


func _reset_forest() -> void:
	_reset(false, true, false, false, BattleStage.Stage.MAP_A, true)
	_capture_stage_retry(forest.area,bodies[0])

func _exit_tree() -> void:
	_release_campaign_defeat()
	_finish_live_profile("exit")
	_stop_engine6()
	GameSettings.cancel_preview()
	GameSettings.end_benchmark()
	if is_instance_valid(_engine5_fixture):
		_engine5_fixture.call("shutdown")
		_engine5_fixture = null
	if is_instance_valid(_engine2_layer):
		_engine2_layer.release_native()
		_engine2_layer = null
	if get_tree().paused and (exchange_room.visible or upgrade_menu.visible or run_exchange.visible or pause_menu.visible or (_development_maps != null and _development_maps.visible)):
		CombatEffects.resume_clock()
		get_tree().paused = false
	Engine.time_scale = 1.0

func _reset(use_stress: bool, use_battle: bool = false, use_counter: bool = false, use_tactics: bool = false,
		start_stage := BattleStage.Stage.MAP_A, start_in_forest := false, start_in_corridor := false) -> void:
	_cancel_restart_hold()
	_clear_dev_z_aim()
	_reaper_opening.clear()
	_reaper_presentation.clear()
	_set_arrival_hud(1.0)
	_reaper_corridor=ReaperCorridor.new() if start_in_corridor else null
	_release_campaign_defeat()
	_reset_hud_occlusion()
	_finish_live_profile("reset")
	_health_feedback.reset()
	_battle_skill_bar.reset_feedback()
	_resource_last_hp=Vector2.INF
	_stop_engine6()
	_engine6_failed=false
	_engine6_last_stats.clear()
	_invalidate_stage_render_cache()
	_village_depth.release_resident_atlas()
	_live_profile_requested=false
	if _profile_fixture or _interactive_engine6_performance:
		_combat_profile.enabled = false
		RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(),false)
		GameSettings.end_benchmark()
	_interactive_engine6_performance = false
	if battle!=null:
		battle.director.clear()
		battle.director_melee.clear()
	_profile_fixture = false
	_war_test = false
	_campaign_profile = false
	_campaign_durable_roster=false
	_courtyard_core_play = false
	if is_instance_valid(_engine5_fixture):
		_engine5_fixture.call("shutdown")
		_engine5_fixture.queue_free()
		_engine5_fixture = null
	if is_instance_valid(_engine2_layer):
		_engine2_layer.shutdown()
		_engine2_layer = null
	_engine2_frame_only = false
	_engine2_no_troops = false
	_engine2_frozen = false
	use_batched_troop_bodies = false
	use_ordered_troop_triangles = false
	use_retained_troop_packets = false
	use_retained_troop_mesh = false
	TroopPose.retained_skeleton_pose = false
	TroopPose.retained_skeleton_mesh = false
	_retained_troop_frame = null
	_troop_bodies.prepare_shared_atlas(false)


	_recruitment_history = {}
	_retry_notice_until = -INF
	_recruitment_stage_index = 0
	_recruitment_override_percent = -1
	run_items.reset(hash([_recruitment_session_seed,"items"]))
	_practice_power_notice_until = -INF
	if exchange_room.visible:
		exchange_room.leave()
		_resume_combat()
	_room_visit={}
	_room_source=null
	if run_exchange.visible:
		run_exchange.hide()
		_resume_combat()
	_exchange_visit={}
	_souls = SoulEconomy.new() if start_in_forest else null
	_soul_flash_at = -INF
	_soul_display_balance = 0
	_exit_zone.reset()
	if forest != null and forest.area.bullets != bullets:
		forest.area.bullets.queue_free()
	if village != null and village.area.bullets != bullets:
		village.area.bullets.queue_free()
	village = null
	_village_active = false
	_development_location = DevelopmentMapMenu.Location.CAMPAIGN
	_fixed_work_progression_disabled = false
	forest = FOREST.new() if start_in_forest else null
	forest_start = start_in_forest
	_gate_campaign = start_in_forest
	_close_upgrade_menu()
	_clear_inspection_input()
	_cancel_focus()
	counter_feedback.stop()
	_stop_work_audio()
	stress = use_stress
	_forest_scenery.visible = forest_start
	_ground_response.reset(forest_start, village if _village_active else null)
	_chopping_tree.rotation = 0.0
	_forest_prop_alpha.clear()
	_forest_ground.texture = preload("res://art/environment/forest_path/forest_ground.webp")
	battle = null
	field_boss = null
	stage = start_stage
	for map in maps:
		if map != null and map.bullets != bullets:
			map.bullets.queue_free()
	maps.assign([null, null])
	_practice = use_battle and not stress and start_stage == BattleStage.Stage.MAP_B
	field_counter_until = 0.0
	field_next_counter = 0.0
	encounter = CounterEncounter.new() if use_counter else null
	barriers = BarrierSystem.new()
	spells = BattleSpells.new()
	spells.resurrection_fx.set_render_pool(_resurrection_render_pool)
	tactics = TacticalTrial.new(barriers, spells) if use_tactics else null
	bullets.clear()
	bodies = PackedVector2Array([Vector2(410, 565), Vector2(1510, 565)])
	if tactics != null:
		bodies[0] = Vector2(515, 638)
	if encounter != null:
		bodies[0] = Vector2(535, 555)
		encounter.collect(bodies[0])
	if use_battle or stress:
		battle = BattalionBattle.new()
		if _reaper_corridor!=null:
			battle.setup_prologue(ReaperCorridor.FIELD,barriers,spells)
			_reaper_corridor.setup(barriers, battle.cover)
			bodies[0]=ReaperCorridor.START
		elif forest_start:
			battle.setup_prologue(FOREST.FIELD, barriers, spells)
			forest.deploy_travelers(battle)
			bodies[0] = FOREST.START
		else:
			battle.setup(stress, barriers, spells, stage == BattleStage.Stage.MAP_B, true, stage == BattleStage.Stage.MAP_A)
			battle.pursuit_enabled = not stress
			bodies[0] = Vector2(1530, 1000) if stress else BattleStage.STARTS[stage]
		if not stress:
			rng.seed = 43120 + stage
		_configure_campaign_paths()
		battle.collect_bodies(bodies[0])
		if forest_start:
			forest.area = _map_from_current()
			forest.area.recruitment_guaranteed = true
			forest.setup_obstacles(forest.area)
			if forest.area.background_obstacles.floor != null:
				# Keep the existing static scene and its shadows/ferns; replace only its ground texture.
				_forest_ground.texture = forest.area.background_obstacles.floor
			_configure_native_entry_release(forest.area)
			forest.area.prepare_entry(bodies[0])
		elif not stress and _reaper_corridor==null:
			maps[stage] = _map_from_current()
			maps[stage].prepare_entry(bodies[0])
			battle.collect_bodies(bodies[0])
	old_player = bodies[0]
	combat_fx.reset(bodies[0])
	player_pose.reset()
	damage_numbers.clear()
	old_boss = bodies[1]
	camera.enabled = battle != null
	_blink_camera_elapsed = BLINK_CAMERA_TIME
	_blink_camera_offset = Vector2.ZERO
	if camera.enabled:
		_set_camera_limits(battle.field)
		_reset_camera_view(bodies[0])
	else:
		_zoom_default=1.0
		_zoom_target=1.0
		_zoom_origin=1.0
		_zoom_elapsed=CAMERA_ZOOM_TIME
		camera.zoom=Vector2.ONE
		camera.position=bodies[0]
	camera.force_update_scroll()
	player_target.max_hp = CombatTarget.PLAYER_STARTING_HP
	player_hp = player_target.max_hp
	_player_hit_immune_until = -INF
	_ignored_player_hit = false
	player_target.position = bodies[0]
	dash = FlightDash.new()
	player_support = SupportStatus.new()
	weapons = BattleWeapons.new()
	if use_battle and not stress:
		weapons.seed_chain(43120 + stage)
	upgrade_menu.arcane_rank = weapons.volley.rank
	upgrade_menu.arcane_beam_rank = 0
	upgrade_menu.arcane_shell_rank = 0
	upgrade_menu.arcane_projectile = weapons.volley.projectile_type()
	upgrade_menu.arcane_tracking = weapons.volley.auto_tracking
	upgrade_menu.arcane_ricochet = weapons.volley.ricochet
	upgrade_menu.arcane_slow = false
	_set_responsive_flight(false)
	_set_lightning_field(false)
	shop_open = false
	_battle_rewarded = false
	_wait_for_attack_release = false
	if battle != null and not stress:
		weapons.selected = BattleWeapons.Weapon.VOLLEY if start_in_forest or start_in_corridor else unlocks.starting_weapon as BattleWeapons.Weapon
	support_ready_at.fill(0.0)
	support_cast_at.fill(-10.0)
	player_velocity = Vector2.ZERO
	boss_hp = DUEL_OPPONENT_HP
	fire_at = 0.0
	boss_fire_at = 1.0
	boss_aim = Vector2.ZERO
	boss_volley = 0
	focus_ready_at = 0
	pending_path.clear()
	circles.clear()
	arcane_fx.clear()
	_arcane_lock_target = null
	_arcane_charge_aim = Vector2.INF

func _input(event: InputEvent) -> void:
	if not _developer_build and event is InputEventKey and event.physical_keycode in [KEY_F1, KEY_F2, KEY_F3, KEY_F4, KEY_F6, KEY_F7]:
		return
	if _courtyard_core_play:
		if event is InputEventKey and event.pressed and not event.echo:
			if event.physical_keycode == KEY_R:
				_play_engine5_courtyard()
			elif event.physical_keycode == KEY_ESCAPE:
				get_tree().quit()
		return
	if _campaign_profile:
		if _interactive_engine6_performance and is_instance_valid(_development_maps) and not _development_maps.visible and event is InputEventKey and event.pressed and not event.echo:
			if event.physical_keycode == KEY_5 or event.physical_keycode == KEY_ESCAPE:
				get_viewport().set_input_as_handled()
				if _combat_profile.enabled:
					_finish_interactive_engine6_performance("성능 테스트 중단")
				else:
					_open_development_maps()
			elif event.physical_keycode == KEY_R:
				get_viewport().set_input_as_handled()
				_start_engine6_performance()
		return
	# OS window switching must never toggle the in-game status panel.
	if event is InputEventKey and event.physical_keycode==KEY_TAB and event.alt_pressed:
		_clear_inspection_input()
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.physical_keycode==KEY_R and _protected_restart_enabled():
		_handle_protected_restart(event)
		get_viewport().set_input_as_handled()
		return
	if exchange_room.visible:return
	if upgrade_menu.visible or run_exchange.visible or pause_menu.visible or (_development_maps != null and _development_maps.visible):
		return
	if _development_maps != null and event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_5:
		get_viewport().set_input_as_handled()
		_open_development_maps()
		return
	if _reaper_corridor!=null or _reaper_presentation.arrival_remaining>0.0:
		if event is InputEventKey and event.pressed and not event.echo:
			match event.physical_keycode:
				KEY_ESCAPE:_open_pause_menu()
				KEY_R:_restart_from_keyboard()
				KEY_F9:_handle_f9(event)
		return
	if player_hp<=0.0 and _can_retry_campaign_stage():
		if event is InputEventKey and event.pressed and not event.echo:
			if event.physical_keycode==KEY_R:
				_restart_from_keyboard()
			elif event.physical_keycode==KEY_ESCAPE:
				_open_pause_menu()
		get_viewport().set_input_as_handled()
		return
	if _profile_fixture and _war_mode == "engine5_playable":
		if event is InputEventKey and event.pressed and not event.echo:
			if event.physical_keycode == KEY_R:
				_start_war_options(200,"engine5_playable",true,true)
			elif event.physical_keycode == KEY_ESCAPE:
				_open_pause_menu()
		return
	# Consume the real HUD click before any combat input (including counter fire).
	if event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT and event.pressed and _status_hud_visible() and _status_hud_rect(get_viewport_rect().size).has_point(event.position):
		get_viewport().set_input_as_handled()
		_wait_for_attack_release=true
		_open_upgrade_menu()
		return
	if _can_open_status() and event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_TAB:
		get_viewport().set_input_as_handled()
		_open_upgrade_menu()
		return
	# Number 4 is a Practice-only loadout shortcut, not a fourth weapon.
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode==KEY_4:
		if _grant_practice_full_build():
			get_viewport().set_input_as_handled()
			return
	# Shared progression input precedes either combat owner.
	# The arsenal remains available only after a normal non-practice defeat/win.
	if battle != null and not stress and not shop_open and _playing() and event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_G:
		if _open_run_exchange():
			get_viewport().set_input_as_handled()
			return
	if battle != null and not stress and not _run_progression_active() and _arsenal_input(event):
		return
	# Native combat is the only owner. Reuse input/UI, never legacy soldier AI.
	if _engine6_wants_map() and not _engine6_duel_map():
		if event is InputEventKey and event.physical_keycode==KEY_Q:
			if not event.echo:
				_engine6_lightning_input(event.pressed,get_global_mouse_position())
			return
		if _camera_zoom_input(event):
			get_viewport().set_input_as_handled()
			return
		if event is InputEventKey and event.pressed and not event.echo:
			match event.physical_keycode:
				KEY_ESCAPE:
					if lightning_aiming:
						lightning_aiming=false
					else:
						_open_pause_menu()
				KEY_F:
					_try_blink(get_global_mouse_position())
				KEY_E:
					_engine6_raise()
				KEY_SHIFT:
					if _playing():
						_try_player_dash(_move_direction(),get_global_mouse_position())
				KEY_1, KEY_2, KEY_3:
					weapons.selected = (int(event.physical_keycode)-KEY_1) as BattleWeapons.Weapon
					weapons.volley.cancel_pending()
				KEY_R:
					_restart_from_keyboard()
					get_viewport().set_input_as_handled()
				KEY_F9:
					_handle_f9(event)
		if event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_RIGHT:
			if not event.pressed:
				player_shield.release(_can_use_abilities())
			elif _can_use_abilities():
				player_shield.press(barriers.mana[0])
		return
	if battle != null and not stress and _camera_zoom_input(event):
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.physical_keycode == KEY_E and battle != null and not stress:
		if not event.echo:
			_handle_resurrection_input(event.pressed, get_global_mouse_position())
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.physical_keycode == KEY_Q and _spell_cover() != null:
		if not event.echo:
			_handle_lightning_input(event.pressed, get_global_mouse_position())
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode in [KEY_W,KEY_A,KEY_S,KEY_D,KEY_UP,KEY_LEFT,KEY_DOWN,KEY_RIGHT] and not stress and _playing() and not shop_open:
			dash.remember_movement(_move_direction())
		match event.physical_keycode:
			KEY_F:
				if _spell_cover() != null:
					get_viewport().set_input_as_handled()
					_try_blink(get_global_mouse_position())
					return
			KEY_ESCAPE:
				get_viewport().set_input_as_handled()
				if lightning_aiming:
					lightning_aiming = false
				elif stroke != null:
					_cancel_focus()
				else:
					_open_pause_menu()
				return
			KEY_1, KEY_2, KEY_3:
				var slot := int(event.physical_keycode) - KEY_1
				if battle != null and not stress:
					weapons.selected = slot as BattleWeapons.Weapon
					weapons.volley.cancel_pending()
				else:
					_cast_support(slot as SupportStatus.Skill)
			KEY_SHIFT:
				if not stress and _playing() and not shop_open:
					_try_player_dash(_move_direction(), get_global_mouse_position())
					get_viewport().set_input_as_handled()
			KEY_R:
				_restart_from_keyboard()
				get_viewport().set_input_as_handled()
			KEY_E:
				if tactics != null and _combat_active():
					var cursor := get_global_mouse_position()
					if spells.summon(cursor, barriers.clock, _wall_bounds(), tactics.cover):
						player_pose.cast(cursor - bodies[0], barriers.clock)
			KEY_F1: _reset(false)
			KEY_F2: _reset(not stress, true)
			KEY_F3: _reset(false, true)
			KEY_F4: _reset(false, false, true)
			KEY_F6: _reset(false, false, false, true)
			KEY_F7: _reset(false, true, false, false, BattleStage.Stage.MAP_B)
			KEY_F9:
				_handle_f9(event)
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed and encounter != null and _playing():
		var aim: Vector2 = get_canvas_transform().affine_inverse() * event.position
		if encounter.fire_counter(aim, barriers.clock, bullets, player_support.attack_bonus(barriers.clock)):
			player_pose.cast(aim - bodies[0], barriers.clock)
			fire_at = barriers.clock + 0.16
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed and not _dev_z_held():
		weapons.volley.cancel_constellation()
		if weapons.volley.beam_rank == 0:
			weapons.volley.cancel_regular()
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed and battle != null and _combat_active() and barriers.clock < field_counter_until:
		var aim: Vector2 = field_counter_point.direction_to(get_canvas_transform().affine_inverse() * event.position)
		if aim != Vector2.ZERO:
			CounterEncounter.launch_counter(field_counter_point, aim, bullets, player_support.attack_bonus(barriers.clock), battle.wards, barriers.clock)
			field_counter_until = 0.0
			weapons.volley.cancel_pending()
			fire_at = barriers.clock + 0.16
	if event is InputEventMouseMotion and stroke != null:
		var point: Vector2 = get_canvas_transform().affine_inverse() * event.position
		_sample_stroke(point)
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT:
		if battle != null and not stress:
			if not event.pressed:
				player_shield.release(_can_use_abilities())
			elif _can_use_abilities():
				player_shield.press(barriers.mana[0])
			return
		var cursor: Vector2 = get_canvas_transform().affine_inverse() * event.position
		if event.pressed and stroke == null and _combat_active() and _wall_bounds().has_point(cursor):
			_end_slow_motion()
			_begin_focus(cursor)
		elif not event.pressed and stroke != null:
			_sample_stroke(cursor, true)
			pending_path = stroke.points
			_cancel_focus()

func _spell_cover() -> FormationCover:
	if tactics != null:
		return tactics.cover
	if battle != null and not stress:
		return battle.cover
	return null

func _set_lightning_field(enabled: bool) -> void:
	lightning_field_enabled = enabled
	upgrade_menu.lightning_field = enabled
	lightning_aiming = false

func _handle_lightning_input(pressed: bool, cursor: Vector2) -> void:
	if not pressed:
		if lightning_aiming:
			lightning_aiming = false
			_try_lightning_field(cursor)
		return
	if not _can_use_abilities() or barriers.clock < spells.ready[1]:
		return
	if lightning_field_enabled:
		lightning_aiming = true
		return
	var tracker := battle.wards if battle != null and not stress else null
	var ready_before := spells.ready[1]
	spells.shoot(bodies[0], cursor, barriers.clock, bullets, tracker)
	if spells.ready[1] > ready_before:
		_begin_entry_combat()
		player_pose.cast(cursor - bodies[0], barriers.clock)

func _try_lightning_field(center: Vector2) -> bool:
	if not _can_use_abilities() or barriers.clock < spells.ready[1] or not BattleSpells.valid_field_target(bodies[0], center, _wall_bounds()):
		return false
	_begin_entry_combat()
	var now := barriers.clock
	var contacts := PackedVector2Array()
	if tactics != null:
		for enemy in tactics.enemies:
			if enemy.hp > 0.0 and BattleSpells.field_contains(center, enemy.point):
				tactics.stun_lightning(enemy, now, BattleSpells.FIELD_STUN)
				contacts.append(enemy.point)
	elif battle != null:
		for target in battle.living_targets(1, false):
			if BattleSpells.field_contains(center, target.position):
				battle.stun_lightning(target as BattalionBattle.Soldier, now, BattleSpells.FIELD_STUN)
				contacts.append(target.position)
		if field_boss != null and field_boss.can_be_targeted_by(0) and BattleSpells.field_contains(center, field_boss.position):
			field_boss.hit_lightning(now, BattleSpells.FIELD_STUN)
			contacts.append(field_boss.position)
	spells.cast_field(bodies[0], center, contacts, now)
	player_pose.cast(center - bodies[0], now)
	return true

func _resurrection_available() -> bool:
	if not _can_use_abilities() or battle == null or stress or battle.resurrection_sealed:
		return false
	if _combat_active():
		return true
	for squad in battle.squads:
		if squad.team != 0:
			continue
		for soldier in squad.soldiers:
			if battle.has_grave(soldier) and soldier.position.distance_squared_to(bodies[0]) <= BattleSpells.RESURRECTION_RADIUS ** 2:
				return true
	return false

func _handle_resurrection_input(pressed: bool, _cursor: Vector2) -> void:
	if not pressed:
		return
	if _engine6_duel_map() and is_instance_valid(_engine6):
		if _can_use_abilities() and barriers.clock >= spells.ready[2]:
			_engine6_duel_raise_requested=true
			_engine6_duel_raise_origin=bodies[0]
		return
	if is_instance_valid(_engine6):
		_engine6_raise()
		return
	if _try_resurrection():
		lightning_aiming=false

func _resurrection_plan() -> Dictionary[BattalionBattle.Soldier, Vector2]:
	if not _resurrection_available():
		return {}
	var occupied := _spell_occupants()
	var player := bodies[0]
	occupied.append(Vector3(player.x, player.y, BODY_RADIUS))
	return battle.resurrection_plan(occupied, player)

func _try_resurrection() -> bool:
	if barriers.clock < spells.ready[2] or not _resurrection_available() or battle.resurrection_queue.running():
		return false
	if not battle.resurrection_queue.start(battle, bodies[0], barriers.clock):
		spells.resurrection_fx.show_range(bodies[0], barriers.clock, false)
		return false
	spells.ready[2] = barriers.clock + BattleSpells.COOLDOWNS[2]
	spells.resurrection_fx.cast_local(bodies[0], barriers.clock)
	player_pose.resurrect(barriers.clock)
	return true

func _advance_resurrection_queue() -> void:
	if not battle.resurrection_queue.wave_has_reached_next(barriers.clock):
		return
	var occupied := _spell_occupants()
	var player := bodies[0]
	occupied.append(Vector3(player.x, player.y, BODY_RADIUS))
	var raised := battle.resurrection_queue.advance(battle, occupied, barriers.clock)
	for i in raised.size():
		spells.resurrection_fx.add_player_landing(battle.resurrection_queue.landed_graves[i], raised[i], barriers.clock)
	if not battle.resurrection_queue.running() and battle.resurrection_queue.raised == 0:
		spells.ready[2] = barriers.clock


func _spell_occupants() -> PackedVector3Array:
	var occupied: PackedVector3Array
	if is_instance_valid(_engine6) and not _engine6_duel_map():
		# This is an explicit skill-time snapshot only, not a per-tick roster export.
		occupied=_engine6.host.campaign_occupants()
	else:
		occupied=tactics.blink_obstacles() if tactics!=null else battle.blink_obstacles()
	if spells.hp > 0.0:
		occupied.append(Vector3(spells.point.x, spells.point.y, BattleSpells.GOLEM_HIT_RADIUS))
	if field_boss != null and field_boss.active and field_boss.hp > 0.0:
		occupied.append(Vector3(field_boss.position.x, field_boss.position.y, field_boss.hit_radius))
	return occupied

func _try_blink(cursor: Vector2) -> bool:
	var cover := _spell_cover()
	if cover == null or not _can_use_abilities() or barriers.clock < spells.ready[3] or stroke != null:
		return false
	var occupied := _spell_occupants()
	var landing := BattleSpells.blink_landing(cursor, occupied, _wall_bounds(), cover)
	var lord_gate := village as LordGate if _village_active else null
	if lord_gate != null and not lord_gate.allows_blink(landing):
		return false
	var origin := bodies[0]
	if not landing.is_finite() or landing.is_equal_approx(origin):
		return false

	if is_instance_valid(_engine6) and not _engine6.host.campaign_blink(landing):
		return false
	spells.blink_from = origin
	spells.blink_to = landing
	spells.blink_at = barriers.clock
	spells.ready[3] = barriers.clock + BattleSpells.COOLDOWNS[3]
	bodies[0] = landing
	_check_entry_boundary()
	old_player = landing
	player_target.position = landing
	player_velocity = Vector2.ZERO
	dash.cancel()
	combat_fx.reset(landing, true)
	player_pose.settle()
	player_pose.cast(landing - origin, barriers.clock)
	if tactics != null:
		tactics.collect(landing)
	else:
		if not is_instance_valid(_engine6):
			battle.invalidate_player_aim()
			battle.collect_bodies(landing, field_boss, _player_projectile_radius())
		_retarget_blink_camera(origin, landing)
	return true

func _retarget_blink_camera(origin: Vector2, landing: Vector2) -> void:
	_blink_camera_elapsed = BLINK_CAMERA_TIME
	_blink_camera_offset = Vector2.ZERO
	if _profile_fixture:
		# Keep the explicit diagnostic full-map view fixed.
		_fit_forest_camera()
		camera.force_update_scroll()
		return
	var target := _bounded_camera_center(landing)
	var current := _bounded_camera_center(camera.get_screen_center_position())
	if origin.distance_squared_to(landing) <= BLINK_CAMERA_DISTANCE ** 2 and _view_bounds().grow(-45.0 / camera.zoom.x).has_point(landing):
		_blink_camera_offset = current - target
		_blink_camera_elapsed = 0.0
	camera.position = _bounded_camera_center(target + _blink_camera_offset)
	camera.force_update_scroll()

func _sample_stroke(point: Vector2, final: bool = false) -> void:
	var bounds := _wall_bounds()
	stroke.sample(point.clamp(bounds.position, bounds.end), final)

func _cast_support(skill: SupportStatus.Skill) -> void:
	var clock := barriers.clock
	if stress or not _playing() or clock < support_ready_at[skill]:
		return
	var center := bodies[0]
	player_hp = player_support.apply(skill, player_hp, player_target.max_hp, clock)
	if tactics != null:
		tactics.apply_support(skill, center, clock)
	elif battle != null:
		battle.apply_support(skill, center)
	elif encounter != null and center.distance_squared_to(CounterEncounter.ARTILLERY) <= SupportStatus.REACH * SupportStatus.REACH:
		encounter.artillery_health = encounter.artillery_support.apply(skill, encounter.artillery_health, CounterEncounter.ARTILLERY_HP, clock)
	support_ready_at[skill] = clock + SupportStatus.COOLDOWNS[skill]
	support_cast_at[skill] = clock
	support_centers[skill] = center

func _hurt_player(damage: float) -> void:
	if _campaign_profile and _campaign_durable_roster:
		return
	_blocked_player_hit = false
	_ignored_player_hit = false
	if damage <= 0.0 or player_hp <= 0.0:
		return
	if dash.protected_time > 0.0 or _player_hit_immune():
		_ignored_player_hit = true
		return
	var remaining := player_support.remaining_damage(damage, barriers.clock)
	_blocked_player_hit = damage > 0.0 and remaining <= 0.0
	var before := player_hp
	if remaining > 0.0:
		player_hp = CombatTarget.health_after_hit(player_hp, remaining)
	if before > player_hp:
		_player_hit_immune_until = barriers.clock + PLAYER_HIT_INVULNERABILITY
	if not stress and before > player_hp:
		damage_numbers.record(player_target.get_instance_id(), DamageNumbers.anchor_for(bodies[0], DamageNumbers.Kind.PLAYER, Rect2(-PlayerPose.PIVOT * (PlayerPose.DISPLAY_SIZE / PlayerPose.CELL), Vector2.ONE * PlayerPose.DISPLAY_SIZE)),
			before - player_hp, CombatEffects.now(), true)

func _show_player_hit(id: int, point: Vector2, radius: float, loss: float, role: int = -1) -> void:
	if battle != null and loss > 0.0 and not weapons.beam.impact_fx.is_empty():
		_player_damaged_targets[id] = true
	var kind := DamageNumbers.Kind.NORMAL
	var body := TroopPose.DIRECTIONAL_RECT
	if field_boss != null and id == field_boss.get_instance_id():
		kind = DamageNumbers.Kind.BOSS
		body = Rect2(-78, -129, 156, 156) if field_boss is LORD_DUEL.LordMage else Rect2(-radius, -radius, radius * 2, radius * 2)
	elif id == -1:
		kind = DamageNumbers.Kind.BOSS
		body = Rect2(-radius, -radius, radius * 2, radius * 2)
	elif role == BattalionBattle.Role.KNIGHT:
		kind = DamageNumbers.Kind.ELITE
		body = KnightPose.BODY
	elif role == BattalionBattle.Role.GIANT_SKELETON:
		kind = DamageNumbers.Kind.GIANT
		body = GiantSkeletonPose.BODY
	elif role == BattalionBattle.Role.TRAVELER:
		body = CivilianPose.BODY
	elif role == BattalionBattle.Role.SKELETON:
		body = SkeletonPose.BODY
	if loss > 0.0 and _view_bounds().has_point(point):
		damage_numbers.record(id, DamageNumbers.anchor_for(point, kind, body), loss, CombatEffects.now(), false, kind)

func _begin_focus(cursor: Vector2) -> void:
	stroke = BarrierStroke.new(cursor)
	focus_paid = not _start_slow_motion()

func _start_slow_motion() -> bool:
	var now := CombatEffects.ticks_usec()
	if focus_deadline > 0 or now < focus_ready_at or barriers.mana[0] < BarrierSystem.FOCUS_COST:
		return false
	focus_deadline = now + FOCUS_DURATION
	Engine.time_scale = FOCUS_SCALE
	return true

func _end_slow_motion() -> void:
	if focus_deadline == 0:
		return
	barriers.mana[0] = maxf(0.0, barriers.mana[0] - BarrierSystem.FOCUS_COST)
	focus_paid = true
	focus_deadline = 0
	focus_ready_at = CombatEffects.ticks_usec() + FOCUS_REUSE
	Engine.time_scale = 1.0

func _cancel_focus() -> void:
	lightning_aiming = false
	_end_slow_motion()
	player_shield.reset()
	stroke = null

func _lose_focus() -> void:
	_cancel_restart_hold()
	dash.clear_buffer()
	_clear_inspection_input()
	if pause_menu.visible:
		return
	_inspected_target = null
	weapons.volley.cancel_pending()
	_cancel_focus()
	pending_path.clear()

func _playing() -> bool:
	if tactics != null:
		return player_hp > 0.0 and not tactics.won
	if encounter != null:
		return player_hp > 0.0 and not encounter.won
	if battle != null and not stress:
		return player_hp > 0.0
	return stress or (player_hp > 0.0 and (field_boss.hp > 0.0 if field_boss != null else boss_hp > 0.0))

# Victory controls the encounter lifecycle, not the player's ability to act.
func _can_use_abilities() -> bool:
	return not _reaper_opening.active and _reaper_presentation.arrival_remaining<=0.0 and _playing() and not shop_open and not upgrade_menu.visible and not run_exchange.visible and not exchange_room.visible and not pause_menu.visible

func _entry_map() -> BattleStage:
	if battle == null or stress:
		return null
	if forest_start:
		return forest.area
	return _active_map()

func _entry_preparing() -> bool:
	var map := _entry_map()
	return map != null and map.entry_initialized and not map.combat_started and not map.cleared and (
		battle.counts.y > 0 or (field_boss != null and field_boss.hp > 0.0))

func _begin_entry_combat() -> void:
	if _entry_preparing():
		_entry_map().begin_combat(bodies[0])
		_clear_inspection_input()
		# The duel boss is visible in preparation but its combat timers only
		# start here. Include it in the first attack's collision snapshot.
		if field_boss is LORD_DUEL.LordMage:
			field_boss.activate_for_combat(barriers.clock)
			battle.collect_bodies(bodies[0],field_boss,_player_projectile_radius())
		if forest_start:
			forest.stop_workstations()
			_chopping_tree.rotation = 0.0
		elif _village_active:
			village.end_preparation()
		_stop_work_audio()

func _check_entry_boundary() -> void:
	if _entry_preparing() and not _entry_map().entry_safe_zone.has_point(bodies[0]):
		_begin_entry_combat()

func _combat_active() -> bool:
	if _reaper_corridor!=null:return false
	if _entry_preparing():
		return false
	if _village_active:
		return _playing() and (battle.counts.y > 0 or (field_boss != null and field_boss.hp > 0.0))
	if forest_start:
		return _playing() and battle.counts.y > 0
	var map := _active_map()
	return _playing() and (map == null or not map.cleared)

func _active_map() -> BattleStage:
	if _village_active:
		return village.area
	return maps[stage]

func _run_won() -> bool:
	return maps[0] != null and maps[1] != null and maps[0].cleared and maps[1].cleared

func _can_open_status()->bool:
	return _reaper_corridor==null and battle!=null and not stress and not shop_open and not (player_hp<=0.0 and _can_retry_campaign_stage())

func _open_status_from_pause()->void:
	if not pause_menu.visible or not _can_open_status() or upgrade_menu.visible:return
	_status_from_pause=true
	pause_menu.hide()
	_open_upgrade_menu()

func _open_upgrade_menu() -> void:
	_exit_zone.reset()
	weapons.volley.cancel_pending()
	upgrade_menu.player_base_values = {
		&"health": player_target.max_hp,
		&"mana": BarrierSystem.MAX_MANA,
		&"utility": FLIGHT_SPEED,
	}
	upgrade_menu.arcane_rank = weapons.volley.rank
	upgrade_menu.arcane_beam_rank = weapons.volley.beam_rank
	upgrade_menu.arcane_shell_rank = weapons.volley.shell_rank
	upgrade_menu.arcane_slow = weapons.volley.slow_sigil
	upgrade_menu.responsive_flight = responsive_flight
	upgrade_menu.lightning_field = lightning_field_enabled
	upgrade_menu.arcane_projectile = weapons.volley.projectile_type()
	upgrade_menu.arcane_tracking = weapons.volley.auto_tracking
	upgrade_menu.arcane_ricochet = weapons.volley.ricochet
	upgrade_menu.flight_inertia = _base_flight_inertia()
	upgrade_menu.run_xp = floori(_run_xp())
	upgrade_menu.dashboard.return_to_pause=_status_from_pause
	_sync_army_menu()
	upgrade_menu.show()
	if not _status_from_pause:_pause_combat()

func _sync_army_menu() -> void:
	var army := battle
	upgrade_menu.army_location = "차원의 교역소" if exchange_room.visible else village.map_title if _village_active else ("숲길" if forest_start else BattleStage.TITLES[stage])
	var living := army.legion_counts() if army != null else PackedInt32Array([0,0,0,0,0])
	upgrade_menu.recruitment_override_percent = _recruitment_override_percent
	upgrade_menu.recruitment_opening_guarantee = _entry_map() != null and _entry_map().recruitment_guaranteed
	upgrade_menu.army_live_by_role = living
	upgrade_menu.army_total_by_role = army.legion_total_counts() if army != null else living.duplicate()
	upgrade_menu.souls = _souls
	_sync_run_status()


	upgrade_menu.queue_redraw()

func _base_flight_inertia() -> Vector3:
	var tick := 1.0 / Engine.physics_ticks_per_second
	var accel_ticks := ceili(FLIGHT_SPEED / (FLIGHT_ACCELERATION * tick))
	var speed := FLIGHT_SPEED
	var brake_ticks := 0
	var drift := 0.0
	while speed > 0.0:
		speed = move_toward(speed, 0.0, FLIGHT_BRAKING * tick)
		drift += speed * tick
		brake_ticks += 1
	return Vector3(accel_ticks * tick * 1000.0, brake_ticks * tick * 1000.0, drift)

func _set_responsive_flight(enabled: bool) -> void:
	responsive_flight = enabled
	upgrade_menu.responsive_flight = enabled

func _close_upgrade_menu() -> void:
	if not upgrade_menu.visible:
		return
	upgrade_menu.hide()
	weapons.volley.cancel_pending()
	if _status_from_pause:
		_status_from_pause=false
		pause_menu.open(_can_restart_current_map(),battle!=null and not stress,_can_open_status(),_can_replay_prologue(),_reaper_corridor!=null,_can_start_new_run(),_can_retry_campaign_stage())
		pause_menu.focus_status()
		return
	_resume_combat()

func _open_pause_menu() -> void:
	_exit_zone.reset()
	_pause_combat()
	pause_menu.open(_can_restart_current_map(), battle != null and not stress,_can_open_status(),_can_replay_prologue(),_reaper_corridor!=null,_can_start_new_run(),_can_retry_campaign_stage())

func _can_replay_prologue() -> bool:
	return battle!=null and not stress and not _practice and not _profile_fixture and _development_location==DevelopmentMapMenu.Location.CAMPAIGN and _reaper_corridor==null and _reaper_presentation.arrival_remaining<=0.0 and _campaign_unlocks!=null and _campaign_unlocks.prologue_completed and not _skip_prologue

func _replay_prologue_from_pause() -> void:
	if not pause_menu.visible or not _can_replay_prologue():return
	_close_pause_menu()
	_start_campaign_run(DevelopmentMapMenu.Location.CAMPAIGN,false,false,true)

func _close_pause_menu() -> void:
	pause_menu.hide()
	_resume_combat()

func _handle_f9(event: InputEventKey) -> void:
	if _developer_build and event.ctrl_pressed and battle!=null and not stress:
		show_battle_debug=not show_battle_debug
	elif not event.ctrl_pressed and not event.shift_pressed:
		GameSettings.toggle_fps()
	get_viewport().set_input_as_handled()

# R uses the canonical stage-entry retry; a completed normal stage may
# only leave its run through an explicit new-run confirmation.
func _restart_from_keyboard() -> void:
	if _reaper_corridor!=null:
		_start_campaign_run(DevelopmentMapMenu.Location.REAPER_CORRIDOR if _practice else DevelopmentMapMenu.Location.CAMPAIGN,false,false,true)
		return
	if _retry_campaign_stage():return
	if _village_active and village is LORD_DUEL:
		_restart_lord_duel()
	elif _can_start_new_run():
		_open_pause_menu()
		pause_menu.confirm_new_run()
	elif _development_location != DevelopmentMapMenu.Location.CAMPAIGN:
		_start_development_map(_development_location)
	elif forest_start or _village_active:
		_start_campaign_run(DevelopmentMapMenu.Location.CAMPAIGN)
	else:
		_reset(stress,battle!=null,encounter!=null,tactics!=null,BattleStage.Stage.MAP_A,battle!=null and not stress)

func _restart_from_pause() -> void:
	if _reaper_corridor!=null:
		_close_pause_menu()
		_start_campaign_run(DevelopmentMapMenu.Location.REAPER_CORRIDOR if _practice else DevelopmentMapMenu.Location.CAMPAIGN,false,false,true)
		return
	if _retry_campaign_stage():
		_close_pause_menu()
		return
	if _village_active and village is LORD_DUEL:
		_restart_lord_duel()
		_close_pause_menu()
		return
	if _development_location != DevelopmentMapMenu.Location.CAMPAIGN:
		pause_menu.hide()
		_start_development_map(_development_location)
		return
	if _can_restart_current_map():
		_restart_current_map()
	_close_pause_menu()

func _can_restart_current_map() -> bool:
	if _reaper_corridor!=null or _can_retry_campaign_stage():return true
	if _village_active and village is LORD_DUEL:
		return true
	if _can_start_new_run():return false
	if _development_location != DevelopmentMapMenu.Location.CAMPAIGN:
		return true
	var map := _active_map()
	return not forest_start and not _village_active and battle != null and not stress and player_hp > 0.0 and map != null and not map.cleared

func _pause_combat() -> void:
	_cancel_restart_hold()
	player_shield.clear_release_grace()
	dash.clear_buffer()
	if exchange_room.visible:exchange_room.blocked=true
	_finish_live_profile("pause")
	lightning_aiming = false
	_clear_inspection_input()
	CombatEffects.pause_clock()
	get_tree().paused = true
	# Inline presentation preserves the original paused fraction (1.0)
	# and redraws correctly on viewport/menu changes without _process.
	_sync_village_depth(0.0)
	_clear_native_world_packets()
	_clear_peaceful_ground_details()
	queue_redraw()
	_refresh_lord_visual()
	hud.queue_redraw()
	skill_hud.queue_redraw()
	_damage_visual.queue_redraw()

func _resume_combat() -> void:
	if not Input.is_physical_key_pressed(KEY_R):_restart_key_latched=false
	if exchange_room.visible:
		exchange_room.blocked=false
		exchange_room.queue_redraw()
		return
	if not _campaign_defeat_frozen:CombatEffects.resume_clock()
	if not Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
		player_shield.release()
	_wait_for_attack_release = true
	get_tree().paused = false

func _set_arcane_rank(rank: int) -> void:
	weapons.volley.rank = rank
	weapons.volley.cancel_pending()

func _set_arcane_beam_rank(rank: int) -> void:
	weapons.volley.beam_rank = rank
	weapons.volley.cancel_pending()
	weapons.beam.clear()
	if is_instance_valid(_engine6):
		_engine6.host.campaign_clear_arcane_beams()

func _equip_arcane_projectile(type: int, rank: int) -> void:
	_set_arcane_beam_rank(rank if type == ArcaneVolley.Projectile.BEAM else 0)
	weapons.volley.shell_rank = rank if type == ArcaneVolley.Projectile.SHELL else 0

func _set_arcane_slow(enabled: bool) -> void:
	weapons.volley.slow_sigil = enabled

func _set_arcane_tracking(enabled: bool) -> void:
	weapons.volley.auto_tracking = enabled

func _set_arcane_ricochet(enabled: bool) -> void:
	weapons.volley.ricochet = enabled
	_arcane_lock_target = null
	_native_arcane_lock_id=0
	_arcane_charge_aim = Vector2.INF

func _arsenal_input(event: InputEvent) -> bool:
	if event is InputEventKey and event.pressed and not event.echo:
		var key: int = event.physical_keycode
		if (not _playing() or _run_won()) and not _practice and key == KEY_G:
			shop_open = not shop_open
			return true
		if shop_open and key == KEY_ESCAPE:
			shop_open = false
			return true
		if shop_open and key == KEY_R:
			_reset_forest()
			return true
	if not shop_open:
		return false
	var count := BattleUnlocks.TITLES.size()
	var slot := -1
	if event is InputEventKey and event.pressed and not event.echo:
		slot = int(event.physical_keycode) - KEY_1
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		for index in count:
			if BattleGrowthView.card_rect(get_viewport_rect().size, index, count).has_point(event.position):
				slot = index
				_wait_for_attack_release = true
				break
	if slot >= 0 and slot < count:
		unlocks.select(slot)
	return true

func _map_from_current() -> BattleStage:
	var map := BattleStage.new()
	map.battle = battle
	map.barriers = barriers
	map.spells = spells
	map.bullets = bullets
	map.standalone_allies = stage == BattleStage.Stage.MAP_B
	map.bind_souls(_souls)
	_bind_recruitment(map)
	return map

func _new_area() -> BattleStage:
	var map := BattleStage.new()
	map.barriers = BarrierSystem.new()
	map.spells = BattleSpells.new()
	map.bullets = BulletField.new()
	add_child(map.bullets)
	map.battle = BattalionBattle.new()
	map.bind_souls(_souls)
	_bind_recruitment(map)
	return map

func _new_map(index: BattleStage.Stage, standalone_allies := false, opening_allies := true) -> BattleStage:
	var map := _new_area()
	map.standalone_allies = standalone_allies
	var opening := index == BattleStage.Stage.MAP_A
	if _gate_campaign and not opening:
		var bounds := Rect2(0, 0, 1920, 1120)
		map.battle.setup_gate_room(bounds, map.barriers, map.spells)
		map.boss = FieldBoss.new(Vector2(1490, 560), 2.0)
		return map
	map.battle.setup(false, map.barriers, map.spells, not opening, opening_allies if opening else standalone_allies, opening)
	map.battle.pursuit_enabled = true
	return map

func _can_switch_map(index: BattleStage.Stage) -> bool:
	if _village_active:
		return false
	var map := _active_map()
	return not stress and _playing() and int(index) == int(stage) + 1 and map != null and map.cleared

func _enter_village_entrance() -> void:
	if not forest_start or not forest.recruited:
		return
	_enter_campaign_stage(forest.area,CampaignRoute.next(DevelopmentMapMenu.Location.FOREST_PATH))

# The only ordinary destination factory. Direct low-level activation is
# retained for authored diagnostic fixtures and boss retry state transfer.
func _enter_campaign_stage(source: BattleStage,location: int,extra_roster: Array[BattalionBattle.SurvivorSquad]=[]) -> void:
	var destination:=CampaignRoute.create(location)
	if destination==null:
		push_error("Invalid campaign stage: "+str(location))
		return
	_activate_village_from(source,destination,CampaignRoute.entry(location),extra_roster)
	run_items.advance_chapter(CampaignRoute.chapter_at(location))
	_prefetch_next_stage(location)

func _activate_village_from(source: BattleStage, destination: VillageA, entry: Vector2,extra_roster: Array[BattalionBattle.SurvivorSquad]=[]) -> void:
	if battle == source.battle:
		_store_current_battle(source)
	destination.setup(_new_area())
	if destination is LORD_DUEL:
		entry = destination.entry_point
	_move_village_army(source, destination.area, entry - Vector2(60, 0),extra_roster)
	var gate := destination as LordGate
	if gate != null:
		gate.stage_legion()

	var previous := village
	village = destination
	forest_start = false
	_village_active = true
	_activate_area(village.area, entry, Vector2.UP if destination is LORD_DUEL else Vector2.RIGHT)
	if destination.area.native_combat_mode==BattleStage.NativeCombatMode.PROTOTYPE:
		battle.finish_battle(Vector2.RIGHT)
	if previous != null:
		previous.area.bullets.queue_free()
	# Ordinary route is forward-only. The roster and shared soul economy
	# already belong to the destination; no dormant forest scene is needed.
	if forest != null and source == forest.area:
		source.bullets.queue_free()
		forest = null

func _move_village_army(source: BattleStage, target: BattleStage, entry: Vector2,extra_roster: Array[BattalionBattle.SurvivorSquad]=[]) -> void:
	var roster := source.battle.send_survivors(entry)
	roster.append_array(extra_roster)
	for i in roster.size():
		roster[i].entry = target.battle._within_field(entry + Vector2(0, (i % 5 - 2) * 45))
	target.battle.resurrection_sealed = false
	target.battle.deploy_survivors(roster, PackedInt32Array([0,0,0,0,0]))
	target.received_survivors = true
	target.deployed_roster = roster
	target.deployment_ranks = PackedInt32Array([0,0,0,0,0]).duplicate()

# Campaign route policy shared by the forward dispatcher and exchange portal.
# Future boss predecessors extend this predicate instead of spawning a shop
# on an arbitrary number of clears.
func _campaign_location() -> int:
	return DevelopmentMapMenu.Location.FOREST_PATH if forest_start else CampaignRoute.identify(village)

func _next_village_is_boss() -> bool:
	return _village_active and CampaignRoute.next(_campaign_location())==DevelopmentMapMenu.Location.LORD_DUEL

func _leave_village() -> void:
	if not _village_active or not village.ready_to_leave():
		return
	var location:=_campaign_location()
	if location==DevelopmentMapMenu.Location.LORD_GATE and not (village as LordGate).can_enter_interior(bodies[0]):
		return
	var destination:=CampaignRoute.next(location)
	if destination>=0:
		_enter_campaign_stage(village.area,destination)

func _exit_clear_age() -> float:
	var map:=_entry_map()
	if map==null or not map.cleared:return -1.0
	return maxf(0.0,barriers.clock-map.cleared_at)

func _stage_exit_regions(include_locked:=false) -> Array[Rect2]:
	var zones:=_stage_exit_candidates(include_locked)
	for i in zones.size():
		zones[i]=ExitZone.compact_region(zones[i])
	return zones

func _stage_exit_candidates(include_locked:=false) -> Array[Rect2]:
	var zones: Array[Rect2] = []
	if battle == null or stress or not _playing() or tactics != null or encounter != null:
		return zones
	if not include_locked and _exit_clear_age()<ExitZone.OPEN_TIME:return zones
	var field := battle.field
	if forest_start:
		if include_locked or (forest.recruited and battle.clock >= forest.area.cleared_at + SkeletonInfantry.RISE_TIME):
			# The forest's lower-right terrain narrows the walkable exit.
			zones.append(Rect2(1090, 465, 130, 125))
		return zones
	if _village_active:
		if CampaignRoute.next(_campaign_location())<0 or (not include_locked and not village.ready_to_leave()):
			return zones
		if village is LordGate:
			var gate := village as LordGate
			if gate.hall:
				zones.append(Rect2(1490,290,110,500).intersection(field))
			elif gate.inside:
				zones.append(Rect2(gate.exit_point-Vector2(65,65),Vector2(130,130)).intersection(field))
			elif gate.door_hinges.size() == 2:
				var x := gate.door_hinges[1].x + CombatTarget.DEFAULT_HIT_RADIUS + 1.0
				zones.append(Rect2(x,gate.door_hinges[0].y+18.0,field.end.x-x,gate.door_hinges[1].y-gate.door_hinges[0].y-36.0))
		else:
			zones.append(Rect2(village.exit_point-Vector2(65,90),Vector2(130,180)).intersection(field))
		return zones
	if stage!=BattleStage.Stage.MAP_A or (not include_locked and not _can_switch_map(BattleStage.Stage.MAP_B)):
		return zones
	zones.append(ExitZone.east(field,BattleStage.link_center(stage,field).y,270.0,180.0))
	return zones

func _advance_stage_exit(delta: float) -> bool:
	if not _can_use_abilities() or (_development_maps != null and _development_maps.visible):
		_exit_zone.reset()
		return false
	var zones:=_stage_exit_regions()
	var portal:=_exchange_portal_available()
	var index:=_exit_zone.advance(delta,bodies[0],zones,EXCHANGE_PORTAL_CENTER if portal else Vector2.INF,EXCHANGE_PORTAL_RADIUS if portal else 0.0)
	if index < 0:
		return false
	if _exit_progression_pending():
		_open_run_exchange()
		return false
	if portal and index==zones.size():
		return _try_enter_exchange_room()
	if (forest_start or _village_active) and DisplayServer.get_name() != "headless":
		# Stay in the existing exit region until the next stage is warm.
		# No simulation time/state is changed before the ordinary transition.
		var paths := CampaignRoute.entry_resource_paths(CampaignRoute.next(_campaign_location()))
		_stage_resources.prepare(paths)
		if not _stage_resources.ready():
			return false
	if forest_start:
		_enter_village_entrance()
	elif _village_active:
		var previous := village
		_leave_village()
		return village != previous
	else:
		_switch_map(BattleStage.Stage.MAP_B)
	return true

# Use actual route data, never the translated destination name.
func _forward_destination(_index:int)->ExitZone.Destination:
	if _next_village_is_boss() or (_gate_campaign and not _village_active and not forest_start and stage==BattleStage.Stage.MAP_A):
		return ExitZone.Destination.BOSS
	return ExitZone.Destination.BATTLE

func _draw_stage_exit_zones(canvas: CanvasItem = null) -> void:
	if canvas == null:
		canvas = self
	var zones:=_stage_exit_regions(true)
	var unlocked:=_stage_exit_regions()
	var age:=_exit_clear_age()
	var ready:=not unlocked.is_empty()
	var state:=ExitZone.phase(ready,age)
	var openness:=ExitZone.opening_fraction(age,ready)
	var portal_view:=_view_bounds()
	for i in zones.size():
		var label := "다음 스테이지"
		if forest_start:
			label = "마을 입구"
		elif _village_active:
			label = village.exit_label
		elif _gate_campaign:
			label = "보스방 이동"
		var progress := clampf(_exit_zone.elapsed/ExitZone.DWELL,0.0,1.0) if _exit_zone.active_index == i else 0.0
		var destination:=_forward_destination(i)
		var boss_exit:bool=destination==ExitZone.Destination.BOSS
		_exit_zone.draw_forward(canvas,_font,zones[i],label,barriers.clock,progress,boss_exit,bodies[0],1.0,state,openness,portal_view,destination)
	if _exchange_portal_present():
		var available:=_exchange_portal_available()
		var progress:=clampf(_exit_zone.elapsed/ExitZone.DWELL,0.0,1.0) if available and _exit_zone.active_index==zones.size() else 0.0
		_exit_zone.draw_portal(canvas,_font,EXCHANGE_PORTAL_CENTER,EXCHANGE_PORTAL_RADIUS,barriers.clock,progress,1.0,bodies[0],ExitZone.phase(available,age),ExitZone.opening_fraction(age,available),portal_view)


func _store_current_battle(map: BattleStage) -> void:
	if not _combat_active():
		bullets.clear()
	battle.invalidate_player_aim()
	battle.release_player()
	battle.wards.leave_player(battle)
	battle.clerics.release_patient(battle, spells.golem_target)
	map.boss = field_boss
	map.counter_point = field_counter_point
	map.counter_until = field_counter_until
	map.next_counter = field_next_counter

func _switch_map(index: BattleStage.Stage) -> void:
	if not _can_switch_map(index):
		return
	var from := _active_map()
	_store_current_battle(from)
	if maps[index] == null:
		maps[index] = _new_map(index)
	elif not maps[index].cleared:
		var stale := maps[index]
		maps[index] = _fresh_attempt(index, stale)
		stale.bullets.queue_free()
		if stale.received_survivors:
			_practice = true
	var direction := BattleStage.exit_direction(stage)
	if index == BattleStage.Stage.MAP_B:
		_transfer_survivors(from, maps[index], direction)
	var lane_offset := (bodies[0] - from.battle.field.get_center()).dot(BattleStage.lane_axis(direction))
	stage = index
	_activate_area(maps[index], BattleStage.arrival(direction, maps[index].battle.field, lane_offset), direction)

func _transfer_survivors(source: BattleStage, destination: BattleStage, direction: Vector2) -> void:
	if not source.cleared or not _army_transfer_available(destination):
		return
	destination.received_survivors = true
	var entry := BattleStage.arrival(direction, destination.battle.field, 0.0)
	destination.deployed_roster = source.battle.send_survivors(entry, Vector2.INF, direction)
	_deploy_campaign_army(destination)

func _army_transfer_available(destination: BattleStage) -> bool:
	return destination == null or not (destination.cleared or destination.standalone_allies or destination.received_survivors)

func _deploy_campaign_army(destination: BattleStage) -> void:
	destination.deployment_ranks = PackedInt32Array([0,0,0,0,0]).duplicate()
	destination.battle.deploy_survivors(destination.deployed_roster, destination.deployment_ranks)

func _invalidate_stage_render_cache() -> void:
	_world_control_hint_packet.clear_packet()
	_village_depth.clear_stage()
	_village_depth.clear_prop_atlas()
	_clear_native_world_packets()
	_retained_ground_map = null
	_clear_peaceful_ground_details()
	_retained_ground.hide()
	_retained_ground.queue_redraw()
	_hud_last_map=null
	_campaign_snapshot_battle=null
	_campaign_snapshot_units.clear()
	_campaign_snapshot_aims.clear()
	_campaign_snapshot_poses.clear()
	_campaign_snapshot_tick=-1

# Common ordinary campaign policy: configure before stage() creates reserves.
# The historical flag is only for old whole-route evidence; boss keeps its
# specialized introduction and deployment.
func _configure_native_entry_release(map: BattleStage) -> void:
	if map.entry_initialized:return
	var ordinary:=_engine6_selected and (forest_start or (_village_active and village!=null and not village is LORD_DUEL)) and map.boss==null
	var historical: bool="--historical-hall-march" in OS.get_cmdline_user_args()
	map.deployment.use_reference_timing=historical
	map.deployment.use_live_portal_release=ordinary and not historical
	map.deployment.use_portal_march=ordinary and historical and village is LordGate and village.hall

# Every new combat stage and retry uses this single player-only reset.
# Keep the loadout, run items, max HP, roster and economy outside this routine.
func _reset_player_combat_state() -> void:
	player_hp = player_target.max_hp
	player_target.clear_transient_status()
	barriers.mana[0] = BarrierSystem.MAX_MANA
	barriers.ready_at[0] = 0.0
	spells.ready.fill(0.0)
	spells.lightning_cooldown_used = BattleSpells.COOLDOWNS[1]
	dash = FlightDash.new()
	player_shield.reset()
	player_support.reset()
	fire_at = 0.0
	focus_ready_at = 0
	focus_paid = false
	support_ready_at.fill(0.0)
	support_cast_at.fill(-10.0)
	support_centers.fill(Vector2.ZERO)
	_player_hit_immune_until = -INF
	_ignored_player_hit = false
	_blocked_player_hit = false
	_player_damaged_targets.clear()
	_clear_inspection_input()
	_native_arcane_lock_id = 0
	_native_arcane_lock_radius = 0.0
	_arcane_lock_until = -INF
	_engine6_duel_raise_origin = Vector2.INF
	_health_feedback.reset()
	_health_feedback.advance(player_hp,player_target.max_hp,0.0)
	_battle_skill_bar.reset_feedback()
	_resource_last_hp = Vector2.INF
	_resource_last_mana = -1.0
	_resource_last_dash = -1.0
	_resource_effect_live = false
	_resource_redraw_at = 0
	_hud_redraw_at = 0

# Reset by default: new maps must not need a stage-specific reset call.
# The explicit carry mode is reserved for the historical workload fixture.
func _activate_area(map: BattleStage, inside_point: Vector2, facing := Vector2.ZERO, preserve_player_state := false) -> void:
	_cancel_restart_hold()
	_clear_dev_z_aim()
	_release_campaign_defeat()
	_reset_hud_occlusion()
	_practice_power_notice_until = -INF
	_finish_live_profile("transition")
	_stop_engine6()
	_engine6_failed=false
	_engine6_last_stats.clear()
	_invalidate_stage_render_cache()
	_portal_cache.clear()
	_exit_zone.reset()
	map.background_obstacles.reset_reveal()
	_stop_work_audio()
	_forest_scenery.visible = forest_start
	_ground_response.reset(forest_start, village if _village_active else null)
	_cancel_focus()
	lightning_aiming = false
	pending_path.clear()
	if preserve_player_state:
		# Historical profiling only: each battlefield has its own frozen clock.
		var shift := map.barriers.clock - barriers.clock
		map.barriers.mana[0] = barriers.mana[0]
		map.barriers.ready_at[0] = barriers.ready_at[0] + shift
		var ready := spells.ready.duplicate()
		for slot in range(1, ready.size()):
			ready[slot] += shift
		map.spells.ready = ready
		map.spells.lightning_cooldown_used = spells.lightning_cooldown_used
		fire_at += shift
		dash.ready_at += shift
		_player_hit_immune_until += shift
		player_support.shield_until += shift
		player_support.absorb_flash_until += shift
		player_support.heal_until += shift
		player_support.power_until += shift
		for slot in support_ready_at.size():
			support_ready_at[slot] += shift
	dash.cancel()
	support_cast_at.fill(-10.0)
	circles.clear()
	arcane_fx.clear()
	_arcane_lock_target = null
	_arcane_charge_aim = Vector2.INF
	weapons.volley.cancel_pending()
	weapons.volley.next_fire_at = 0.0
	weapons.clear_effect()
	counter_feedback.stop()
	_inspected_target = null
	bullets.hide()
	if battle!=null:
		battle.director.clear()
		battle.director_melee.clear()
	battle = map.battle
	_configure_campaign_paths()






	map.bind_souls(_souls)
	barriers = map.barriers


	spells = map.spells
	spells.resurrection_fx.set_render_pool(_resurrection_render_pool)
	if not preserve_player_state:
		_reset_player_combat_state()

	bullets = map.bullets
	bullets.show()
	field_boss = map.boss
	field_counter_point = map.counter_point
	field_counter_until = map.counter_until
	field_next_counter = map.next_counter
	bodies[0] = inside_point
	if not stress:
		_configure_native_entry_release(map)
		map.prepare_entry(inside_point)
	_capture_stage_retry(map,inside_point)
	# Prepare the shared resident render cache at stage entry, never in an
	# active frame. No rendering resources are needed on headless runs.
	if _engine6_selected and _village_active and village!=null and _engine6_civilian_map() and not village.civilians.is_empty() and DisplayServer.get_name()!="headless":
		_village_depth.prepare_resident_atlas(village)
		# The shared atlas is profitable on Village A; the entrance
		# has fewer props and the rendered trial did not improve FPS.
		if _village_depth.reuse_prop_atlas and not village is VillageEntrance:
			_village_depth.prepare_prop_atlas(village)
	else:
		_village_depth.release_resident_atlas()
	old_player = inside_point
	player_target.position = inside_point
	player_velocity = Vector2.ZERO
	combat_fx.reset(inside_point)
	player_pose.settle(facing)
	damage_numbers.clear()
	battle.collect_bodies(inside_point, field_boss, map.player_projectile_radius())
	_blink_camera_elapsed = BLINK_CAMERA_TIME
	_blink_camera_offset = Vector2.ZERO
	_set_camera_limits(battle.field)
	_reset_camera_view(inside_point)
	camera.force_update_scroll()
	_wait_for_attack_release = _raw_attack_held()

func _fresh_attempt(index: BattleStage.Stage, previous: BattleStage) -> BattleStage:
	var replacement := _new_map(index, previous.standalone_allies, not previous.received_survivors)
	replacement.soul_ledger = previous.soul_ledger
	replacement.recruitment_seed = previous.recruitment_seed
	replacement.recruitment_history = previous.recruitment_history
	_recruitment_stage_index -= 1
	replacement.received_survivors = previous.received_survivors
	replacement.deployed_roster = previous.deployed_roster
	replacement.deployment_ranks = previous.deployment_ranks
	replacement.battle.deploy_survivors(replacement.deployed_roster, replacement.deployment_ranks)
	return replacement

# Capture only on first entry, after all transfer resources were granted.
func _capture_stage_retry(map: BattleStage, entry: Vector2) -> void:
	if _souls==null or map.retry_entry.is_finite():return
	map.retry_entry=entry
	map.retry_souls=Vector3i(_souls.balance,_souls.earned,_souls.spent)
	map.retry_soul_ledger=map.soul_ledger.copy()
	map.retry_rng_state=rng.state
	_retry_notice_until=-INF

# Keep the final battlefield snapshot visible and the input loop alive.
# Only explicit R starts a new attempt.
func _freeze_campaign_defeat() -> bool:
	if player_hp>0.0 or not _can_retry_campaign_stage():return false
	if not _campaign_defeat_frozen:
		_cancel_restart_hold()
		_campaign_defeat_frozen=true
		dash.clear_buffer()
		_cancel_focus()
		weapons.volley.cancel_pending()
		pending_path.clear()
		_engine6_duel_raise_requested=false
		_exit_zone.reset()
		_finish_live_profile("defeat")
		CombatEffects.pause_clock()
		hud.queue_redraw()
		skill_hud.queue_redraw()
	return true

func _release_campaign_defeat() -> void:
	if _campaign_defeat_frozen:
		_campaign_defeat_frozen=false
		CombatEffects.resume_clock()

func _can_retry_campaign_stage() -> bool:
	if not _run_progression_active():return false
	var map:=_entry_map()
	return map!=null and not map.cleared and map.retry_entry.is_finite()

# Use the canonical map factories, not the current defeated roster or the
# synthetic Practice roster. Reconstruct all encounter-owned state.
func _retry_campaign_stage(prepare:=true) -> bool:
	if not _can_retry_campaign_stage():return false
	if _reaper_presentation.arrival_remaining>0.0:
		_reaper_presentation.clear()
		_set_arrival_hud(1.0)
	var previous:=_entry_map()
	var location:=_campaign_location()
	var entry:=previous.retry_entry
	var replacement: BattleStage
	if forest_start:
		var fresh:=FOREST.new()
		replacement=_new_area()
		replacement.battle.setup_prologue(FOREST.FIELD,replacement.barriers,replacement.spells)
		fresh.deploy_travelers(replacement.battle)
		fresh.setup_obstacles(replacement)
		forest=fresh
		_chopping_tree.rotation=0.0
		_forest_prop_alpha.clear()
	else:
		var destination:=CampaignRoute.create(location)
		if destination==null:return false
		destination.setup(_new_area())
		replacement=destination.area
		var gate:=destination as LordGate
		if gate!=null:gate.stage_legion()
		village=destination
	replacement.recruitment_seed=previous.recruitment_seed
	replacement.recruitment_history=previous.recruitment_history
	replacement.recruitment_guaranteed=previous.recruitment_guaranteed
	# _new_area reserves a stage seed; a retry is not a new ordinal.
	_recruitment_stage_index-=1
	replacement.received_survivors=previous.received_survivors
	replacement.deployed_roster=previous.deployed_roster
	replacement.deployment_ranks=previous.deployment_ranks
	replacement.battle.deploy_survivors(replacement.deployed_roster,replacement.deployment_ranks)
	replacement.retry_entry=entry
	replacement.retry_souls=previous.retry_souls
	replacement.retry_soul_ledger=previous.retry_soul_ledger
	replacement.soul_ledger=previous.retry_soul_ledger.copy()
	replacement.retry_rng_state=previous.retry_rng_state
	# Roll back attempt rewards, including the claim slots. A previously
	# rewarded boss replay keeps the claims that existed at its entry.
	_souls.balance=previous.retry_souls.x
	_souls.earned=previous.retry_souls.y
	_souls.spent=previous.retry_souls.z
	_soul_display_balance=_souls.balance
	_soul_flash_at=-INF
	rng.state=previous.retry_rng_state
	weapons.seed_chain(43120+CampaignRoute.ordinal(location))
	# Shared stage-entry reset; retry-specific economy rollback stays above.
	_activate_area(replacement,entry,Vector2.UP if location==DevelopmentMapMenu.Location.LORD_DUEL else Vector2.RIGHT)
	_retry_notice_until=barriers.clock+2.0 if prepare else -INF
	# All interactive retries return to the common preparation state.
	if not prepare:_begin_entry_combat()
	previous.bullets.queue_free()
	return true

func _restart_lord_duel() -> void:
	if _retry_campaign_stage():return
	var previous := village.area
	var duel := CampaignRoute.create(DevelopmentMapMenu.Location.LORD_DUEL) as LORD_DUEL
	duel.setup(_new_area())
	duel.area.soul_ledger = previous.soul_ledger
	duel.area.recruitment_seed = previous.recruitment_seed
	duel.area.recruitment_history = previous.recruitment_history
	_recruitment_stage_index -= 1
	duel.area.received_survivors = true
	duel.area.deployed_roster = previous.deployed_roster
	duel.area.deployment_ranks = previous.deployment_ranks
	duel.area.battle.deploy_survivors(duel.area.deployed_roster, duel.area.deployment_ranks)
	village = duel
	_practice = true
	_activate_area(duel.area, duel.entry_point, Vector2.UP)
	previous.bullets.queue_free()

func _restart_current_map() -> void:
	if not _can_restart_current_map():
		return
	var old_bullets := bullets
	var replacement := _fresh_attempt(stage, maps[stage])
	maps[stage] = replacement
	_practice = true
	rng.seed = 43120 + stage
	weapons.seed_chain(43120 + stage)
	var gate_arrival := _gate_campaign and stage == BattleStage.Stage.MAP_B
	var entry: Vector2 = BattleStage.arrival(Vector2.RIGHT, replacement.battle.field, 0.0) if gate_arrival else BattleStage.STARTS[stage]
	_activate_area(replacement, entry, Vector2.RIGHT if gate_arrival else Vector2.ZERO)
	old_bullets.queue_free()

func _clear_current_map() -> void:
	var map := _active_map()
	if map.cleared or player_hp <= 0.0:
		return
	map.cleared = true
	map.cleared_at = barriers.clock
	if battle.allied_deployed > 0:
		map.survival_gold = floori(BattleStage.MAX_SURVIVAL_GOLD * float(battle.counts.x) / battle.allied_deployed)
	if field_boss != null and field_boss.hp <= 0.0:
		map.award_soul_boss()
	_finish_cleared_battle(map, BattleStage.exit_direction(stage))
	if _run_won():
		_reward_battle()

# Native handoff is complete before this peaceful settlement. The same
# one-shot reward/recruit path as the Hall owns all defeated records.
func _auto_civilian_victory() -> void:
	var map := _entry_map()
	if not _engine6_civilian_map() or map == null or map.cleared or not map.combat_started or player_hp <= 0.0 or battle.counts.y != 0 or map.deployment.pending() != 0 or battle.resurrection_queue.running() or is_instance_valid(_engine6):
		return
	map.cleared=true
	map.cleared_at=barriers.clock
	_finish_cleared_battle(map,Vector2.RIGHT)
	if forest_start:
		forest.recruited=true
	else:
		village.raised=true
		village.cleared_at=battle.clock
		battle._prologue=true

func _restore_victory_legion(map: BattleStage, direction: Vector2, gather_columns := 0) -> void:
	battle.finish_battle(direction, gather_columns)
	var occupied := _spell_occupants()
	var player := bodies[0]
	occupied.append(Vector3(player.x, player.y, BODY_RADIUS))
	map.victory_revived = battle.revive_victory_losses(occupied)
	battle.heal_victory_survivors()

func _finish_cleared_battle(map: BattleStage, direction: Vector2, gather_columns := 0) -> void:
	_restore_victory_legion(map, direction, gather_columns)
	map.recruitment_override_percent = _recruitment_override_percent
	map.recruit_fallen_enemies(bodies[0])
	_cancel_focus()
	pending_path.clear()
	bullets.clear()
	weapons.volley.cancel_pending()
	weapons.clear_effect()
	field_counter_until = 0.0

func _run_xp() -> float:
	var total := 0.0
	if village != null:
		total += village.area.battle.xp
	for map in maps:
		if map != null:
			total += map.battle.xp
	return total

func _reward_battle() -> void:
	if _battle_rewarded or _practice or _run_progression_active():
		return
	_battle_rewarded = true
	var reward := floori(_run_xp() / 4.0) + (20 if _run_won() else 0)
	for map in maps:
		if map != null:
			reward += map.survival_gold
	unlocks.gold += reward
	if reward > 0 and not unlocks.save_profile():
		# Keep this session's reward available so a later purchase can retry saving it.
		push_warning("Battle gold could not be saved.")

func _set_camera_limits(_field: Rect2) -> void:
	# Explicit center clamping owns the bounds. Native limits must not shift
	# a centered view when the viewport is wider or taller than the map.
	camera.limit_left = -10000000
	camera.limit_top = -10000000
	camera.limit_right = 10000000
	camera.limit_bottom = 10000000

# The allowed camera-center interval shrinks by half the visible world size.
# Center axes which are smaller than the viewport instead of inverting clamp limits.
static func bounded_camera_center(target: Vector2, field: Rect2, viewport_size: Vector2, zoom: Vector2) -> Vector2:
	var half := viewport_size / zoom / 2.0
	var middle := field.get_center()
	return Vector2(
		middle.x if field.size.x <= half.x * 2.0 else clampf(target.x, field.position.x + half.x, field.end.x - half.x),
		middle.y if field.size.y <= half.y * 2.0 else clampf(target.y, field.position.y + half.y, field.end.y - half.y)
	)

func _bounded_camera_center(target: Vector2) -> Vector2:
	return bounded_camera_center(target, _wall_bounds(), get_viewport_rect().size, camera.zoom)

func _wall_bounds() -> Rect2:
	return TacticalTrial.FIELD if tactics != null else (battle.field if battle != null else ARENA)

var _perf_render_fraction_override := -1.0

func _render_fraction() -> float:
	if _perf_render_fraction_override>=0.0:
		return _perf_render_fraction_override
	return 1.0 if _campaign_defeat_frozen or shop_open or get_tree().paused else Engine.get_physics_interpolation_fraction()

# The old compact flag now selects the initial framing only. All campaign
# maps share the same wheel and bounded player-follow path.
func _compact_map_camera() -> bool:
	return (_profile_fixture or forest_start or (_village_active and village.compact_camera))

static func minimum_camera_zoom(field: Rect2, viewport_size: Vector2) -> float:
	# Cover, not contain: both viewport axes must fit inside the map.
	return maxf(viewport_size.x/maxf(field.size.x,1.0),viewport_size.y/maxf(field.size.y,1.0))

func _minimum_camera_zoom() -> float:
	return maxf(0.0001,minimum_camera_zoom(_wall_bounds(),get_viewport_rect().size))

func _default_camera_zoom() -> float:
	var minimum:=_minimum_camera_zoom()
	return minimum if _compact_map_camera() else maxf(1.0,minimum)

func _reset_camera_view(target: Vector2) -> void:
	if _profile_fixture:
		_fit_forest_camera()
		return
	_zoom_default=_default_camera_zoom()
	_zoom_target=_zoom_default
	_zoom_origin=_zoom_default
	_zoom_elapsed=CAMERA_ZOOM_TIME
	camera.zoom=Vector2.ONE*_zoom_default
	camera.position=_bounded_camera_center(target)

# Diagnostic full-field framing only, preserving existing profile behavior.
func _fit_forest_camera() -> void:
	var size := get_viewport_rect().size
	var bounds := battle.field
	var fit := minf(size.x / bounds.size.x, size.y / bounds.size.y)
	camera.zoom = Vector2.ONE * fit
	camera.position = bounds.get_center()
	_zoom_default=fit
	_zoom_target=fit
	_zoom_origin=fit
	_zoom_elapsed=CAMERA_ZOOM_TIME

func _resize_forest_camera() -> void:
	if battle == null:
		return
	if _profile_fixture:
		_fit_forest_camera()
	else:
		# Preserve the requested relative magnification, but apply the
		# new safe bounds immediately (including during a wheel tween).
		var ratio:=_zoom_target/maxf(_zoom_default,0.0001)
		_zoom_default=_default_camera_zoom()
		_zoom_target=clampf(_zoom_default*ratio,_minimum_camera_zoom(),_zoom_default*CAMERA_ZOOM_MAX)
		_zoom_origin=_zoom_target
		_zoom_elapsed=CAMERA_ZOOM_TIME
		camera.zoom=Vector2.ONE*_zoom_target
		camera.position=_bounded_camera_center(camera.position)
	camera.force_update_scroll()

func _camera_zoom_input(event: InputEvent) -> bool:
	if _profile_fixture or battle==null or stress:
		return false
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_HOME:
		_set_camera_zoom(_zoom_default)
		return true
	if not event is InputEventMouseButton or not event.pressed:
		return false
	if event.button_index != MOUSE_BUTTON_WHEEL_UP and event.button_index != MOUSE_BUTTON_WHEEL_DOWN:
		return false
	if _over_battle_hud(event.position):
		return false
	var step := CAMERA_ZOOM_STEP if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / CAMERA_ZOOM_STEP
	var amount: float = event.factor if event.factor > 0.0 else 1.0
	_set_camera_zoom(_zoom_target * pow(step, amount))
	return true

func _set_camera_zoom(value: float) -> void:
	var target := clampf(value, _minimum_camera_zoom(), _zoom_default * CAMERA_ZOOM_MAX)
	if is_equal_approx(target, _zoom_target):
		return
	_zoom_origin = camera.zoom.x
	_zoom_target = target
	_zoom_elapsed = 0.0

func _advance_camera_zoom(delta: float) -> void:
	if upgrade_menu.visible or shop_open or _zoom_elapsed >= CAMERA_ZOOM_TIME:
		return
	_zoom_elapsed = minf(_zoom_elapsed + delta, CAMERA_ZOOM_TIME)
	var blend := ease(_zoom_elapsed / CAMERA_ZOOM_TIME, 0.5)
	camera.zoom = Vector2.ONE * maxf(_minimum_camera_zoom(),lerpf(_zoom_origin, _zoom_target, blend))

# Common retained HUD, independent of map and simulation engine.
# Only camera/cursor-dependent overlays follow the rendered frame.
var _perf_force_full_hud := false
var _hud_redraw_at := 0
var _perf_retain_static_skill_hud:=true
var _hud_static_skill_key:Array=[]
var _hud_skill_redraw_requests:=0
var _hud_skill_retained:=0
var _hud_last_hover := -2
var _hud_last_size := Vector2.ZERO
var _hud_last_weapon := -1
var _hud_last_available := false
var _hud_last_shield := false
var _hud_last_field := false
var _hud_last_inspection := false
var _hud_last_shop := false
var _hud_last_debug := false
var _hud_last_map: BattleStage
var _hud_last_motion := false
var _hud_last_margin := Rect2()
var _hud_metrics_at := 0
var _hud_fps := 0
var _hud_bullets := 0
var _hud_info_draws := 0
var _hud_motion_draws := 0

# Settings changes are infrequent; invalidate every retained HUD layer
# together so drawing, hover tests and world exclusion stay in sync.
func _refresh_combat_hud_scale() -> void:
	var next:=BattleSkillBar.scale_for_percent(int(GameSettings.values.get("hud_size",GameSettings.DEFAULT_HUD_SIZE)))
	if is_equal_approx(next,_combat_hud_scale):return
	_combat_hud_scale=next
	for layer in [_hud_backdrop,_resource_hud,_hud_icon_base,skill_hud]:
		layer.scale=Vector2.ONE*next
		layer.queue_redraw()
	_resource_last_size=Vector2.ZERO
	_hud_icon_size=Vector2.ZERO
	_hud_last_size=Vector2.ZERO
	_hud_last_hover=-2
	_hud_redraw_at=0
	hud.queue_redraw()
	_hud_motion.queue_redraw()

# Presentation only. Retained draw commands are untouched; top notices,
# inspection, precision marker and black arena margins are separate layers.
func _apply_hud_occlusion_alpha(alpha:float) -> void:
	_hud_occlusion_alpha=alpha
	for layer in [_hud_backdrop,_resource_hud,_hud_icon_base,skill_hud]:
		layer.modulate.a=alpha*_reaper_presentation.hud_alpha()

func _reset_hud_occlusion() -> void:
	_hud_occlusion_hold=0.0
	_hud_occlusion_world=Rect2()
	_hud_occlusion_local=false
	_apply_hud_occlusion_alpha(1.0)

func _hud_occlusion_step(overlap:bool,delta:float) -> void:
	# Presentation timing does not depend on the native battle clock.
	var target:=HUD_OCCLUDED_ALPHA if overlap else 1.0
	var elapsed:=maxf(0.0,delta)
	if overlap:
		_hud_occlusion_hold=HUD_RESTORE_DELAY
	elif _hud_occlusion_hold>0.0:
		var hold:=_hud_occlusion_hold
		_hud_occlusion_hold=maxf(0.0,hold-elapsed)
		if elapsed<=hold:
			target=HUD_OCCLUDED_ALPHA
		else:
			elapsed-=hold
	var duration:=HUD_FADE_IN if target<_hud_occlusion_alpha else HUD_FADE_OUT
	var alpha:=move_toward(_hud_occlusion_alpha,target,elapsed*(1.0-HUD_OCCLUDED_ALPHA)/duration)
	if not is_equal_approx(alpha,_hud_occlusion_alpha):
		_apply_hud_occlusion_alpha(alpha)

func _hud_unit_bounds(unit:BattalionBattle.Soldier,point:Vector2) -> Rect2:
	# Same local sprite footprints as the authored draw paths. These are
	# conservative rectangles, not pixel masks or combat hitboxes.
	var body:=TroopPose.DIRECTIONAL_RECT
	match unit.field_role:
		BattalionBattle.Role.TRAVELER:body=CivilianPose.WORK_BODY
		BattalionBattle.Role.SKELETON:
			body=SkeletonPose.BODY if unit.undead else Rect2(KnightPose.BODY.position*.73,KnightPose.BODY.size*.73)
		BattalionBattle.Role.WARRIOR:
			body=SkeletonPose.WARRIOR_BODY if unit.undead else Rect2(KnightPose.BODY.position*.73,KnightPose.BODY.size*.73)
		BattalionBattle.Role.KNIGHT:body=KnightPose.BODY
		BattalionBattle.Role.GIANT_SKELETON:body=Rect2(GiantSkeletonPose.BODY.position+Vector2(0,33),GiantSkeletonPose.BODY.size)
	return Rect2(point+body.position,body.size)

func _prepare_hud_occlusion(fraction:float) -> void:
	_hud_occlusion_world=Rect2()
	_hud_occlusion_local=false
	if _combat_skill_hud_visible() and not _war_test and not _courtyard_core_play:
		var screen:=BattleSkillBar.screen_rect(get_viewport_rect().size,_combat_hud_scale).grow(HUD_OCCLUSION_MARGIN)
		_hud_occlusion_world=get_canvas_transform().affine_inverse()*screen
		var player:=old_player.lerp(bodies[0],fraction)
		var scale:=PlayerPose.DISPLAY_SIZE/PlayerPose.CELL
		var player_body:=Rect2(player-PlayerPose.PIVOT*scale,Vector2.ONE*PlayerPose.DISPLAY_SIZE)
		_hud_occlusion_local=player_hp>0.0 and _hud_occlusion_world.intersects(player_body)
		if not _hud_occlusion_local and field_boss!=null and field_boss.hp>0.0 and (field_boss.active or (_entry_preparing() and field_boss is LORD_DUEL.LordMage)):
			var point:=field_boss.previous.lerp(field_boss.position,fraction)
			var boss_body:=Rect2(point-Vector2(78,136),Vector2(156,163)) if field_boss is LORD_DUEL.LordMage else Rect2(point+field_boss.attack_center()-field_boss.position-Vector2.ONE*field_boss.attack_radius(),Vector2.ONE*field_boss.attack_radius()*2.0)
			_hud_occlusion_local=_hud_occlusion_world.intersects(boss_body)
		# Preparation and post-victory have no native presentation owner.
		if not _hud_occlusion_local and not is_instance_valid(_engine6):
			for squad in battle.squads:
				for unit in squad.soldiers:
					if unit.hp<=0.0 or unit.deployment_pending or not unit.active:continue
					if _hud_occlusion_world.intersects(_hud_unit_bounds(unit,unit.previous.lerp(unit.position,fraction))):
						_hud_occlusion_local=true
						break
				if _hud_occlusion_local:break
	if is_instance_valid(_engine6):
		# Player/boss overlap already settles the question; skip native checks.
		_engine6.host.set_hud_occlusion_rect(Rect2() if _hud_occlusion_local else _hud_occlusion_world)

func _finish_hud_occlusion(delta:float) -> void:
	if not _hud_occlusion_world.has_area():
		if _hud_occlusion_alpha!=1.0 or _hud_occlusion_hold>0.0:_reset_hud_occlusion()
		return
	var overlap:=_hud_occlusion_local
	if not overlap and is_instance_valid(_engine6):
		overlap=_engine6.host.is_hud_occluded()
	_hud_occlusion_step(overlap,delta)

func _queue_combat_hud(delta: float) -> void:
	_update_resource_hud(delta)
	var now := Time.get_ticks_usec()
	var cursor := get_viewport().get_mouse_position()
	var size := get_viewport_rect().size
	var hover := BattleSkillBar.hovered_slot(size / _combat_hud_scale,cursor / _combat_hud_scale)
	var map := _entry_map()
	var available := _can_use_abilities()
	var changed := hover!=_hud_last_hover or size!=_hud_last_size or weapons.selected!=_hud_last_weapon or available!=_hud_last_available or player_shield.active!=_hud_last_shield or lightning_field_enabled!=_hud_last_field or map!=_hud_last_map or _inspection_visible!=_hud_last_inspection or shop_open!=_hud_last_shop or show_battle_debug!=_hud_last_debug
	if _perf_force_full_hud or now>=_hud_redraw_at or changed:
		counter_feedback.vitality_warning(player_hp,player_target.max_hp,battle!=null and _combat_active() and not get_tree().paused)
		_hud_redraw_at=now+16667
		_hud_last_hover=hover
		_hud_last_size=size
		_hud_last_weapon=weapons.selected
		_hud_last_available=available
		_hud_last_shield=player_shield.active
		_hud_last_field=lightning_field_enabled
		_hud_last_map=map
		_hud_last_inspection=_inspection_visible
		_hud_last_shop=shop_open
		_hud_last_debug=show_battle_debug
		_update_hud_icons(size,available)
		hud.queue_redraw()
		var static_key:Array=[]
		if _perf_retain_static_skill_hud and not _perf_force_full_hud and not _perf_legacy_hud and _hud_icon_base.visible and _combat_skill_hud_visible():
			static_key=_battle_skill_bar.static_overlay_key(size,hover,weapons,spells,barriers,player_shield,available,lightning_field_enabled,_resurrection_available())
		if changed or static_key.is_empty() or static_key!=_hud_static_skill_key:
			_hud_skill_redraw_requests+=1
			skill_hud.queue_redraw()
		else:
			_hud_skill_retained+=1
		_hud_static_skill_key=static_key
	# Metrics do not require display-rate sampling.
	if now>=_hud_metrics_at:
		_hud_metrics_at=now+250000
		_hud_fps=Engine.get_frames_per_second()
		_hud_bullets=_engine6.bullet_count if is_instance_valid(_engine6) and not _engine6_duel_map() else (bullets.count if bullets!=null else 0)
	var motion:=_show_player_hit_marker()
	var retained_hit:=motion and _perf_retain_hit_marker
	_hud_hit_marker.visible=retained_hit
	if retained_hit:
		var point:=get_global_transform_with_canvas()*old_player.lerp(bodies[0],_render_fraction())
		var key: Array=[_player_projectile_radius()*get_canvas_transform().get_scale().x,_precision_flight()]
		_hud_hit_marker.position=point
		if key!=_hud_hit_key:
			_hud_hit_key=key
			_hud_hit_marker.queue_redraw()
	else:
		_hud_hit_key.clear()
	var commands_live:=motion and (not retained_hit or (not forest_start and not _village_active) or _inspected_target!=null or (show_battle_debug and not _inspection_native_row.is_empty()))
	if commands_live or _hud_motion_commands_live:
		_hud_motion.queue_redraw()
	_hud_motion_commands_live=commands_live
	_hud_last_motion=motion
	# Margins are opaque and must remain behind all HUD labels. Retain until
	# projected arena bounds or viewport changes (including camera zoom).
	var margin:=Rect2()
	if _village_active and village is LORD_DUEL and battle!=null:
		margin=(get_canvas_transform()*battle.field).intersection(get_viewport_rect())
	if margin!=_hud_last_margin or size!=_hud_margin_size:
		_hud_last_margin=margin
		_hud_margin_size=size
		_hud_margins.queue_redraw()

var _hud_margin_size:=Vector2.ZERO

var _perf_force_native_full_draw:=false
var _perf_native_body_batch_override:=-1

func _advance_reaper_story(delta: float) -> void:
	if not _reaper_opening.active or get_tree().paused:return
	var before:=_reaper_opening.elapsed
	var finished:=_reaper_opening.advance(delta)
	_reaper_presentation.story_step(before,_reaper_opening.elapsed)
	if finished:_finish_reaper_opening()
	hud.queue_redraw()

func _set_arrival_hud(alpha: float) -> void:
	hud.modulate.a=alpha
	_hud_motion.modulate.a=alpha
	_apply_hud_occlusion_alpha(_hud_occlusion_alpha)

func _begin_forest_arrival(from_corridor: bool) -> void:
	player_pose.settle(Vector2.RIGHT)
	_reaper_presentation.begin_arrival(from_corridor)
	_set_arrival_hud(0.0)
	_wait_for_attack_release=true

func _advance_reaper_arrival(delta: float) -> void:
	if get_tree().paused or _reaper_presentation.arrival_remaining<=0.0:return
	var prior:=_reaper_presentation.arrival_player_offset()
	var finished:=_reaper_presentation.advance_arrival(delta)
	_set_arrival_hud(_reaper_presentation.hud_alpha())
	var velocity:=(_reaper_presentation.arrival_player_offset()-prior)/maxf(delta,0.0001)
	player_pose.advance(delta,velocity,Vector2.ZERO,false,barriers.clock,Vector2.RIGHT,velocity.length_squared()>1.0,false)
	if finished:
		player_pose.settle(Vector2.RIGHT)
		_wait_for_attack_release=true

func _sync_world_control_hints()->void:
	if _reaper_corridor!=null:
		var view:=_view_bounds()
		_world_control_hint_packet.sync(_reaper_corridor.draw_hint,_font,view,_reaper_corridor.control_hint_mask(view),barriers.clock)
	elif _village_active and village is VillageEntrance:
		var view:=_view_bounds()
		_world_control_hint_packet.sync(village.draw_control_hints,_font,view,village.control_hint_mask(view),barriers.clock)
	elif _world_control_hint_packet.visible:
		_world_control_hint_packet.clear_packet()

func _process(delta: float) -> void:
	_stage_resources.poll()
	if _restart_key_latched or _restart_hold_started>=0:
		var held:=Input.is_physical_key_pressed(KEY_R)
		if not held:_restart_key_latched=false
		_advance_restart_hold(Time.get_ticks_usec(),held)
	if _reaper_presentation.arrival_remaining>0.0:_advance_reaper_arrival(delta)
	if _reaper_corridor!=null:
		_advance_reaper_story(delta)
		_advance_camera_zoom(delta)
		camera.position=_bounded_camera_center(old_player.lerp(bodies[0],_render_fraction()))
		camera.force_update_scroll()
		_sync_dynamic_world_commands()
		_sync_world_control_hints()
		_queue_combat_hud(delta)
		queue_redraw()
		return
	if _campaign_defeat_frozen:delta=0.0
	var profile_started := _combat_profile.stamp()
	_sync_retained_ground()
	var active_stage := _entry_map()
	if active_stage != null:
		active_stage.background_obstacles.advance(bodies[0], delta)
	if battle != null and not _profile_fixture:
		_advance_camera_zoom(delta)
		_blink_camera_elapsed = minf(_blink_camera_elapsed + delta, BLINK_CAMERA_TIME)
		var pan_weight := 1.0 - smoothstep(0.0, BLINK_CAMERA_TIME, _blink_camera_elapsed)
		var follow := _bounded_camera_center(old_player.lerp(bodies[0], _render_fraction()))
		camera.position = _bounded_camera_center(follow + _blink_camera_offset * pan_weight)
		camera.force_update_scroll()
	var now := CombatEffects.ticks_usec()
	if stroke != null:
		_sample_stroke(get_global_mouse_position())
	if focus_deadline > 0 and now >= focus_deadline:
		_end_slow_motion()
	if benchmark:
		if benchmark_start == 0:
			benchmark_start = now
		var elapsed := now - benchmark_start
		if elapsed >= benchmark_focus_at:
			_begin_focus(bodies[0] + Vector2(65, -65))
			benchmark_focus_at += 3000000
		elif stroke != null and focus_paid:
			_cancel_focus()
		if elapsed >= 2000000 and last_frame != 0:
			frame_times.append((now - last_frame) / 1000.0)
		if elapsed >= 12000000:
			_report_benchmark()
		last_frame = now
	_update_inspection(get_viewport().get_mouse_position(),_render_fraction(),get_window().has_focus())
	_prepare_hud_occlusion(_render_fraction())
	if is_instance_valid(_engine6):
		var native_render_started:=_combat_profile.stamp()
		var batch_bodies: bool=_engine6.records.size()>=1000 if _perf_native_body_batch_override<0 else _perf_native_body_batch_override==1
		var native_fraction:=_render_fraction()
		_engine6.host.set_target_ring_level(int(GameSettings.values.get("target_ring_level",GameSettings.DEFAULT_TARGET_RING_LEVEL)))
		_engine6.present(native_fraction,Rect2() if _perf_force_native_full_draw else _view_bounds(),batch_bodies,old_player.lerp(bodies[0],native_fraction),player_shield.radius if player_shield.is_protecting() else 0.0,2 if field_boss != null and field_boss.aiming else 4)
		_combat_profile.record("engine6_present",native_render_started)
	if is_instance_valid(_engine5_fixture):
		var core_render_started := _combat_profile.stamp()
		_engine5_fixture.call("present",_render_fraction())
		battle.clock = float(_engine5_fixture.get("current_clock"))
		battle.counts = _engine5_fixture.get("current_counts")
		if _campaign_profile and _campaign_profile_mode in ["engine5_player","engine5_tactical","director_courtyard"]:
			var core_player_hp := float(_engine5_fixture.get("current_player_hp"))
			if core_player_hp >= 0.0:
				player_hp = core_player_hp
		_combat_profile.record("engine5_core_present",core_render_started)
	if is_instance_valid(_engine2_layer):
		var frame_fraction := _render_fraction()
		_engine2_layer.prepare(frame_fraction,old_player.lerp(bodies[0],frame_fraction))
	_sync_village_depth(delta)
	_sync_native_world_packets()
	var common_ground_active:=_common_ground_draw_active()
	if not _perf_retain_world_commands or common_ground_active or _common_ground_was_active:
		_world_ground_packet.queue_redraw()
	_common_ground_was_active=common_ground_active
	_sync_dynamic_world_commands()
	_sync_world_control_hints()
	queue_redraw()
	var lord_started:=_combat_profile.stamp()
	_refresh_lord_visual(delta,true)
	_combat_profile.record("lord_visual_sync",lord_started)
	_finish_hud_occlusion(delta)
	_queue_combat_hud(delta)
	var damage_active:=not stress and damage_numbers.has_active(CombatEffects.now())
	if damage_active or _damage_draw_active:
		_damage_visual.queue_redraw()
	_damage_draw_active=damage_active
	_combat_profile.record("process_cpu",profile_started)
	if _war_test:
		var wall_now := Time.get_ticks_usec()
		_war_last_ms = (wall_now-_war_wall_usec)/1000.0 if _war_wall_usec > 0 else 0.0
		_war_wall_usec = wall_now
		if battle.clock > 2.0:
			_war_peak_ms = maxf(_war_peak_ms,_war_last_ms)
	if (_profile_fixture or _campaign_profile or _live_profile_active) and _combat_profile.enabled:
		_combat_profile.render_sample(get_viewport().get_viewport_rid())
	var measured_bullets: int = _engine6.bullet_count if is_instance_valid(_engine6) and not _engine6_duel_map() else (bullets.count if bullets != null else 0)
	if is_instance_valid(_engine5_fixture):
		measured_bullets = int(_engine5_fixture.get("current_bullets"))
	if _live_profile_active and _combat_profile.enabled:
		var done:=_combat_profile.frame(battle.counts.x+battle.counts.y,measured_bullets,battle.counts.x,battle.counts.y,battle.clock)
		if done or not _combat_active():
			_finish_live_profile("duration" if done else "combat_end")
	if _campaign_profile and _combat_profile.enabled:
		_campaign_gpu_instance_uploads += _troop_bodies.instance_uploads
		_campaign_gpu_instance_reuses += _troop_bodies.instance_reuses
		_combat_profile.visible_units = _campaign_visible
		_combat_profile.visible_alive = _campaign_visible_alive
		_combat_profile.visible_drawn = _campaign_drawn
		_combat_profile.ordered_body_sprites = _troop_bodies.submitted if use_ordered_troop_triangles else 0
		_combat_profile.ordered_body_batches = _troop_bodies.batches if use_ordered_troop_triangles else 0
		if _combat_profile.frame(battle.counts.x+battle.counts.y,measured_bullets,battle.counts.x,battle.counts.y,battle.clock):
			var core_ok := true
			if _campaign_profile_mode=="engine6":
				var stats: Dictionary=_engine6.statistics() if is_instance_valid(_engine6) else _engine6_last_stats
				_combat_profile.initial_metadata["engine6"]=stats
				core_ok=int(stats.get("completed",0))>0 and int(stats.get("legacy_ai_ticks",-1))==0
			if _campaign_profile_mode in LegacyProfileCatalog.ENGINE5_STAGE_MODES:
				var stats: Dictionary = _engine5_fixture.call("statistics")
				_combat_profile.initial_metadata["independent_core_counts"] = stats
				core_ok = int(stats.get("completed",0)) > 0
			_combat_profile.initial_metadata["campaign_shared_corridor_hits"] = battle.cover.shared_corridor_hits
			_combat_profile.initial_metadata["campaign_shared_query_hits"] = battle.individual.target_grid.shared_query_hits
			_combat_profile.initial_metadata["campaign_shared_query_misses"] = battle.individual.target_grid.shared_query_misses
			_combat_profile.initial_metadata["campaign_gpu_instance_uploads"] = _campaign_gpu_instance_uploads
			_combat_profile.initial_metadata["campaign_gpu_instance_reuses"] = _campaign_gpu_instance_reuses
			_combat_profile.initial_metadata["campaign_director_updates"] = battle.director.updates
			_combat_profile.initial_metadata["campaign_director_commands"] = battle.director.commands
			_combat_profile.initial_metadata["director_execution_stats"]=_director_execution_stats()
			_combat_profile.initial_metadata["campaign_final_clock"] = battle.clock
			_combat_profile.initial_metadata["campaign_snapshot_builds"] = _campaign_snapshot_builds
			_combat_profile.initial_metadata["campaign_snapshot_hits"] = _campaign_snapshot_hits
			_combat_profile.initial_metadata["campaign_pose_hits"] = _campaign_pose_hits
			_combat_profile.initial_metadata["campaign_player_hp"] = player_hp
			_combat_profile.initial_metadata["campaign_boss_hp"] = field_boss.hp if field_boss != null else -1
			_combat_profile.initial_metadata["group_builds"] = battle.individual.group_builds
			_combat_profile.initial_metadata["group_hits"] = battle.individual.group_hits
			_combat_profile.initial_metadata["group_fallbacks"] = battle.individual.group_fallbacks
			_combat_profile.initial_metadata["group_candidates_saved"] = battle.individual.group_candidates_saved
			_combat_profile.initial_metadata["group_index_entries"] = battle.individual.group_index_entries
			_combat_profile.initial_metadata["group_build_checks"] = battle.individual.group_build_checks
			_combat_profile.initial_metadata["group_fire_offsets"] = battle.individual.group_fire_offsets
			_combat_profile.initial_metadata["movement_neighbor_skips"] = battle.individual.movement_neighbor_skips
			_combat_profile.initial_metadata["movement_cooldown_skips"] = battle.individual.movement_cooldown_skips
			_combat_profile.initial_metadata["movement_clear_queries"] = battle.individual.movement_clear_queries
			_combat_profile.initial_metadata["movement_clear_pressure"] = battle.rear_safety.group_clear_skips
			_combat_profile.initial_metadata["native_motion_steps"] = battle.campaign_native_steps
			_combat_profile.initial_metadata["native_motion_open_steps"] = battle.campaign_native_open_steps
			_combat_profile.initial_metadata["native_motion_stationary_skips"] = battle.campaign_native_stationary_skips
			_combat_profile.candidate_checks = battle.individual.candidate_checks
			_combat_profile.query_count = battle.individual.query_count
			# Read the intervals before report() releases its samples.
			var average_fps := 0.0
			if _interactive_engine6_performance:
				var intervals: PackedFloat64Array = _combat_profile.samples.get("frame_interval", PackedFloat64Array())
				if not intervals.is_empty():
					var total_ms := 0.0
					for ms in intervals:
						total_ms += ms
					average_fps = 1000.0 * intervals.size() / maxf(0.001, total_ms)
			var saved := _combat_profile.report()
			if _interactive_engine6_performance:
				var result := "완료 · 평균 %.1f FPS" % average_fps if saved and core_ok and average_fps > 0.0 else "성능 테스트 실패 또는 측정값 없음"
				_finish_interactive_engine6_performance(result, _combat_profile.output_path)
			else:
				get_tree().quit(0 if saved and core_ok else 3)
		return
	if _profile_fixture and _combat_profile.frame(battle.counts.x+battle.counts.y,measured_bullets,battle.counts.x,battle.counts.y,battle.clock):
		_combat_profile.candidate_checks = battle.individual.candidate_checks
		_combat_profile.query_count = battle.individual.query_count
		_combat_profile.initial_metadata["replenished"] = _war_replenished
		_combat_profile.initial_metadata["group_min_targets"] = battle.individual.group_min_targets
		_combat_profile.initial_metadata["group_builds"] = battle.individual.group_builds
		_combat_profile.initial_metadata["group_hits"] = battle.individual.group_hits
		_combat_profile.initial_metadata["skeleton_exact_skips"] = battle.skeleton_exact_skips
		if is_instance_valid(_engine5_fixture):
			var core_counts: Dictionary = _engine5_fixture.call("statistics")
			_combat_profile.initial_metadata["independent_core_counts"] = core_counts
			_combat_profile.initial_metadata["core_fixture_valid"] = bool(core_counts.get("fixture_valid",false)) and int(core_counts.get("completed",0)) > 0
			var event_counts = core_counts.get("event_counts",[])
			if event_counts.size() > 7:
				_combat_profile.initial_metadata["replenished"] = int(event_counts[7])
		_combat_profile.initial_metadata["ward_native_counts"] = BulletSimulation.ward_counters()
		_combat_profile.initial_metadata["squad_melee_batches"] = battle.individual.squad_batches
		_combat_profile.initial_metadata["squad_melee_queries"] = battle.individual.squad_queries
		_combat_profile.initial_metadata["approach_batches"] = battle.individual.approach_batches
		_combat_profile.initial_metadata["squad_motion_batches"] = battle.individual.squad_motion_batches
		_combat_profile.initial_metadata["squad_motion_queries"] = battle.individual.squad_motion_queries
		_combat_profile.initial_metadata["local_queries_skipped"] = battle.individual.local_queries_skipped
		_combat_profile.initial_metadata["retained_counts"] = SkeletonPose.retained_counters()
		_combat_profile.initial_metadata["native_world_counts"] = battle.native_world.statistics()
		var skeleton_counts: Dictionary = battle.native_skeletons.statistics()
		_combat_profile.initial_metadata["skeleton_runtime_counts"] = skeleton_counts
		_combat_profile.initial_metadata["skeleton_runtime_valid"] = not battle.native_skeletons.enabled or (int(skeleton_counts.get("units",0)) > 0 and int(skeleton_counts.get("mismatches",0)) == 0)
		if is_instance_valid(_engine2_layer):
			var canvas_counts: Dictionary = _engine2_layer.statistics()
			_combat_profile.initial_metadata["persistent_canvas_counts"] = canvas_counts
			_combat_profile.initial_metadata["persistent_canvas_valid"] = int(canvas_counts.get("submits",0)) > 0 and int(canvas_counts.get("created",0)) > 0 and int(canvas_counts.get("submit_failures",0)) == 0 and int(canvas_counts.get("pose_mismatches",0)) == 0
		_war_report = _combat_profile.report()
		if _war_report and not _war_auto.is_empty():
			_next_war_profile.call_deferred(_war_run_token)
		elif _war_report and _war_test:
			# The last report has already captured the benchmark conditions.
			GameSettings.end_benchmark()
		if not _war_test:
			get_tree().quit()

func _physics_process(delta: float) -> void:
	if _reaper_presentation.arrival_remaining>0.0:return
	if _reaper_corridor!=null:
		if not _can_use_abilities() or get_tree().paused:return
		if _wait_for_attack_release and not _raw_attack_held():_wait_for_attack_release=false
		_advance_reaper_corridor(delta,_move_direction(),_attack_requested(),_attack_aim())
		return
	_lord_layer_epoch+=1
	# A native initialization failure is not permission to select a
	# different army engine. Explicit rollback remains a separate choice.
	if _engine6_selected and _engine6_failed:return
	if _freeze_campaign_defeat():return
	if _village_depth.use_native_actor_packet and _village_depth.village!=null:_village_depth.invalidate_native_actor_packet()
	if _campaign_profile and _campaign_profile_frozen:
		return
	# Diagnostic only: measure a static post-warmup battle snapshot.
	# No simulation results from this mode are valid gameplay comparisons.
	if _profile_fixture and _engine2_frozen and battle != null and battle.clock >= _engine2_freeze_clock:
		if _war_mode.begins_with("engine3_") and not _engine3_freeze_started:
			_engine3_freeze_started = true
			_combat_profile.restart_measurement()
			_combat_profile.initial_metadata["freeze_clock"] = battle.clock
		return
	if exchange_room.visible or not _playing() or shop_open or upgrade_menu.visible or run_exchange.visible or pause_menu.visible:
		dash.clear_buffer()
		_exit_zone.reset()
		return
	if is_instance_valid(_engine5_fixture) and (_profile_fixture or (_campaign_profile and _campaign_profile_mode in LegacyProfileCatalog.ENGINE5_STAGE_MODES)):
		var core_started := _combat_profile.stamp()
		if not _courtyard_core_play or (battle.counts.x > 0 and battle.counts.y > 0):
			if _war_mode == "engine5_playable" or _courtyard_core_play:
				_advance_engine5_player(delta)
			elif _campaign_profile_mode in ["engine5_player","engine5_tactical","director_courtyard"]:
				_engine5_fixture.call("update_player_body",bodies[0],_player_projectile_radius())
			_engine5_fixture.call("advance_tick")
			if _campaign_profile:
				_combat_profile.completed_ticks += 1
		_combat_profile.record("engine5_core_submit",core_started)
		_combat_profile.record("physics_total",core_started)
		return
	# A valid attack in the safe entry zone should begin combat, as before.
	if _engine6_wants_map() and _entry_preparing() and _attack_requested():
		if weapons.selected==BattleWeapons.Weapon.VOLLEY or (barriers.clock>=fire_at and barriers.mana[0]>=BattleWeapons.COSTS[weapons.selected]):
			_begin_entry_combat()
	if _engine6_wants_map() and not _engine6_duel_map() and (_combat_active() or is_instance_valid(_engine6)):
		_advance_engine6_campaign(delta)
		_freeze_campaign_defeat()
		return
	if _wait_for_attack_release and not _raw_attack_held():
		_wait_for_attack_release = false
	var started := Time.get_ticks_usec()
	var profile_started := _combat_profile.stamp()
	var auto_duel_shield:=_duel_auto_shield_enabled()
	if not auto_duel_shield and player_shield.automatic:
		player_shield.release()
	player_shield.begin_protection_tick(delta)
	barriers.advance(delta, not player_shield.is_protecting() and not auto_duel_shield)
	if not player_shield.automatic:
		player_shield.drain(barriers, delta, bodies[0])
	old_player = bodies[0]
	old_boss = bodies[1]
	if not pending_path.is_empty():
		barriers.place_path(pending_path, _wall_bounds(), bodies[0])
		pending_path.clear()
	var bounds := _wall_bounds()
	var movement := _move_direction()
	var dash_time := _move_player(movement, delta, bounds, _precision_flight())
	_check_entry_boundary()
	var aiming := _attack_requested()
	var aim := _attack_aim() - bodies[0] if aiming else Vector2.ZERO
	_advance_player_visual(delta, movement, aim, aiming, dash_time > 0.0, barriers.clock)
	combat_fx.record_position(bodies[0])
	if battle != null and not stress and not _profile_fixture and not _campaign_profile:
		if _advance_stage_exit(delta) or run_exchange.visible:
			return
	if (battle == null or stress) and _attack_held():
		_fire_player(_attack_aim())
		fire_at = barriers.clock + (0.13 if encounter != null else 0.075)
	if tactics != null:
		_advance_tactics(delta)
	elif encounter != null:
		_advance_counter(delta)
	elif battle != null:
		_advance_battle(delta)
	else:
		_update_boss(delta)
		bullets.player_dash_time = dash.protected_time
		var hits := bullets.advance(delta, barriers, bodies, false)
		_hurt_player(bullets.largest_player_hit)
		var before := boss_hp
		if hits.y > 0.0:
			boss_hp = CombatTarget.health_after_hit(boss_hp, hits.y)
		var loss := BulletField.player_loss(before - boss_hp, hits.y, bullets.player_damage_by_body[1])
		_show_player_hit(-1, bodies[1], BODY_RADIUS, loss)
	if not stress:
		_play_impact_feedback()
	dash.finish_tick()
	if not _playing():
		if _freeze_campaign_defeat():return
		_cancel_focus()
		if battle != null and not stress:
			_reward_battle()
	while not circles.is_empty() and circles[0].z <= barriers.clock:
		circles.pop_front()
	if benchmark and benchmark_start != 0 and started - benchmark_start >= 2000000:
		worst_tick = maxf(worst_tick, (Time.get_ticks_usec() - started) / 1000.0)
	if _campaign_profile or _live_profile_active:
		_combat_profile.completed_ticks += 1
	if _campaign_cache_enabled():
		_build_campaign_snapshot()
	_combat_profile.record("physics_total",profile_started)

# No army AI or battle rewards in this prefix. Reuse the live flight,
# arcane reservation/launch and native BulletField contact path.
func _advance_reaper_corridor(delta: float, movement: Vector2, requested: bool, aim: Vector2) -> void:
	if _reaper_opening.active:return
	var corridor:=_reaper_corridor
	corridor.background_obstacles.advance(bodies[0],delta)
	barriers.advance(delta)
	battle.clock=barriers.clock
	old_player=bodies[0]
	_move_player(movement,delta,corridor.movement_bounds())
	_advance_player_visual(delta,movement,aim-bodies[0] if requested else Vector2.ZERO,requested,false,barriers.clock)
	combat_fx.record_position(bodies[0])
	_advance_arcane_attack(requested,aim)
	battle.collect_bodies(bodies[0],null,_player_projectile_radius())
	if corridor.seal.hp>0.0:
		battle.collision_positions.append(corridor.seal.position)
		battle.collision_units.append(Vector4(1,0,0,0))
		battle.collision_radii.append(corridor.seal.hit_radius)
		battle.collision_ids.append(corridor.seal.get_instance_id())
		battle.collision_defensive_contributions.append(0)
	bullets.advance(delta,barriers,battle.collision_positions,false,battle.collision_units,ReaperCorridor.FIELD,_view_bounds(),battle.collision_radii,null,old_player,Callable(),battle.collision_ids,battle.collision_defensive_contributions)
	if corridor.seal.hp>0.0 and bullets.player_damage_by_body.size()>1:
		var damage:=bullets.player_damage_by_body[1]
		if damage>0.0:
			corridor.apply_hit(damage,barriers.clock,barriers)
			_reaper_presentation.seal_contact(corridor.seal.hp<=0.0)
			if corridor.seal.hp<=0.0:_clear_dev_z_aim()
	_play_impact_feedback()
	dash.finish_tick()
	var arrived:=corridor.advance_exit(bodies[0],delta)
	_reaper_presentation.exit_progress(corridor.exit_hold)
	if arrived:
		_start_campaign_run(DevelopmentMapMenu.Location.FOREST_PATH if _practice else DevelopmentMapMenu.Location.CAMPAIGN,false,true)
		if forest_start and not _practice and unlocks==_campaign_unlocks:
			if unlocks.saves_enabled and not unlocks.complete_prologue():push_warning("Prologue completion save failed; next run will replay it.")
		_begin_forest_arrival(true)

func _placement_bodies() -> PackedVector2Array:
	if encounter != null:
		return encounter.positions
	return battle.collision_positions if battle != null else bodies

func _view_bounds() -> Rect2:
	return get_canvas_transform().affine_inverse() * get_viewport_rect()

func _advance_tactics(delta: float) -> void:
	var clock := barriers.clock
	tactics.advance(clock, bodies[0], bullets)
	var area_damage := tactics.player_damage
	tactics.collect(bodies[0])
	bullets.player_dash_time = dash.protected_time
	bullets.advance(delta, barriers, tactics.positions, false, tactics.units, TacticalTrial.FIELD.grow(120), TacticalTrial.FIELD)
	tactics.apply_hits(bullets.damage_by_body, clock, bullets.player_damage_by_body, _show_player_hit)
	_hurt_player(maxf(area_damage,bullets.largest_player_hit))
	if area_damage > 0.0 and dash.protected_time <= 0.0 and not _ignored_player_hit:
		var kind := CombatEffects.SHIELD if _blocked_player_hit else CombatEffects.PLAYER
		combat_fx.emit_impact(bodies[0], tactics.hurt_direction, kind, CombatEffects.now())
		if not _blocked_player_hit:
			counter_feedback.hurt()

func _advance_counter(delta: float) -> void:
	encounter.advance(delta, barriers.clock, bodies[0], bullets)
	encounter.collect(bodies[0])
	bullets.player_dash_time = dash.protected_time
	var damage := bullets.advance(delta, barriers, encounter.positions, false, encounter.units)
	_hurt_player(bullets.largest_player_hit)
	encounter.apply_hits(bullets.damage_by_body, barriers.clock, bullets.player_damage_by_body, _show_player_hit)
	if encounter.claim_counter(barriers.walls, barriers.clock):
		counter_feedback.guard()

func _play_impact_feedback() -> void:
	var time := CombatEffects.now()
	var ordinary := false
	var player_hit := false
	var personal_shield := false
	var heavy := false
	var shielded := false
	var hurt := false
	for index in range(0, bullets.impacts.size(), 6):
		var point := Vector2(bullets.impacts[index], bullets.impacts[index + 1])
		var axis := Vector2(bullets.impacts[index + 2], bullets.impacts[index + 3])
		var kind := int(bullets.impacts[index + 4])
		var body := int(bullets.impacts[index + 5])
		if kind == CombatEffects.WALL and battle != null and battle.cover != null and battle.cover.is_terrain_contact(point):
			combat_fx.emit_terrain_impact(point, axis, time)
			continue
		if kind == CombatEffects.BOSS_SHIELD:
			if field_boss is LORD_DUEL.LordMage and field_boss.hp>0.0:
				field_boss.personal_shield.record_contact(point,axis,body==CombatEffects.SHIELD_INTERIOR_CONTACT,time)
			continue
		if kind == CombatEffects.PLAYER_SHIELD:
			if body == CombatEffects.SHIELD_INTERIOR_CONTACT:
				player_shield.record_purge(point, axis, time)
			else:
				player_shield.record_impact(axis, time)
			personal_shield = combat_fx.emit_impact(point, axis, CombatEffects.GUARD, time) or personal_shield
			continue
		if kind == BattleSpells.LIGHTNING_IMPACT:
			spells.lightning_fx.impact(point, axis, barriers.clock)
			if tactics != null:
				tactics.hit_lightning(body, barriers.clock)
			elif battle != null:
				if field_boss != null and body >= 0 and body == battle.boss_body:
					field_boss.hit_lightning(barriers.clock)
				else:
					battle.hit_lightning(body, barriers.clock)
			combat_fx.emit_impact(point, axis, CombatEffects.GUARD, time)
			continue
		var target_team := -1
		if kind == CombatEffects.PLAYER and _ignored_player_hit:
			continue
		if kind == CombatEffects.PLAYER and _blocked_player_hit:
			kind = CombatEffects.SHIELD
		if encounter != null and (kind == CombatEffects.BODY or kind == CombatEffects.COUNTER):
			encounter.register_hit(body, axis, kind == CombatEffects.COUNTER, time)
			if encounter.is_artillery(body):
				kind = CombatEffects.ALLY
				hurt = hurt or time - encounter.artillery_hit_at < 0.08
		elif battle != null and body > 0:
			target_team = battle.note_projectile_hit(body, axis, kind == CombatEffects.SHIELD or kind == BattleWeapons.PLAYER_BOLT_GUARDED, time)
			if body == battle.boss_body and field_boss != null:
				target_team = field_boss.team
			elif body < battle.collision_units.size():
				target_team = int(battle.collision_units[body].x)
			if target_team == 0 and kind == CombatEffects.BODY:
				kind = CombatEffects.ALLY
		var emitted: bool
		if weapons.beam.impact_fx.has(index):
			var beam_fx: Vector4 = weapons.beam.impact_fx[index]
			var tangent := Vector2(beam_fx.x, beam_fx.y)
			var signed_rank := int(beam_fx.w)
			if absi(signed_rank) == ArcaneBeam.FINAL:
				emitted = kind == CombatEffects.BODY or combat_fx.emit_impact(point, axis, kind, time)
			else:
				emitted = combat_fx.emit_beam_impact(point, axis, tangent, int(beam_fx.z), signed_rank, time)
		else:
			emitted = combat_fx.emit_impact(point, axis, kind, time)
		if emitted:
			var owned_hit := kind == BattleWeapons.PLAYER_BOLT_HIT or kind == BattleWeapons.PLAYER_BOLT_GUARDED or weapons.beam.impact_fx.has(index)
			if body > 0 and body < bullets.player_damage_by_body.size():
				owned_hit = owned_hit or bullets.player_damage_by_body[body] > 0.0
			if target_team != 0:
				player_hit = player_hit or (owned_hit and body > 0)
				ordinary = ordinary or (not owned_hit and kind == CombatEffects.BODY)
				heavy = heavy or kind == CombatEffects.COUNTER
			# Soldier guards are not the player's barrier. Keep their sparks, not their sound.
			shielded = shielded or (kind == CombatEffects.WALL and body < 0)
			personal_shield = personal_shield or (kind == CombatEffects.SHIELD and body == 0)
			hurt = hurt or kind == CombatEffects.PLAYER
	if battle != null:
		for impact in battle.charge_impacts:
			ordinary = combat_fx.emit_impact(Vector2(impact.x, impact.y), Vector2(impact.z, impact.w), CombatEffects.BODY, time) or ordinary
		for index in battle.melee_impacts.size():
			var impact: Vector4 = battle.melee_impacts[index]
			var blocked: bool = battle.melee_blocks[index] != 0
			combat_fx.emit_melee_impact(Vector2(impact.x, impact.y), Vector2(impact.z, impact.w), blocked, time)
			ordinary = ordinary or not blocked
		if battle.charge_damage > 0.0 and dash.protected_time <= 0.0 and not _ignored_player_hit:
			var kind := CombatEffects.SHIELD if _blocked_player_hit else CombatEffects.PLAYER
			combat_fx.emit_impact(bodies[0], battle.charge_direction, kind, time)
			personal_shield = personal_shield or _blocked_player_hit
			hurt = hurt or not _blocked_player_hit
	if hurt:
		counter_feedback.hurt()
	if shielded:
		counter_feedback.shield()
	if personal_shield:
		counter_feedback.personal_shield()
	if heavy:
		counter_feedback.impact()
	elif player_hit:
		counter_feedback.light()
	elif ordinary and not hurt and not shielded and not personal_shield:
		counter_feedback.ambient()

func _stop_work_audio() -> void:
	for child in get_children():
		if child.is_in_group("work_audio"):
			child.stop()
			child.queue_free()

func _play_work_sounds() -> void:
	var stations: Array[Workstation] = []
	if forest_start and forest.tree_station != null:
		stations.append(forest.tree_station)
	elif _village_active:
		stations = village.workstations
	for station in stations:
		if not station.take_sound():
			continue
		if DisplayServer.get_name() == "headless" or camera.get_screen_center_position().distance_squared_to(station.contact_point) > 1000.0 ** 2:
			continue
		var sound := AudioStreamPlayer2D.new()
		sound.stream = WORK_SOUNDS[station.kind]
		sound.position = station.contact_point
		sound.volume_db = -18.0
		sound.max_distance = 1000.0
		sound.add_to_group("work_audio")
		add_child(sound)
		sound.finished.connect(sound.queue_free)
		sound.play()

# Record the real playable map without a replacement roster, disabling
# controls, changing FPS settings, or quitting the game on completion.
func _director_execution_stats() -> Dictionary:
	var d=battle.director
	return {"enabled":d.execution_enabled,"flow_queries":d.flow_queries,"flow_hits":d.flow_hits,"flow_fallbacks":d.flow_fallbacks,"spacing_batches":d.spacing_batches,"movement_batches":d.movement_batches,"moved_units":d.moved_units,"fire_skips":d.fire_skips,"resident":d.resident_statistics(),"native_melee":battle.director_melee.statistics()}

func _begin_live_profile() -> void:
	_live_profile_requested=false
	if _profile_fixture or _campaign_profile or battle==null:
		return
	_live_profile_active=true
	_combat_profile.begin(20.0)
	_combat_profile.variant="live_%s_%s" % [str(_development_location),"engine6" if is_instance_valid(_engine6) else ("director" if battle.director.enabled else "legacy")]
	_combat_profile.initial_units=battle.counts.x+battle.counts.y
	_combat_profile.initial_metadata["live_campaign"]=true
	_combat_profile.initial_metadata["director_enabled"]=battle.director.enabled
	_combat_profile.initial_metadata["director_execution"]=battle.director.execution_enabled
	_combat_profile.initial_metadata["director_resident"]=battle.director.resident_enabled
	_combat_profile.initial_metadata["director_native_melee"]=battle.director_melee.enabled
	_combat_profile.initial_metadata["render_batch"]=_campaign_render_batch_selected
	_combat_profile.initial_metadata["development_location"]=_development_location
	_combat_profile.initial_metadata["director_updates_start"]=battle.director.updates
	battle.performance=_combat_profile
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(),true)

func _finish_live_profile(reason: String) -> void:
	if not _live_profile_active:
		return
	_live_profile_active=false
	_live_profile_requested=false
	if battle!=null:
		_combat_profile.initial_metadata["campaign_director_updates"]=battle.director.updates
		_combat_profile.initial_metadata["campaign_director_commands"]=battle.director.commands
		_combat_profile.initial_metadata["director_execution_stats"]=_director_execution_stats()
		_combat_profile.initial_metadata["player_hp"]=player_hp
		if _engine6_selected:
			_combat_profile.initial_metadata["engine6"]=_engine6.statistics() if is_instance_valid(_engine6) else _engine6_last_stats
		if battle.performance==_combat_profile:
			battle.performance=null
	_combat_profile.initial_metadata["finish_reason"]=reason
	_combat_profile.initial_metadata["actual_elapsed_s"]=float(Time.get_ticks_usec()-_combat_profile.start_usec)/1000000.0
	if _combat_profile.samples.has("frame_interval"):
		_combat_profile.report()
	else:
		_combat_profile.enabled=false
		print("Live campaign profile skipped: less than warmup.")
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(),false)

func _engine6_civilian_map() -> bool:
	var map := _entry_map()
	return map!=null and map.native_combat_mode==BattleStage.NativeCombatMode.CIVILIAN

func _engine6_duel_map() -> bool:
	var map := _entry_map()
	# The current duel adapter consumes LordMage-specific state. Other
	# boss types must implement a compatible adapter before registration.
	return map!=null and map.native_combat_mode==BattleStage.NativeCombatMode.DUEL and field_boss is LORD_DUEL.LordMage

func _engine6_wants_map() -> bool:
	if not _engine6_selected or _engine6_failed or battle==null:
		return false
	var map := _entry_map()
	if map==null or map.cleared or (field_boss!=null and not _engine6_duel_map()):
		return false
	match map.native_combat_mode:
		BattleStage.NativeCombatMode.CIVILIAN:
			# Do not re-import a defeated encounter after its handoff.
			return battle.counts.y>0 or is_instance_valid(_engine6)
		BattleStage.NativeCombatMode.STANDARD:
			return true
		BattleStage.NativeCombatMode.DUEL:
			return _engine6_duel_map()
	return false

func _stop_engine6() -> void:
	_navigation_debug_id=0
	_engine6_pending_q=Vector2.INF
	_engine6_duel_raise_requested=false
	if is_instance_valid(_engine6):
		_engine6_last_stats=_engine6.statistics()
		_engine6.shutdown()
		_engine6.queue_free()
		_engine6=null
		_native_arcane_lock_id=0
		weapons.shell.clear_native_echoes()

# Explicit historical workload fixture only; never selected by normal play.
var _director_recovery_for_fixture := true

func _start_engine6() -> bool:
	_engine6=preload("res://battlefield/army/engine6_campaign.gd").new()
	_engine6.name="Engine6Campaign"
	WorldLayers.apply(_engine6,WorldLayers.NATIVE_ACTORS)
	add_child(_engine6)
	if not _engine6.setup(battle,bodies[0],player_hp,_player_projectile_radius(),field_boss if _engine6_duel_map() else null,_troop_rings.native_assets(),_entry_map().deployment.use_live_portal_release,_director_recovery_for_fixture,_entry_map().player_body_radius()):
		_stop_engine6()
		_engine6_failed=true
		push_error("Engine 6 roster rejected; combat stopped instead of falling back to script AI.")
		set_physics_process(false)
		return false
	if not _engine6_duel_map():
		bullets.clear()
	battle.director.clear()
	battle.director_melee.clear()
	battle.director.enabled=false
	battle.director_melee.enabled=false
	_campaign_snapshot_units.clear()
	_campaign_snapshot_aims.clear()
	return true

func _engine6_lightning_input(pressed: bool,cursor: Vector2) -> void:
	if not _can_use_abilities() or barriers.clock<spells.ready[1]:
		lightning_aiming=false
		return
	if not is_instance_valid(_engine6):
		if lightning_field_enabled:
			if pressed:
				lightning_aiming=true
				return
			if not lightning_aiming:
				return
			lightning_aiming=false
			if not BattleSpells.valid_field_target(bodies[0],cursor,_wall_bounds()):
				return
		elif not pressed or cursor.distance_squared_to(bodies[0])<1.0:
			return
		_engine6_pending_q=cursor
		_begin_entry_combat()
		return
	if lightning_field_enabled:
		if pressed:
			lightning_aiming=true
			return
		if not lightning_aiming:
			return
		lightning_aiming=false
		if not BattleSpells.valid_field_target(bodies[0],cursor,_wall_bounds()):
			return
		if not _engine6.host.campaign_lightning_field(cursor):
			return
		spells.cast_field(bodies[0],cursor,PackedVector2Array(),barriers.clock)
	else:
		if not pressed or cursor.distance_squared_to(bodies[0])<1.0:
			return
		var axis:=bodies[0].direction_to(cursor)
		var origin:=bodies[0]+axis*24.0
		if not _engine6.weapon(3,origin,axis,1.6,1920.0,0.5):
			return
		spells.lightning_fx.cast(origin,axis,barriers.clock)
		spells.lightning_cooldown_used=BattleSpells.COOLDOWNS[1]
		spells.ready[1]=barriers.clock+spells.lightning_cooldown_used
	player_pose.cast(cursor-bodies[0],barriers.clock)

func _engine6_raise(origin := Vector2.INF) -> void:
	if not is_instance_valid(_engine6) or not _can_use_abilities() or battle.resurrection_sealed or barriers.clock<spells.ready[2]:
		return
	if not origin.is_finite():
		origin=bodies[0]
	if _engine6.raising:
		return
	if not _engine6.host.campaign_raise(origin):
		spells.resurrection_fx.show_range(origin, barriers.clock, false)
		return
	spells.ready[2]=barriers.clock+BattleSpells.COOLDOWNS[2]
	spells.resurrection_fx.cast_local(origin,barriers.clock)
	player_pose.resurrect(barriers.clock)
	lightning_aiming=false

func _engine6_fire_weapon(aim: Vector2) -> void:
	if aim.length_squared()<0.001:
		return
	var axis:=aim.normalized()
	var slot:=weapons.selected
	var cost: float=BattleWeapons.COSTS[slot]
	if barriers.mana[0]<cost:
		return
	var growth:=weapons.growth
	var multiplier:=1.0
	var bonus:=player_support.attack_bonus(barriers.clock)
	var accepted:=false
	if slot==BattleWeapons.Weapon.LASER:
		var reach:=1050.0 if growth.evolution==BattleGrowth.Card.DEEP_PIERCE else (950.0 if growth.owned[BattleGrowth.Card.LONG_BEAM] else BattleWeapons.LASER_REACH)
		var width:=8.0 if growth.owned[BattleGrowth.Card.BROAD_BEAM] else BattleWeapons.LASER_HALF_WIDTH
		var twin:=growth.evolution==BattleGrowth.Card.TWIN_BEAMS
		var pierce:=3.0 if twin else (6.0 if growth.evolution==BattleGrowth.Card.DEEP_PIERCE else 4.0)
		accepted=_engine6.weapon(4 if twin else slot,bodies[0],axis,(7.0+bonus)*multiplier,reach,pierce,width)
	else:
		var reach:=230.0 if growth.owned[BattleGrowth.Card.LONG_FLAME] else BattleWeapons.FLAME_REACH
		var half_angle:=deg_to_rad(52.5) if growth.owned[BattleGrowth.Card.WIDE_FLAME] else BattleWeapons.FLAME_HALF_ANGLE
		var damage:=BattleWeapons.FLAME_DAMAGE
		if growth.evolution==BattleGrowth.Card.SPREADING_FLAME:
			reach=180.0
			half_angle=deg_to_rad(65.0)
		elif growth.evolution==BattleGrowth.Card.FOCUSED_FLAME:
			reach=285.0
			half_angle=deg_to_rad(30.0)
			damage=5.0
		accepted=_engine6.weapon(slot,bodies[0],axis,(damage+bonus)*multiplier,reach,1.0,half_angle)
	if accepted:
		barriers.mana[0]-=cost
		fire_at=barriers.clock+weapons.attack_interval()
		weapons.growth.record_shot(slot)
		player_pose.cast(aim,barriers.clock)
		if slot!=BattleWeapons.Weapon.VOLLEY:
			counter_feedback.weapon(weapons.selected)

# The pre-import landing queue is shared campaign data, not a legacy AI tick.
func _advance_native_entry_deployment(map: BattleStage, delta: float) -> void:
	battle.clock+=delta
	map.deployment.advance(battle,bodies[0],battle.clock)

func _advance_engine6_campaign(delta: float) -> void:
	var started:=_combat_profile.stamp()
	var map:=_entry_map()
	var gate:=village as LordGate
	var specialist:=_engine6_civilian_map()
	var auto_shield_enabled: bool=is_instance_valid(_engine6) and _engine6.host.has_method("campaign_auto_shield") and run_items.rank_of("auto_shield")>0 and _can_use_abilities()
	if not auto_shield_enabled and player_shield.automatic:player_shield.release()
	player_shield.begin_protection_tick(delta)
	barriers.advance(delta,not player_shield.is_protecting() and not auto_shield_enabled)
	if not player_shield.automatic:player_shield.drain(barriers,delta,bodies[0])
	old_player=bodies[0]
	var movement := _move_direction()
	var dash_time:=_move_player(movement,delta,_wall_bounds(),false)
	if _wait_for_attack_release and not _raw_attack_held():
		_wait_for_attack_release=false
	var aiming:=_attack_requested()
	var aim:=_attack_aim()-bodies[0]
	_advance_player_visual(delta, movement, aim, aiming, dash_time > 0.0, barriers.clock)
	combat_fx.record_position(bodies[0])
	if not is_instance_valid(_engine6):
		# Preserve the normal staged entry/deployment positions, but do not
		# execute the old battle loop during this pre-native combat phase.
		if map.deployment.pending()>0 and not map.deployment.use_live_portal_release:
			_advance_native_entry_deployment(map,delta)
			dash.finish_tick()
			_combat_profile.record("physics_total",started)
			return
		if not _start_engine6():
			if _campaign_profile:
				get_tree().quit(3)
			return
	if _engine6.live_portal_release and not _engine6.propose_portal_release(map.deployment,battle,bodies[0],battle.clock+delta):
		push_error("Engine 6 portal release proposal rejected")
		set_physics_process(false)
		return
	if _engine6_pending_q.is_finite():
		var target := _engine6_pending_q
		_engine6_pending_q=Vector2.INF
		if lightning_field_enabled:
			lightning_aiming=true
		_engine6_lightning_input(not lightning_field_enabled,target)
	if _live_profile_requested:
		_begin_live_profile()
	var support_shield := player_support.shield if player_support.shielded(barriers.clock) else 0.0
	var immunity := maxf(0.0,_player_hit_immune_until-barriers.clock) if _engine6.step_count==0 else 0.0
	if not _engine6.host.campaign_player_support(support_shield,0.0,player_target.max_hp,immunity):
		push_error("Engine 6 player support state rejected")
		set_physics_process(false)
		return
	if weapons.selected==BattleWeapons.Weapon.VOLLEY:
		_advance_arcane_attack(aiming and aim.length_squared()>=0.001,bodies[0]+aim)
	elif aiming and barriers.clock>=fire_at:
		_engine6_fire_weapon(aim)
	if not _engine6.host.campaign_set_view(_view_bounds()):
		push_error("Engine 6 view state rejected")
		set_physics_process(false)
		return
	if not _engine6.configure_shield(player_shield.radius if player_shield.is_protecting() and not player_shield.automatic else 0.0,barriers.mana[0],auto_shield_enabled):
		push_error("Engine 6 shield state rejected")
		set_physics_process(false)
		return
	var ai_started:=_combat_profile.stamp()
	if specialist:
		var specialist_started := _combat_profile.stamp()
		battle.player_target=player_target
		player_target.position=bodies[0]
		player_target.hp=player_hp
		battle.cover.route_profile=_combat_profile if _combat_profile.enabled else null
		battle.cover.begin_shot_queries(battle.clock)
		battle._rebuild_grid()
		_combat_profile.record("engine6_specialist_prepare",specialist_started)
		var decision_started := _combat_profile.stamp()
		battle.native_civilian_hit=_engine6.civilian_hit
		if forest_start:
			forest.advance(battle,bodies[0],delta)
			_chopping_tree.rotation=forest.tree_sway(battle.clock)
		else:
			village.advance(bodies[0],delta)
		battle.native_civilian_hit=Callable()
		battle.cover.end_shot_queries()
		_combat_profile.record("engine6_specialist_decision",decision_started)
		var submit_started := _combat_profile.stamp()
		if not _engine6.submit_civilians():
			push_error("Engine 6 civilian intent rejected")
			set_physics_process(false)
			return
		_combat_profile.record("engine6_specialist_submit",submit_started)
	var native_started := _combat_profile.stamp()
	if not _engine6.advance(bodies[0],_player_projectile_radius(),_campaign_profile and _campaign_durable_roster,dash.protected_time):
		push_error("Engine 6 failed to advance; refusing to run a second combat engine.")
		set_physics_process(false)
		if _interactive_engine6_performance:
			_finish_interactive_engine6_performance("성능 테스트 실패: 네이티브 전투 오류")
		elif _campaign_profile:
			get_tree().quit(3)
		return
	_combat_profile.record("engine6_native_step",native_started)
	if _engine6.live_portal_release and not _engine6.confirm_portal_release(map.deployment,battle):
		push_error("Engine 6 portal release acknowledgement rejected")
		set_physics_process(false)
		return
	battle.clock=_engine6.current_clock
	battle.counts=_engine6.counts
	player_hp=_engine6.player_hp
	if player_shield.is_protecting() or auto_shield_enabled:
		barriers.mana[0]=_engine6.shield_mana
		if auto_shield_enabled:player_shield.sync_automatic(_engine6.auto_shield_active,barriers.mana[0],bodies[0])
		if barriers.mana[0]<=0.0:
			player_shield.deplete(bodies[0])
	weapons.beam.expire_native(barriers.clock)
	weapons.shell.expire_native_echoes(barriers.clock)
	var events: Array=_engine6.take_events()
	var native_hit_audio:=false
	var native_ambient_audio:=false
	var impact_budget:=12
	var soul_view := _view_bounds() if not events.is_empty() else Rect2()
	var feedback_view := soul_view.grow(60.0)
	var lightning_contacts := PackedVector2Array()
	var shield_feedback := false
	var effect_time := CombatEffects.now()
	for event: Array in events:
		var kind: int=event[0]
		var source: int=event[1]
		var id: int=event[2]
		var point: Vector2=event[4]
		if kind==2: # Death, native authority has already applied HP.
			var unit: BattalionBattle.Soldier=_engine6.record_for(id)
			if unit!=null:
				unit.position=point
				unit.previous=point
				if unit.hp>0.0:
					var earned_before := _souls.earned if _souls != null else 0
					unit.take_damage(unit.hp,battle.clock)
					if unit.team == 1 and unit.field_role != BattalionBattle.Role.GIANT_SKELETON and id != _engine6.duel_boss_id and soul_view.has_point(point):
						combat_fx.emit_soul(point, bodies[0], effect_time, id, _souls != null and _souls.earned > earned_before)
				unit.active=false
				_engine6.death_count+=1
				if unit.team==1:
					battle.xp+=3.0 if point.distance_squared_to(bodies[0])<360.0**2 else 1.0
		elif kind==4 and id>0:
			# Update the dormant transfer record only on a discrete revival.
			var unit: BattalionBattle.Soldier=_engine6.record_for(id)
			if unit!=null:
				unit.hp=event[3]
				unit.position=point
				unit.previous=point
				unit.active=false
				unit.rise_until=battle.clock+SkeletonInfantry.RISE_TIME

				unit.last_damage_at=-INF
				unit.player_raised=event.size()>5 and source==0
				if unit.player_raised:
					spells.resurrection_fx.add_player_landing(event[5],point,barriers.clock)
		elif kind==12: # Player resurrection queue finished.
			if event[3]==0:
				spells.ready[2]=barriers.clock
		elif kind==13:
			lightning_contacts.append(point)
		elif kind==14:
			spells.lightning_fx.impact(point,event[5],barriers.clock)
			combat_fx.emit_impact(point,event[5],CombatEffects.GUARD,effect_time)
		elif kind==21: # Arrow strikes terrain, presentation only.
			if impact_budget>0 and feedback_view.has_point(point):
				if combat_fx.emit_terrain_impact(point,event[5],effect_time):impact_budget-=1
		elif kind==15:
			var outward: Vector2=event[5]
			if event[3]>0:
				player_shield.record_purge(point,outward,effect_time)
			else:
				player_shield.record_impact(outward,effect_time)
			shield_feedback=combat_fx.emit_impact(point,outward,CombatEffects.GUARD,effect_time) or shield_feedback
		elif kind==9:
			var style := int(event[3])
			var pulse := absi(style)
			weapons.beam.present_native(source,int(pulse/10.0),pulse%10,point,event[5],event[6],id>0,event[7],barriers.clock,style<0)
		elif kind==10:
			if id==1:
				weapons.chain_fx.depart_beam(point,event[5],event[6],barriers.clock)
			else:
				weapons.chain_fx.depart(point,event[5],event[6],barriers.clock)
		elif kind==11:
			weapons.chain_fx.arrive(point,barriers.clock,id==1)
		elif kind==16:
			weapons.chain_fx.record_native_trail(point,event[5],barriers.clock)
		elif kind==8:
			var style := int(event[3])
			weapons.shell.present_native_flash(point,absi(style),barriers.clock,style<0)
		elif kind==17:
			# Mirror only absorbed capacity/flash. HP was resolved by C++.
			player_support.shield=maxf(0.0,player_support.shield-float(event[3]))
			player_support.absorb_flash_until=barriers.clock+0.12
			if id==1:
				combat_fx.emit_impact(point,event[5],CombatEffects.SHIELD,effect_time)
				shield_feedback=true
		elif kind==1 and id==0:
			# Native already owns HP and invulnerability. This timer is presentation only.
			_player_hit_immune_until=barriers.clock+PLAYER_HIT_INVULNERABILITY
			damage_numbers.record(player_target.get_instance_id(),DamageNumbers.anchor_for(bodies[0],DamageNumbers.Kind.PLAYER,Rect2(-PlayerPose.PIVOT*(PlayerPose.DISPLAY_SIZE/PlayerPose.CELL),Vector2.ONE*PlayerPose.DISPLAY_SIZE)),event[3],effect_time,true)
			combat_fx.emit_impact(point,event[5],CombatEffects.PLAYER,effect_time)
			counter_feedback.hurt()
		elif kind==1 and id>0:
			var unit: BattalionBattle.Soldier=_engine6.record_for(id)
			if unit!=null:
				var owned: bool=float(event[5])>0.0
				if owned:
					_show_player_hit(unit.get_instance_id(),point,unit.hit_radius,event[5],unit.field_role)
				# Presentation events are bounded and culled, never feed damage
				# back into either simulation. Guard sparks aren't player shield audio.
				if feedback_view.has_point(point):
					var guarded: bool=bool(event[7]) if event.size()>7 else false
					var axis: Vector2=event[6] if event.size()>6 else Vector2.ZERO
					var ink:=CombatEffects.SHIELD if guarded else (CombatEffects.ALLY if unit.team==0 else (BattleWeapons.PLAYER_BOLT_HIT if owned else CombatEffects.BODY))
					if impact_budget>0:
						var style: int=int(event[8]) if event.size()>8 else 0
						if combat_fx.emit_troop_impact(point,axis,ink,guarded,style,unit,_engine6.record_for(source),effect_time):
							impact_budget-=1
					native_hit_audio=native_hit_audio or (owned and unit.team!=0)
					native_ambient_audio=native_ambient_audio or (not owned and not guarded and unit.team!=0)
	if native_hit_audio:
		counter_feedback.light()
	elif native_ambient_audio and not shield_feedback:
		counter_feedback.ambient()
	if not lightning_contacts.is_empty():
		spells.lightning_fx.set_native_field_contacts(lightning_contacts)
	if shield_feedback:
		counter_feedback.personal_shield()

	if specialist:
		var mirror_started := _combat_profile.stamp()
		if not _engine6.mirror_specialist(battle):
			push_error("Engine 6 specialist mirror rejected")
			set_physics_process(false)
			return
		_combat_profile.record("engine6_specialist_mirror",mirror_started)
	_combat_profile.record("battle_ai_total",ai_started)
	if gate!=null:
		gate.advance(bodies[0],delta)
	dash.finish_tick()
	if _campaign_profile or _live_profile_active:
		_combat_profile.completed_ticks+=1
	_combat_profile.record("physics_total",started)
	if player_hp<=0.0:
		# Match the ordinary combat terminal path. Keep the frozen native
		# snapshot for the defeat screen, but cancel player-held effects.
		_cancel_focus()
		weapons.volley.cancel_pending()
		_finish_live_profile("defeat")
		_reward_battle()
		return
	var carry_portal_reserve: bool=_engine6.live_portal_release and map.deployment.should_carry_live_reserve(battle.clock,battle.counts.y)
	if battle.counts.y==0 and (map.deployment.pending()==0 or carry_portal_reserve) and not _campaign_profile and not _engine6.raising:
		if not _engine6.handoff(battle,carry_portal_reserve):
			push_error("Engine 6 roster handoff failed")
			set_physics_process(false)
			return
		if carry_portal_reserve:
			if not map.deployment.carry_live_reserve(battle.clock):
				push_error("Engine 6 portal reserve handoff rejected")
				set_physics_process(false)
				return
			battle.victory_portal_reserve=true
		_finish_live_profile("combat_end")
		_stop_engine6()
		if specialist:
			_auto_civilian_victory()
			battle.collect_bodies(bodies[0],null,_player_projectile_radius())
			return
		map.cleared=true
		map.cleared_at=barriers.clock
		_finish_cleared_battle(map,Vector2.RIGHT,LordGate.GATHER_COLUMNS)
		if gate!=null and not gate.inside:
			gate.start_opening()
		battle.collect_bodies(bodies[0],null,_player_projectile_radius())
	elif not _engine6.live_portal_release or battle.counts.y>0:
		battle.xp+=delta*0.45

func _advance_engine6_duel_ai() -> bool:
	battle.charge_damage=0.0
	battle.charge_impacts.clear()
	battle.melee_impacts.clear()
	battle.melee_blocks.clear()
	battle.cover.begin_shot_queries(battle.clock)
	var submit_started:=_combat_profile.stamp()
	if not _engine6.submit_duel(battle,field_boss,bodies[0],player_hp,_player_projectile_radius()):
		return false
	_combat_profile.record("duel_submit",submit_started)
	if _engine6_duel_raise_requested:
		_engine6_duel_raise_requested=false
		_engine6_raise(_engine6_duel_raise_origin)
	if not _engine6.advance(bodies[0],_player_projectile_radius(),true,dash.protected_time):
		return false
	battle.clock=_engine6.current_clock
	battle.counts=_engine6.counts
	var mirror_started:=_combat_profile.stamp()
	if not _engine6.apply_duel_events(battle,field_boss,bullets,spells,barriers.clock):
		return false
	_combat_profile.record("duel_mirror_events",mirror_started)
	# All shots are submitted to the existing boss-aware projectile solver.
	# No native common projectile advances in the duel.
	return _engine6.bullet_count==0

# Both Engine 6 and rollback use the authored peaceful preparation.
# This path must never be deleted with the legacy army tick.
func _advance_shared_preparation(delta: float) -> void:
	battle.advance_preparation(delta, bodies[0], player_target, not _village_active)
	if field_boss != null and not field_boss.active:
		field_boss.arrives_at += delta
	if forest_start:
		forest.advance_preparation(battle, delta)
		_chopping_tree.rotation = forest.tree_sway(battle.clock)
	elif _village_active:
		village.advance_preparation(delta, bodies[0])
	_play_work_sounds()
	battle.collect_bodies(bodies[0], null, _player_projectile_radius())
	if not _engine6_wants_map():
		_advance_battle_weapons(delta, _attack_requested(), _attack_aim(), null, 0.0, true)

# Explicitly selected rollback or diagnostic army solver.
func _advance_script_army_tick(delta: float, live_boss: FieldBoss) -> void:
	battle.advance(delta, bullets, bodies[0], live_boss, player_hp, player_velocity, player_target)

# No native host owns these short transition phases. Keep the shared role
# rules (notably active boss combat while deployment is still incomplete).
func _campaign_transition_phase() -> String:
	if not _engine6_selected or _engine6_failed or stress or _profile_fixture or is_instance_valid(_engine6):
		return ""
	if not battle.can_advance_campaign_transition():
		return ""
	if _engine6_civilian_map() and battle.counts.y==0:
		return "civilian_follow"
	if _engine6_duel_map():
		return "duel_deployment" if field_boss.hp>0.0 else "duel_settle"
	return ""

func _advance_campaign_transition(delta: float, live_boss: FieldBoss, _phase: String) -> void:
	battle.advance_campaign_transition(delta, bullets, bodies[0], live_boss, player_hp, player_velocity, player_target)

func _advance_battle(delta: float) -> void:
	if _engine6_wants_map() and not _engine6_duel_map() and not _entry_preparing():
		return
	_advance_resurrection_queue()
	_check_entry_boundary()
	if _entry_preparing():
		_advance_shared_preparation(delta)
		return
	if _live_profile_requested and _combat_active():
		_begin_live_profile()
	var map := _active_map()
	var lord_gate := village as LordGate if _village_active else null
	if map != null and map.combat_started and not map.cleared:
		map.deployment.advance(battle, bodies[0], battle.clock + delta)
	if lord_gate != null:
		lord_gate.advance(bodies[0], delta)
	var victory := not stress and (battle.victory_started
		or (not forest_start and not _village_active and map != null and map.cleared))
	var peaceful := not stress and not _combat_active()
	if victory:
		battle.advance_victory(delta)
		battle.charge_impacts.clear()
		battle.melee_impacts.clear()
		battle.melee_blocks.clear()
		battle.charge_damage = 0.0
		battle.collect_bodies(bodies[0], null, _player_projectile_radius())
		_advance_battle_weapons(delta, _attack_requested(), _attack_aim(), null, 0.0, true)
		return
	var live_boss := field_boss if field_boss != null and field_boss.hp > 0.0 else null
	battle.priest_escape_duel = _engine6_duel_map()
	if battle.priest_escape_duel:
		battle.boss_target = live_boss
		battle.player_target = player_target
		player_target.position = bodies[0]
	if _engine6_duel_map() and _engine6_wants_map() and not is_instance_valid(_engine6) and map.deployment.pending()==0 and not battle.resurrection_queue.running() and battle._rising.is_empty():
		_start_engine6()
	if is_instance_valid(_engine6) and _engine6_duel_map():
		# The authored boss AI reads the current small mirrored army.
		battle.player_target=player_target
		player_target.position=bodies[0]
		player_target.hp=player_hp
		battle.boss_target=live_boss
		battle._rebuild_grid()
	var beam_auto_updated:=false
	var boss_started:=_combat_profile.stamp()
	if live_boss != null:
		if live_boss is LORD_DUEL.LordMage:
			live_boss.legion = battle
			live_boss.player_beam_guard=player_shield
			weapons.beam_boss_guard=live_boss.personal_shield
			weapons.beam_boss_center=live_boss.attack_center()
			live_boss.incoming_player_beam=weapons.beam_threat_to_boss(battle,barriers,live_boss.attack_center(),live_boss.attack_radius())
			if _duel_auto_shield_enabled():
				var beam_cost: float=live_boss.player_beam_threat_cost(bodies[0],_player_projectile_radius(),barriers.clock,barriers)
				if beam_cost>0.0:
					_update_duel_auto_shield(delta,peaceful,true,beam_cost)
					beam_auto_updated=true
		var front: Vector2 = bodies[0]
		var fire_line: Vector2 = bodies[0]
		var boss_taunted := false
		if live_boss.uses_army_front_targets():
			front = battle.front_position(live_boss.position, bodies[0])
			fire_line = battle.front_position(live_boss.position, bodies[0], true)
			boss_taunted = spells.taunts(live_boss.position)
			if boss_taunted:
				front = spells.point
				fire_line = spells.point
		live_boss.advance(delta, bodies[0], front, fire_line, barriers, bullets, battle.collision_positions,
			battle.rally_count > 0, boss_taunted, battle.cover, battle.field)
		if live_boss is LORD_DUEL.LordMage and live_boss.pattern_field.shield_blocks>0:
			counter_feedback.cross_block()
	_combat_profile.record("boss_logic",boss_started)
	_replenish_war_units()
	var ai_started := _combat_profile.stamp()
	if is_instance_valid(_engine6) and _engine6_duel_map():
		if not _advance_engine6_duel_ai():
			push_error("Engine 6 duel adapter rejected; refusing duplicate army AI")
			set_physics_process(false)
			return
	else:
		var transition := _campaign_transition_phase()
		if transition.is_empty():
			_advance_script_army_tick(delta, live_boss)
		else:
			_advance_campaign_transition(delta, live_boss, transition)
	_combat_profile.record("battle_ai_total",ai_started)
	var traveler_damage := forest.advance(battle, bodies[0], delta) if forest_start else 0.0
	if live_boss is LORD_DUEL.LordMage:
		traveler_damage += live_boss.beam_damage + live_boss.pattern_damage
	if _village_active and lord_gate == null:
		traveler_damage += village.advance(bodies[0], delta)
	if forest_start:
		_chopping_tree.rotation = forest.tree_sway(battle.clock)
	var bodies_started := _combat_profile.stamp()
	battle.collect_bodies(bodies[0], live_boss, _player_projectile_radius())
	_combat_profile.record("body_collection",bodies_started)
	battle.apply_charge(live_boss, bodies[0])
	if stress:
		_stress_volley()
	var weapons_started := _combat_profile.stamp()
	_advance_battle_weapons(delta, not stress and _attack_requested(), _attack_aim(), live_boss, traveler_damage, peaceful,beam_auto_updated)
	_combat_profile.record("weapons_total",weapons_started)
	# Resolve after the damage batch, before victory recruitment/transition.
	if _profile_fixture:
		return
	if stress:
		return
	if _engine6_civilian_map():
		_auto_civilian_victory()
		return
	if _village_active:
		if village is LORD_DUEL and field_boss != null and field_boss.hp <= 0.0 and not map.cleared and player_hp > 0.0:
			if is_instance_valid(_engine6):
				_engine6.finalize_duel(battle)
				_stop_engine6()
			battle.victory_portal_reserve=map.deployment.pending()>0
			_restore_victory_legion(map, Vector2.RIGHT)
			map.cleared = true
			map.cleared_at = barriers.clock
			map.award_soul_boss()
			bullets.clear()
			if _run_progression_active():_open_run_exchange()
		elif battle.counts.y > 0:
			battle.xp += delta * 0.45
		elif lord_gate != null and not map.cleared and not battle.resurrection_queue.running() and player_hp > 0.0:
			if map.deployment.pending()>0:
				return
			map.cleared = true
			map.cleared_at = barriers.clock
			_finish_cleared_battle(map, Vector2.RIGHT, LordGate.GATHER_COLUMNS)
			if not lord_gate.inside:
				lord_gate.start_opening()
		return
	battle.xp += delta * 0.45
	if player_hp <= 0.0:
		return
	if stage == BattleStage.Stage.MAP_A or field_boss != null:
		if battle.counts.y == 0 and (field_boss == null or field_boss.hp <= 0.0) and map.deployment.pending() == 0 and not battle.resurrection_queue.running():
			_clear_current_map()
	elif battle.counts.y == 0 or battle.combat_elapsed() + FieldBoss.WARNING_TIME >= BattalionBattle.DURATION:
		field_boss = FieldBoss.new(BattleStage.MAP_B_BOSS_ENTRY, minf(battle.preparation_time + BattalionBattle.DURATION, barriers.clock + FieldBoss.WARNING_TIME))

func _duel_auto_shield_enabled() -> bool:
	return _engine6_duel_map() and not stress and run_items.rank_of("auto_shield")>0 and _can_use_abilities()

func _update_duel_auto_shield(delta: float, peaceful: bool, beam_threat:=false, beam_cost:=0.0) -> void:
	if not _duel_auto_shield_enabled():
		return
	if not player_shield.automatic and player_shield.is_protecting():
		return
	var threat:=not peaceful and dash.protected_time<=0.0 and barriers.clock>=_player_hit_immune_until and (beam_threat or bullets.count_incoming(bodies[0],_player_projectile_radius(),0,0.15,0,1)>0)
	player_shield.tick_duel_automatic(threat,barriers,delta,bodies[0],beam_cost if beam_cost>0.0 else 3.0)

func _advance_battle_weapons(delta: float, attack_requested: bool, aim: Vector2, live_boss: FieldBoss, traveler_damage: float, peaceful: bool, beam_auto_updated:=false) -> void:
	var was_preparing := _entry_preparing()
	var arcane := weapons.selected == BattleWeapons.Weapon.VOLLEY
	var fire_weapon: bool = attack_requested and not arcane and barriers.clock >= fire_at and barriers.mana[0] >= BattleWeapons.COSTS[weapons.selected]
	if fire_weapon:
		_begin_entry_combat()
		barriers.mana[0] -= BattleWeapons.COSTS[weapons.selected]
		fire_at = barriers.clock + (weapons.attack_interval())
	if arcane and not stress:
		_advance_arcane_attack(attack_requested, aim)
	else:
		weapons.volley.cancel_pending()
	if was_preparing and not _entry_preparing():
		peaceful = false
	bullets.player_dash_time = dash.protected_time
	var boss_guard: RefCounted = null
	var boss_previous := Vector2.ZERO
	var boss_center := Vector2.ZERO
	if not stress and live_boss is LORD_DUEL.LordMage and live_boss.active and live_boss.hp>0.0 and not live_boss.awakening and barriers.clock>=live_boss.stun_until:
		boss_guard = live_boss.personal_shield
		boss_center = live_boss.attack_center()
		boss_previous = live_boss.previous+live_boss.BODY_OFFSET
	weapons.beam_boss_guard=boss_guard
	weapons.beam_boss_center=boss_center
	if boss_guard!=null and weapons.beam_threat_to_boss(battle,barriers,boss_center,live_boss.attack_radius()):
		boss_guard.react_to_beam(barriers.clock,live_boss.phase)
	if not beam_auto_updated:_update_duel_auto_shield(delta,peaceful)
	var bullet_started := _combat_profile.stamp()
	var hits := bullets.advance(delta, barriers, battle.collision_positions, stress, battle.collision_units, battle.field.grow(180), _view_bounds(), battle.collision_radii, player_shield, old_player, _retarget_arcane_bolts, battle.collision_ids, battle.collision_defensive_contributions,boss_guard,boss_previous,boss_center,battle.field)
	_combat_profile.record("bullet_update",bullet_started)
	if stress:
		return
	if not peaceful:
		battle.army_participation |= bullets.army_participation
	battle.wards.observe_impacts(bullets.impacts, battle.collision_units, barriers.clock, delta)
	var focused := weapons.growth.evolution == BattleGrowth.Card.FOCUSED_BARRAGE
	for impact in range(0, bullets.impacts.size(), 6):
		var kind := int(bullets.impacts[impact + 4])
		if kind == BattleWeapons.PLAYER_BOLT_HIT or kind == BattleWeapons.PLAYER_BOLT_GUARDED:
			battle.note_player_attack(int(bullets.impacts[impact + 5]), bodies[0])
		elif kind == BattleSpells.LIGHTNING_IMPACT or kind == CombatEffects.COUNTER:
			battle.note_player_attack(int(bullets.impacts[impact + 5]), bodies[0])
	if focused and not bullets.impacts.is_empty():
		weapons.apply_volley_focus(battle, field_boss, bullets, barriers.clock)
	var first_contact := bullets.impacts.size()
	var multiplier := player_support.attack_bonus(barriers.clock)
	weapons.beam.advance(barriers.clock, battle, barriers, bullets, multiplier, weapons.trace_arcane_beam,weapons.beam_guard_preview if boss_guard!=null else Callable(),boss_guard!=null and boss_guard.shield.is_protecting())
	weapons.advance_shells(battle, barriers, bullets)
	weapons.chain_fx.record_bolts(bullets, barriers.clock)
	if weapons.volley.slow_sigil:
		battle.apply_arcane_sigil(bullets.arcane_direct_damage, live_boss)
	for contact in weapons.beam.relay_arrivals:
		weapons.chain_fx.arrive(contact, barriers.clock, true)
	weapons.follow_chain(bullets.chain_hits, false, battle, barriers, bullets)
	weapons.follow_chain(weapons.beam.chain_hits, true, battle, barriers, bullets)
	if fire_weapon and weapons.selected != BattleWeapons.Weapon.VOLLEY:
		var axis := bodies[0].direction_to(aim)
		battle.rear_safety.note_player_attack(bodies[0], aim, battle.clock)
		weapons.strike(bodies[0], axis if axis != Vector2.ZERO else Vector2.RIGHT, battle, barriers, bullets, multiplier)
		counter_feedback.weapon(weapons.selected)
	for impact in range(first_contact, bullets.impacts.size(), 6):
		battle.note_player_attack(int(bullets.impacts[impact + 5]), bodies[0])
	barriers.record_ward_impacts(bullets.impacts)
	if peaceful:
		# Victory movement does not tick the ward planner; avoid accumulating obsolete projectile warnings.
		battle.wards.warnings.clear()
		_player_damaged_targets.clear()
		return
	_hurt_player(maxf(bullets.largest_player_hit,maxf(battle.charge_damage,traveler_damage)))
	_player_damaged_targets.clear()
	if live_boss is LORD_DUEL.LordMage:
		for i in battle._body_owners.size():
			var soldier: BattalionBattle.Soldier = battle._body_owners[i]
			if soldier.team != 0:
				continue
			var extra: float = live_boss.pattern_field.damage_at(soldier.position,soldier.hit_radius)
			if barriers.clock < live_boss.beam_until:
				extra += live_boss.beam_damage_at(soldier.position,soldier.hit_radius,delta,soldier.get_instance_id())
			bullets.damage_by_body[i+1] += extra
	battle.apply_damage(bullets.damage_by_body, bullets.absorbed, bodies[0], bullets.player_damage_by_body, _show_player_hit)
	if barriers.clock >= field_next_counter:
		for wall in barriers.walls:
			if wall.team == 0 and not wall.squad_ward and wall.marked_absorbed > 0.0:
				field_counter_point = wall.midpoint()
				field_counter_until = barriers.clock + CounterEncounter.CHARGE_WINDOW
				field_next_counter = barriers.clock + 1.4
				counter_feedback.guard()
				break
	if battle.boss_body >= 0:
		var index := battle.boss_body
		var before := field_boss.hp
		field_boss.take_damage(bullets.damage_by_body[index], battle.clock)
		var loss := BulletField.player_loss(before - field_boss.hp, bullets.damage_by_body[index], bullets.player_damage_by_body[index])
		_show_player_hit(field_boss.get_instance_id(), field_boss.position, field_boss.hit_radius, loss)
	_record_final_beam_finishes()

func _record_final_beam_finishes() -> void:
	if _player_damaged_targets.is_empty():
		return
	var time := CombatEffects.now()
	for index in weapons.beam.impact_fx:
		var profile: Vector4 = weapons.beam.impact_fx[index]
		var signed_rank := int(profile.w)
		var body := int(bullets.impacts[index + 5])
		if absi(signed_rank) != ArcaneBeam.FINAL or int(profile.z) != ArcaneBeam.ImpactStyle.FINISHER or body <= 0:
			continue
		var id := battle.collision_ids[body]
		var guarded := Vector2(profile.x, profile.y) != Vector2.ZERO
		if not _player_damaged_targets.has(id) or (guarded and battle.collision_units[body].w >= 1.0):
			continue
		var tip := Vector2(bullets.impacts[index], bullets.impacts[index + 1])
		var center := battle.collision_positions[body]
		var surface := tip if guarded else center.move_toward(tip, battle.collision_radii[body])
		var axis := Vector2(bullets.impacts[index + 2], bullets.impacts[index + 3])
		combat_fx.emit_final_beam_finish(id, surface, axis, signed_rank < 0, time)

func _bullet_hell_mode() -> bool:
	var map := _entry_map()
	return map != null and map.combat_mode == BattleStage.CombatMode.BULLET_HELL

func _player_projectile_radius() -> float:
	var map := _entry_map()
	return map.player_projectile_radius() if map != null else BODY_RADIUS

func _precision_flight() -> bool:
	return _bullet_hell_mode() and get_window().has_focus() and Input.is_physical_key_pressed(KEY_CTRL)

# A corner nudge spends the existing movement budget, not extra distance.
# Test both sides, small offsets first, and require a clear continuation.
static func _dash_corner_step(cover: FormationCover, point: Vector2, step: Vector2, safe: Rect2, budget: float) -> Vector2:
	var length:=step.length()
	if length<0.001 or budget<0.001:return Vector2.INF
	var axis:=step/length
	var side:=axis.orthogonal()
	for amount in [4.0,8.0]:
		var offset:=minf(float(amount),minf(budget,length*0.95))
		if offset<0.001:continue
		var forward:=sqrt(maxf(0.0,length*length-offset*offset))
		for sign_value in [-1.0,1.0]:
			var candidate: Vector2=point+axis*forward+side*(offset*float(sign_value))
			var probe:=candidate+axis*minf(4.0,length)
			if candidate!=candidate.clamp(safe.position,safe.end) or probe!=probe.clamp(safe.position,safe.end):continue
			if not cover.outside_ruins(candidate,point).is_equal_approx(candidate):continue
			if not cover.clear_travel(point,candidate,FormationCover.BODY_CLEARANCE):continue
			if not cover.clear_travel(candidate,probe,FormationCover.BODY_CLEARANCE):continue
			return candidate
	return Vector2.INF

func _move_player(movement: Vector2, delta: float, bounds: Rect2, precision := false) -> float:
	dash.remember_movement(movement)
	if _can_use_abilities() and not stress:
		dash.try_buffered(bodies[0],barriers.clock,delta)
	else:
		dash.clear_buffer()
	var speed := BattleStage.BULLET_HELL_FOCUS_SPEED if precision and _bullet_hell_mode() else FLIGHT_SPEED
	var dash_time := dash.consume(delta)
	var normal_time := delta - dash_time
	var destination := bodies[0]
	var safe:=bounds.grow(-BODY_RADIUS)
	var terrain:FormationCover=battle.cover if (forest_start or _village_active or _reaper_corridor!=null) and battle!=null else null
	if dash_time > 0.0:
		var travel:=dash.direction*FlightDash.SPEED*dash_time
		var step_count:=maxi(1,ceili(travel.length()/8.0)) if terrain!=null else 1
		var step:=travel/step_count
		var elapsed:=0.0
		for index in step_count:
			var proposed:=destination+step
			var bounded:=proposed.clamp(safe.position,safe.end)
			if not bounded.is_equal_approx(proposed):
				# Clip on the dash axis; do not slide along or through the border.
				var limit:=1.0
				if step.x>0.0:limit=minf(limit,(safe.end.x-destination.x)/step.x)
				elif step.x<0.0:limit=minf(limit,(safe.position.x-destination.x)/step.x)
				if step.y>0.0:limit=minf(limit,(safe.end.y-destination.y)/step.y)
				elif step.y<0.0:limit=minf(limit,(safe.position.y-destination.y)/step.y)
				var edge:=destination+step*clampf(limit,0.0,1.0)
				if terrain==null or (terrain.outside_ruins(edge,destination).is_equal_approx(edge) and terrain.clear_travel(destination,edge,FormationCover.BODY_CLEARANCE)):
					elapsed+=destination.distance_to(edge)/FlightDash.SPEED
					destination=edge
				dash.interrupt(elapsed)
				dash_time=elapsed
				normal_time=0.0
				break
			if terrain!=null and not terrain.outside_ruins(proposed,destination).is_equal_approx(proposed):
				var corrected:=_dash_corner_step(terrain,destination,step,safe,dash.corner_remaining)
				if not corrected.is_finite():
					dash.interrupt(elapsed)
					dash_time=elapsed
					normal_time=0.0
					break
				dash.corner_remaining=maxf(0.0,dash.corner_remaining-absf((corrected-destination).dot(dash.direction.orthogonal())))
				proposed=corrected
			destination=proposed
			elapsed+=step.length()/FlightDash.SPEED
		player_velocity = Vector2.ZERO if dash.started_at==-INF else dash.direction * (FlightDash.SPEED if dash.remaining > 0.0 else speed)
	if (responsive_flight or (precision and _bullet_hell_mode())) and dash.remaining <= 0.0:
		player_velocity = movement * speed
	elif normal_time > 0.0:
		var acceleration := FLIGHT_BRAKING if movement == Vector2.ZERO else FLIGHT_ACCELERATION
		player_velocity = player_velocity.move_toward(movement * speed, acceleration * normal_time)
	# Normal movement after the last dash tick is not a dash collision.
	var normal_origin:=destination
	destination += player_velocity * normal_time
	if terrain!=null and normal_time>0.0:
		var step_count := maxi(1, ceili(normal_origin.distance_to(destination) / 8.0))
		var step := (destination - normal_origin) / step_count
		var result := normal_origin
		for index in step_count:
			result = terrain.outside_ruins(result+step,result)
		var correction := result - destination
		if correction.length_squared() > 0.01:
			var normal := correction.normalized()
			player_velocity -= normal * minf(0.0, player_velocity.dot(normal))
		destination = result
	bodies[0] = destination.clamp(safe.position,safe.end)
	player_target.position = bodies[0]
	if bodies[0].x != destination.x:
		player_velocity.x = 0.0
	if bodies[0].y != destination.y:
		player_velocity.y = 0.0
	return dash_time

func _advance_engine5_player(delta: float) -> void:
	old_player = bodies[0]
	var movement := _move_direction()
	var field := battle.field.grow(-BODY_RADIUS)
	bodies[0] = (old_player + movement * 280.0 * delta).clamp(field.position,field.end)
	if _courtyard_core_play:
		bodies[0] = battle.cover.outside_ruins(bodies[0],old_player,BODY_RADIUS).clamp(field.position,field.end)
		_engine5_fixture.call("update_player_body",bodies[0],_player_projectile_radius())
	player_velocity = (bodies[0] - old_player) / delta
	var aim := get_global_mouse_position() - bodies[0]
	var firing := get_window().has_focus() and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
	_advance_player_visual(delta, movement, aim, firing, false, battle.clock)
	if firing and battle.clock >= fire_at and _engine5_fixture.call("fire_player",bodies[0],aim):
		fire_at = battle.clock + 0.15

func _try_player_dash(movement: Vector2, cursor: Vector2) -> bool:
	dash.remember_movement(movement)
	var direction := FlightDash.resolve_direction(movement,dash.last_move_direction,cursor-bodies[0],str(GameSettings.values.get("dash_direction","last_move")))
	return dash.request(direction,bodies[0],barriers.clock)

func _move_direction() -> Vector2:
	if _campaign_profile and not _courtyard_core_play:
		return Vector2.ZERO
	var left := Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT)
	var right := Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT)
	var up := Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP)
	var down := Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN)
	return Vector2(int(right) - int(left), int(down) - int(up)).limit_length(1.0) if get_window().has_focus() else Vector2.ZERO

func _attack_held() -> bool:
	return barriers.clock >= fire_at and _attack_requested()

func _dev_z_held() -> bool:
	return _dev_z_enabled and not stress and not _profile_fixture and not _campaign_profile and battle!=null and Input.is_physical_key_pressed(KEY_Z)

func _raw_attack_held() -> bool:
	return Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) or _dev_z_held()

func _clear_dev_z_aim() -> void:
	_dev_z_aim=Vector2.INF
	_dev_z_refresh_at=-INF
	_dev_z_last_aim=Vector2.INF

func _attack_requested() -> bool:
	if _campaign_profile:
		return false
	return _can_use_abilities() and not _wait_for_attack_release \
		and get_window().has_focus() and _raw_attack_held()

# Select an initial aim point only. Never enable auto_tracking or alter weapons.
func _dev_z_target() -> Vector2:
	if _reaper_corridor!=null and _reaper_corridor.seal.hp>0.0:
		return _reaper_corridor.seal.position
	if field_boss!=null and _bullet_hell_mode() and field_boss.can_be_targeted_by(0):
		return field_boss.attack_center()
	if is_instance_valid(_engine6) and not _engine6_duel_map():
		var lock: Array=_engine6.host.campaign_arcane_lock(bodies[0],bodies[0],_view_bounds())
		if not lock.is_empty():return lock[1]
	elif _reaper_corridor==null:
		var candidate:=_pick_arcane_lock(bodies[0])
		if candidate!=null:return candidate.attack_center()
	return Vector2.INF

func _dev_z_resolve_aim() -> Vector2:
	if barriers.clock>=_dev_z_refresh_at:
		_dev_z_aim=_dev_z_target()
		_dev_z_refresh_at=barriers.clock+DEV_Z_REFRESH
	_dev_z_last_aim=_dev_z_aim if _dev_z_aim.is_finite() else bodies[0]+dash.last_move_direction*BattleWeapons.VOLLEY_REACH
	return _dev_z_last_aim

func _attack_aim() -> Vector2:
	if not _dev_z_enabled:return get_global_mouse_position()
	if Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		_clear_dev_z_aim()
		return get_global_mouse_position()
	if _dev_z_held() and _attack_requested():
		return _dev_z_resolve_aim()
	# A reserved beam can finish after key release, just like a mouse charge.
	if _dev_z_last_aim.is_finite() and weapons.volley.beam_rank>0 and weapons.volley.regular_at!=INF:
		return _dev_z_last_aim
	_clear_dev_z_aim()
	return get_global_mouse_position()

func _attack_preview_aim() -> Vector2:
	if _dev_z_enabled and not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) and _dev_z_held():
		return _dev_z_aim if _dev_z_aim.is_finite() else bodies[0]+dash.last_move_direction*BattleWeapons.VOLLEY_REACH
	if _dev_z_enabled and not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) and _dev_z_last_aim.is_finite() and weapons.volley.beam_rank>0 and weapons.volley.regular_at!=INF:
		return _dev_z_last_aim
	return get_global_mouse_position()

func _roll_muzzle_offset(reach: float) -> Vector2:
	return ArcaneVolley.random_offset(reach, rng)

func _fire_player(target: Vector2) -> void:
	var army := battle != null and not stress
	if army:
		if weapons.volley.rank != ArcaneVolley.CONSTELLATION:
			var portals := weapons.volley.take_regular(bodies[0], target, weapons.volley_radius(), rng)
			_emit_arcane_portals(portals, target)
		return
	var origin := _safe_arcane_origin(bodies[0] + _roll_muzzle_offset(BarrierSystem.REACH))
	var has_portal := origin.is_finite()
	if not has_portal:
		origin = bodies[0]
	var direction := ArcaneVolley.axis(origin, target)
	var power := (1.0 if encounter != null or tactics != null else BattleWeapons.VOLLEY_BOLT_DAMAGE) + player_support.attack_bonus(barriers.clock)
	bullets.spawn(origin, direction * 1280.0, 0, power, 2.1, 0, true)
	if has_portal:
		circles.append(Vector3(origin.x, origin.y, barriers.clock + 0.16))

func _advance_arcane_attack(requested: bool, target: Vector2) -> void:
	var volley := weapons.volley
	if volley.rank == ArcaneVolley.CONSTELLATION:
		if requested:
			_advance_constellation(target)
		else:
			volley.cancel_constellation()
		return
	var clock := barriers.clock
	if requested:
		var windup := ArcaneVolley.WINDUP if volley.beam_rank > 0 else 0.0
		var was_reserved := volley.regular_at != INF
		volley.reserve_regular(clock, fire_at, weapons.volley_radius(), rng, windup)
		if volley.auto_tracking and volley.beam_rank > 0 and not was_reserved and volley.regular_at != INF:
			_update_arcane_charge_aim(target)
	elif volley.beam_rank == 0:
		volley.cancel_regular()
	if clock + ArcaneVolley.TIME_EPSILON >= volley.regular_at:
		fire_at = volley.regular_at + (weapons.attack_interval())
		_fire_player(target)


var _portal_cache_frame := -1
var _portal_cache: Dictionary[Vector2, Vector2] = {}
var _portal_cache_caster := Vector2.INF

func _safe_arcane_origin(desired: Vector2) -> Vector2:
	var frame := Engine.get_physics_frames()
	if frame != _portal_cache_frame or bodies[0] != _portal_cache_caster:
		_portal_cache_frame = frame
		_portal_cache_caster = bodies[0]
		_portal_cache.clear()
	if _portal_cache.has(desired):
		return _portal_cache[desired]
	var limit := maxf(64.0, desired.distance_to(bodies[0]))
	if weapons.volley.rank == ArcaneVolley.SURROUNDING:
		limit = weapons.volley_radius()
	var resolved := ArcaneVolley.safe_origin(desired, bodies[0], _reaper_corridor.movement_bounds() if _reaper_corridor!=null else _wall_bounds(), battle.cover if battle != null else null, limit)
	_portal_cache[desired] = resolved
	return resolved

func _update_arcane_charge_aim(target: Vector2) -> void:
	if is_instance_valid(_engine6) and not _engine6_duel_map():
		var lock: Array = _engine6.host.campaign_arcane_lock(target,bodies[0],_view_bounds())
		_arcane_charge_aim = lock[1] if not lock.is_empty() else Vector2.INF
	else:
		var locked := _pick_arcane_lock(target)
		_arcane_charge_aim = locked.attack_center() if locked != null else Vector2.INF

func _emit_arcane_portals(portals: PackedVector2Array, target: Vector2) -> void:
	for i in portals.size():
		var resolved := _safe_arcane_origin(portals[i])
		portals[i] = resolved if resolved.is_finite() else bodies[0]
	if is_instance_valid(_engine6) and not _engine6_duel_map():
		var visible := _view_bounds()
		var lock: Array = _engine6.host.campaign_arcane_lock(target,bodies[0],visible) if weapons.volley.auto_tracking else []
		var locked := not lock.is_empty()
		var lock_id: int = lock[0] if locked else 0
		var locked_aim: Vector2 = lock[1] if locked else target
		if weapons.volley.auto_tracking:
			_native_arcane_lock_id=lock_id
			_native_arcane_lock_radius=lock[2] if locked else 0.0
			_arcane_lock_until=barriers.clock+0.18
			_arcane_charge_aim=locked_aim if locked else Vector2.INF
		var relay_power := BattleWeapons.CHAIN_DAMAGE if weapons.volley.ricochet else 0.0
		if weapons.volley.projectile_type() == ArcaneVolley.Projectile.BEAM:
			var beam_rank := weapons.volley.beam_rank
			var power: float = ArcaneBeam.DAMAGE_PER_TICK[beam_rank] + player_support.attack_bonus(barriers.clock)
			if _engine6.host.campaign_arcane_beam(beam_rank,portals,target,power,BattleWeapons.volley_map_reach(battle.field),
					locked,visible,weapons.volley.slow_sigil,relay_power,lock_id):
				weapons.growth.record_shot(BattleWeapons.Weapon.VOLLEY)
				player_pose.cast(target-bodies[0],barriers.clock)
			return
		var rank := weapons.volley.shell_rank
		var guided := locked
		var speed := ArcaneShell.SPEED if rank > 0 else weapons.volley_speed()
		var base: float = ArcaneShell.DIRECT[rank] if rank > 0 else BattleWeapons.VOLLEY_BOLT_DAMAGE
		var damage := (base + player_support.attack_bonus(barriers.clock))
		var lifetime := BattleWeapons.volley_lifetime(battle.field,speed,guided)
		var accepted := false
		for origin in portals:
			var direction := ArcaneVolley.axis(origin,locked_aim)
			if _engine6.host.campaign_arcane_projectile(rank,origin,target,damage,speed,lifetime,guided,visible,weapons.volley.slow_sigil,relay_power if rank==0 else (BattleWeapons.CHAIN_DAMAGE if weapons.volley.ricochet else 0.0),lock_id):
				accepted = true
				if not origin.is_equal_approx(bodies[0]):
					arcane_fx.fire(origin,direction,barriers.clock)
					combat_fx.emit_volley_muzzle(origin,direction,CombatEffects.now())
		if accepted:
			weapons.growth.record_shot(BattleWeapons.Weapon.VOLLEY)
			player_pose.cast(target-bodies[0],barriers.clock)
		return
	if not portals.is_empty():
		_begin_entry_combat()
	var volley := weapons.volley
	var locked: CombatTarget
	if volley.auto_tracking:
		locked = _pick_arcane_lock(target)
		_arcane_lock_target = locked
		_arcane_lock_until = barriers.clock + 0.18
		_arcane_charge_aim = locked.attack_center() if locked != null else Vector2.INF
	var aim := locked.attack_center() if locked != null else target
	if battle != null and not portals.is_empty():
		battle.rear_safety.note_player_attack(bodies[0], aim, battle.clock)
	match volley.projectile_type():
		ArcaneVolley.Projectile.BEAM:
			weapons.beam.fire(volley.beam_rank, bodies[0], aim, portals, barriers.clock, BattleWeapons.volley_map_reach(battle.field), PackedVector2Array(), volley.ricochet)
		ArcaneVolley.Projectile.SHELL:
			for origin in portals:
				_launch_arcane_shell(origin, aim, locked)
		_:
			for origin in portals:
				_launch_arcane_bolt(origin, aim, locked)

func _arcane_lock_candidates() -> Array[CombatTarget]:
	var candidates: Array[CombatTarget] = []
	if battle == null:
		return candidates
	if _bullet_hell_mode():
		if field_boss != null and field_boss.can_be_targeted_by(0):
			candidates.append(field_boss)
		return candidates
	var visible := _view_bounds()
	for candidate in battle.living_targets(1):
		if visible.has_point(candidate.position) and bodies[0].distance_squared_to(candidate.position) <= BattleWeapons.VOLLEY_REACH ** 2:
			candidates.append(candidate)
	return candidates

func _pick_arcane_lock(cursor: Vector2) -> CombatTarget:
	return ArcaneTargeting.pick(cursor, _arcane_lock_candidates())

func _retarget_arcane_bolts(requests: Dictionary) -> Dictionary:
	var replacements := {}
	var targets := _arcane_lock_candidates()
	for serial in requests:
		var payload: Variant = requests[serial]
		var flight: Vector4 = payload[0] if payload is Array else payload
		var origin := Vector2(flight.x, flight.y)
		var remaining := flight.z * maxf(0.0, flight.w)
		var selected: CombatTarget
		if payload is Array:
			var circle: Vector3 = payload[1]
			selected = ArcaneTargeting.pick(origin, targets, Vector2(circle.x, circle.y), circle.z, true, remaining)
		else:
			selected = ArcaneTargeting.pick(origin, targets, Vector2.ZERO, INF, false, remaining)
		if selected != null:
			replacements[serial] = [selected, flight.w]
	return replacements

func _launch_arcane_shell(origin: Vector2, target: Vector2, tracked: CombatTarget) -> void:
	var axis := ArcaneVolley.axis(origin, target)
	var clock := barriers.clock
	var rank := weapons.volley.shell_rank
	var life := BattleWeapons.volley_lifetime(battle.field, ArcaneShell.SPEED, tracked != null)
	var power: float = (ArcaneShell.DIRECT[rank] + player_support.attack_bonus(clock))
	var kind := ArcaneShell.CHAIN_KIND if weapons.volley.ricochet else ArcaneShell.FIRST_KIND
	ArcaneShell.spawn(bullets, rank, origin, axis, power, life, kind, clock, tracked, 0, ArcaneShell.SPEED)
	battle.wards.track_projectile(0, origin, axis * ArcaneShell.SPEED, power, life, clock)
	if not origin.is_equal_approx(bodies[0]):
		arcane_fx.fire(origin, axis, clock)
		combat_fx.emit_volley_muzzle(origin, axis, CombatEffects.now())

func _launch_arcane_bolt(origin: Vector2, target: Vector2, tracked: CombatTarget = null) -> void:
	var direction := ArcaneVolley.axis(origin, target)
	var speed := weapons.volley_speed()
	var clock := barriers.clock
	var lifetime := BattleWeapons.volley_lifetime(battle.field, speed, tracked != null)
	var velocity := direction * speed
	var power := (BattleWeapons.VOLLEY_BOLT_DAMAGE + player_support.attack_bonus(clock))
	var kind := BattleWeapons.CHAIN_SOURCE_BOLT if weapons.volley.ricochet else BattleWeapons.PLAYER_BOLT
	if tracked == null:
		bullets.spawn(origin, velocity, 0, power, lifetime, kind, true)
	else:
		bullets.spawn_guided(origin, velocity, 0, power, lifetime, kind, tracked, clock, true, 0, true)
	battle.wards.track_projectile(0, origin, velocity, power, lifetime, clock)
	if not origin.is_equal_approx(bodies[0]):
		arcane_fx.fire(origin, direction, clock)
		combat_fx.emit_volley_muzzle(origin, direction, CombatEffects.now())

func _advance_constellation(target: Vector2) -> void:
	var volley := weapons.volley
	var clock := barriers.clock
	var was_empty := volley.pending.is_empty()
	volley.fill_constellation(clock, rng, fire_at)
	var forward := ArcaneVolley.axis(bodies[0], target)
	if was_empty and volley.auto_tracking and volley.beam_rank > 0:
		_update_arcane_charge_aim(target)
	while not volley.pending.is_empty() and volley.pending[0].fire_at <= clock:
		var portal: ArcaneVolley.Portal = volley.pending.pop_front()
		var position := bodies[0] + ArcaneVolley.world_offset(forward, portal.offset)
		_emit_arcane_portals(PackedVector2Array([position]), target)
		volley.next_fire_at = clock + 0.02/volley.cast_speed

func _update_boss(delta: float) -> void:
	bodies[1].y = move_toward(bodies[1].y, 565.0 + sin(barriers.clock * 0.85) * 175.0, 210.0 * delta)
	var remaining := boss_fire_at - barriers.clock
	if remaining <= 0.48 and boss_aim == Vector2.ZERO:
		boss_aim = bodies[1].direction_to(bodies[0])
	if remaining > 0.0:
		return
	var fan := boss_volley % 2 == 1
	var shot_count := 35 if fan else 21
	for i in shot_count:
		var fraction := float(i) / (shot_count - 1) - 0.5
		var direction := boss_aim.rotated(fraction * (1.35 if fan else 0.15))
		var speed := 530.0 if fan else 610.0 + float(i % 5) * 88.0
		bullets.spawn(bodies[1] + direction * 22.0, direction * speed, 1, 1.0, 4.0)
	boss_volley += 1
	boss_aim = Vector2.ZERO
	boss_fire_at = barriers.clock + 1.7

func _stress_volley() -> void:
	if barriers.clock < boss_fire_at:
		return
	var center := bodies[0]
	var wall_center := center + Vector2(80, 0)
	barriers.place(0, center, wall_center - Vector2(0, 53), wall_center + Vector2(0, 53), _placement_bodies())
	for i in 450:
		var offset := Vector2(242 + (i % 8) * 2, (i % 103) - 51)
		bullets.spawn(center + offset, Vector2(-1200, 0), 1, 1.0, 1.0)
	boss_fire_at = barriers.clock + 1.25

var _village_depth = preload("res://ui/combat/village_depth_layer.gd").new()
const PlayerPacket=preload("res://ui/combat/player_render_packet.gd")
const ShieldPacket=preload("res://ui/combat/shield_render_packet.gd")
var _perf_retain_native_world:=true
var _perf_retain_lord_gate_world:=true
var _native_world_prefix:=Node2D.new()
var _native_world_floor:=Node2D.new()
var _native_world_background:=Node2D.new()
var _native_world_portal:=Node2D.new()
var _native_world_portal_key: Array=[]
var _native_world_portal_draws:=0
# Exact same-clock portal command retention; paired Hall pixel/timing gate passed.
var _perf_retain_native_portal:=true
var _native_world_underlay:=Node2D.new()
var _native_world_before_props:=Node2D.new()
var _native_world_after_props:=Node2D.new()
var _native_world_prop_split:=0
var _native_world_prop_view:=Rect2()
var _native_world_prop_points:=PackedVector2Array()
var _native_world_player:=PlayerPacket.new()
var _native_world_shield:=ShieldPacket.new()
var _native_world_owner: VillageA
var _native_world_forest_owner: ForestPath
var _perf_retain_forest_world:=true
var _perf_retain_forest_player:=true
# Retained traveler-only depth path passed two matched rendered probes.
var _perf_bucket_forest_party:=true
var _forest_player_split_active:=false
var _forest_split_props: Array[Sprite2D]=[]
var _forest_split_depths: Array[float]=[]
var _forest_split_indices: Array[int]=[3,1,0,4,2]
var _forest_split_points: Variant
var _forest_split_index:=0
var _perf_reuse_forest_occlusion:=false # Diagnostic only until active A/B validates a gain.
var _forest_occlusion_cache: Dictionary={}
var _native_world_floor_key: Array=[]
var _native_world_fraction:=0.0
var _native_world_point:=Vector2.ZERO
var _native_world_floor_draws:=0

func _setup_native_world_packets() -> void:
	_native_world_prefix.name="NativeWorldPrefix"
	_native_world_prefix.show_behind_parent=true
	_native_world_prefix.physics_interpolation_mode=Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(_native_world_prefix)
	for node in [_native_world_floor,_native_world_background,_native_world_portal,_native_world_shield,_native_world_underlay,_native_world_before_props,_native_world_player,_native_world_after_props]:
		node.physics_interpolation_mode=Node.PHYSICS_INTERPOLATION_MODE_OFF
		_native_world_prefix.add_child(node)
	WorldLayers.apply(_native_world_floor,WorldLayers.FLOOR)
	WorldLayers.apply(_native_world_background,WorldLayers.GROUND_DETAILS)
	WorldLayers.apply(_native_world_portal,WorldLayers.GROUND_DETAILS)
	WorldLayers.apply(_native_world_shield,WorldLayers.GROUND_SKILLS)
	WorldLayers.apply(_native_world_underlay,WorldLayers.GRAVES)
	_native_world_floor.draw.connect(_draw_native_world_floor)
	_native_world_background.draw.connect(_draw_native_world_background)
	_native_world_portal.draw.connect(_draw_native_world_portal)
	_native_world_underlay.draw.connect(_draw_native_world_underlay)
	_native_world_before_props.draw.connect(_draw_native_world_props.bind(false))
	_native_world_after_props.draw.connect(_draw_native_world_props.bind(true))
	_native_world_shield.setup()
	_native_world_player.setup(self,"native_world_player_draw")
	_clear_native_world_packets()

func _clear_native_world_packets() -> void:
	_native_world_owner=null
	_native_world_forest_owner=null
	_forest_player_split_active=false
	_forest_split_props.clear()
	_forest_split_depths.clear()
	_forest_split_points=null
	_forest_occlusion_cache.clear()
	_native_world_floor_key.clear()
	_native_world_background_key.clear()
	_native_world_portal_key.clear()
	_native_world_portal.hide()
	_native_world_prefix.hide()
	_native_world_player.clear_packet()
	_native_world_shield.clear_packet()

func _sync_native_world_packets() -> void:
	# The native roster draws separately at z=1. Reuse the world prefix
	# only for owners whose scenery can be divided at the player's foot.
	var duel: bool=_engine6_duel_map() and village.scenery.is_empty()
	var gate: bool=_perf_retain_lord_gate_world and _village_active and village is LordGate and _retained_ground_map==village and _retained_ground.visible
	# Forest keeps its original depth-sorted player/traveler/prop stream.
	# Only the background + shield prefix can move without changing that order.
	var forest_prefix: bool=_perf_retain_forest_world and forest_start and forest!=null
	var eligible: bool=_perf_retain_native_world and not get_tree().paused and not _perf_force_inline_village and is_instance_valid(_engine6) and (forest_prefix or ((duel or gate) and village.civilians.is_empty())) and not is_instance_valid(_engine2_layer) and tactics==null and encounter==null
	if not eligible:
		if _native_world_owner!=null or _native_world_forest_owner!=null:_clear_native_world_packets()
		return
	var started:=_combat_profile.stamp()
	var next_owner: VillageA=null if forest_prefix else village
	var next_forest: ForestPath=forest if forest_prefix else null
	if _native_world_owner!=next_owner or _native_world_forest_owner!=next_forest:
		_native_world_owner=next_owner
		_native_world_forest_owner=next_forest
		_native_world_floor_key.clear()
		_native_world_background_key.clear()
	_native_world_prefix.show()
	_native_world_fraction=_render_fraction()
	_native_world_point=old_player.lerp(bodies[0],_native_world_fraction)
	_native_world_floor.visible=duel
	if duel:
		var key: Array=village.ground_render_key(_native_world_floor)
		if key!=_native_world_floor_key:
			_native_world_floor_key=key
			_native_world_floor.queue_redraw()
	if not _perf_retain_world_commands or not _perf_retain_native_portal:
		_native_world_background_key.clear()
		_native_world_background.queue_redraw()
	else:
		var background_key:=_native_background_render_key()
		if background_key!=_native_world_background_key:
			_native_world_background_key=background_key
			_native_world_background.queue_redraw()
	# All eligible native prefixes are forest/village paths (no inline
	# terrain wall commands between portal and shield). Preserve layer order.
	var deployment_map:=_entry_map()
	var portal_key: Array=deployment_map.deployment.rift_render_key(battle.clock,_view_bounds()) if _perf_retain_native_portal and deployment_map!=null else []
	if portal_key!=_native_world_portal_key:
		_native_world_portal_key=portal_key
		if not portal_key.is_empty():_native_world_portal.queue_redraw()
	_native_world_portal.visible=not portal_key.is_empty()
	# Normal native underlays are owned by the host; the script callback
	# immediately returns. The duel still draws its specialist grave layer.
	var underlay_active:=not forest_prefix and (not _perf_retain_world_commands or duel)
	if underlay_active or _native_world_underlay.visible:
		_native_world_underlay.queue_redraw()
	_native_world_underlay.visible=underlay_active
	_forest_player_split_active=forest_prefix and _forest_can_split_player()
	_native_world_before_props.visible=gate or _forest_player_split_active
	_native_world_after_props.visible=gate or _forest_player_split_active
	if _forest_player_split_active:
		_prepare_forest_player_split()
		_native_world_before_props.queue_redraw()
		_native_world_after_props.queue_redraw()
	if gate:
		_native_world_prop_view=_view_bounds().grow(30.0)
		_native_world_prop_points=PackedVector2Array([_native_world_point])
		# Match in_depth_slice: props at the player's exact foot depth draw first.
		var foot:=_native_world_point.y+FOREST.FOOT_OFFSET
		_native_world_prop_split=0
		for item in village.scenery:
			if float(item[0].y)>foot:break
			_native_world_prop_split+=1
		_native_world_before_props.queue_redraw()
		_native_world_after_props.queue_redraw()
	_native_world_shield.prepare(player_shield,_native_world_point,CombatEffects.now())
	if forest_prefix and not _forest_player_split_active:
		if _native_world_player.visible:_native_world_player.clear_packet()
	else:_native_world_player.prepare(_native_world_point,true)
	_combat_profile.record("native_world_prepare",started)

func _draw_native_world_floor() -> void:
	if _native_world_owner!=null:
		var started:=_combat_profile.stamp()
		_native_world_owner.draw_ground(_native_world_floor)
		_native_world_floor_draws+=1
		_combat_profile.record("native_world_floor_draw",started)

# Exact visual inputs of the eligible native prefix. Its terrain-wall
# branch is inactive (forest or village); deployment and shield are separate
# existing packets. The key ignores real time for a closed forward exit.
func _native_background_render_key() -> Array:
	return _world_background_render_key(_native_world_point,_native_world_forest_owner!=null,false)

# Shared by native world prefixes and the civilian depth owner only when
# floor/shield/graves have their own retained packets. Terrain is excluded
# by both owners. Exact draw arguments, not a coarse time bucket.
func _world_background_render_key(player: Vector2,forest_arrival: bool,include_rifts: bool) -> Array:
	var map:=_entry_map()
	var opacity:=_entry_boundary_opacity(player)
	var key: Array=[map,opacity]
	if opacity>0.015 and map!=null:key.append(map.entry_safe_zone)
	if forest_arrival and _reaper_presentation.arrival_remaining>0.0:
		key.append(_reaper_presentation.arrival_remaining)
	else:key.append(null)
	var view:=_view_bounds()
	var zones:=_stage_exit_regions(true)
	var age:=_exit_clear_age()
	var ready:=not _stage_exit_regions().is_empty()
	var state:=ExitZone.phase(ready,age)
	var openness:=ExitZone.opening_fraction(age,ready)
	var open:=state==ExitZone.Phase.OPEN_IDLE or state==ExitZone.Phase.ENTER_REACT
	for i in zones.size():
		var region: Rect2=zones[i]
		if not ExitZone.visual_visible(region,view):continue
		var progress:=clampf(_exit_zone.elapsed/ExitZone.DWELL,0.0,1.0) if _exit_zone.active_index==i else 0.0
		var row: Array=[region,_forward_destination(i),state,ExitZone.forward_style(state,openness,progress)]
		if open:
			row.append_array([barriers.clock,progress,bodies[0],view,village.exit_label if _village_active else ""])
		key.append(row)
	if _exchange_portal_present():
		var portal_bounds: Rect2=_exit_zone.portal_geometry(EXCHANGE_PORTAL_CENTER,EXCHANGE_PORTAL_RADIUS).bounds
		if ExitZone.visual_visible(portal_bounds,view):
			var available:=_exchange_portal_available()
			var portal_state:=ExitZone.phase(available,age)
			var progress:=clampf(_exit_zone.elapsed/ExitZone.DWELL,0.0,1.0) if available and _exit_zone.active_index==zones.size() else 0.0
			# Seal/vortex/motes use the simulation clock. Labels depend on
			# observer position only once the portal is actually open.
			var portal_row: Array=[portal_bounds,portal_state,ExitZone.opening_fraction(age,available),barriers.clock,progress]
			if portal_state==ExitZone.Phase.OPEN_IDLE or portal_state==ExitZone.Phase.ENTER_REACT:
				portal_row.append(bodies[0])
			key.append(portal_row)
	if include_rifts and map!=null:key.append(map.deployment.rift_render_key(battle.clock,view))
	return key

func _draw_native_world_background() -> void:
	if _native_world_owner!=null or _native_world_forest_owner!=null:
		_native_world_background_draws+=1
		var started:=_combat_profile.stamp()
		_draw_world_background(_native_world_background,_native_world_point,_native_world_forest_owner!=null,false,not _perf_retain_native_portal)
		_combat_profile.record("native_world_background_draw",started)

func _draw_native_world_portal() -> void:
	var started:=_combat_profile.stamp()
	var deployment_map:=_entry_map()
	if deployment_map!=null:
		deployment_map.deployment.draw_rift_key(_native_world_portal,_native_world_portal_key)
		_native_world_portal_draws+=1
	_combat_profile.record("native_world_portal_draw",started)

func _draw_native_world_underlay() -> void:
	if _native_world_owner!=null:
		_draw_battle_underlay(_native_world_underlay,_native_world_fraction)

func _draw_native_world_props(after: bool) -> void:
	if _forest_player_split_active:
		_draw_forest_player_split(after)
		return
	var gate:=_native_world_owner as LordGate
	if gate==null:return
	var canvas:=_native_world_after_props if after else _native_world_before_props
	var first:=_native_world_prop_split if after else 0
	var last:=gate.scenery.size() if after else _native_world_prop_split
	for i in range(first,last):
		_draw_inline_scenery_item(canvas,gate.scenery[i],_native_world_prop_view,gate,_native_world_prop_points,_native_world_point)
	if after:gate.draw_gate(canvas,_font,_native_world_point,show_battle_debug)

var _perf_force_inline_village := false
var _perf_village_fade_delta_override:=-1.0 # Fixed replay only.
var _perf_shared_scenery_queries := true
func _sync_village_depth(delta: float) -> void:
	var eligible: bool=not get_tree().paused and not _perf_force_inline_village and _village_active and village!=null and _engine6_civilian_map() and is_instance_valid(_engine6) and village.area.combat_started and not is_instance_valid(_engine2_layer)
	if not eligible:
		if _village_depth.village!=null:
			_village_depth.clear_stage()
		return
	if _village_depth.village!=village:
		_village_depth.setup(village)
	var f:=_render_fraction()
	var player:=old_player.lerp(bodies[0],f)
	var points:=PackedVector2Array([player])
	for unit: BattalionBattle.Soldier in _engine6.records:
		if unit.hp>0.0 and unit.active:
			points.append(unit.previous.lerp(unit.position,f))
	# Original fades use get_process_delta_time; keep identical semantics.
	_village_depth.prepare(f,player,_view_bounds().grow(30.0),get_process_delta_time() if _perf_village_fade_delta_override<0.0 else _perf_village_fade_delta_override,points)

var _retained_ground := Node2D.new()
var _retained_ground_map: VillageA
var _perf_force_full_ground := false
var _retained_ground_draws := 0
var _peaceful_ground_details:=Node2D.new()
var _peaceful_ground_key: Array=[]
var _peaceful_ground_owner: VillageA
var _peaceful_ground_draws:=0
# Experimental: fixed settle samples regressed; never enable by default.
var _perf_retain_peaceful_ground:=false

func _clear_peaceful_ground_details() -> void:
	_peaceful_ground_details.hide()
	_peaceful_ground_owner=null
	_peaceful_ground_key.clear()

# Preparation and post-native handoff use the same exact detail snapshots
# as active depth rendering, without changing civilian work/cargo poses.
func _sync_peaceful_ground_details() -> void:
	var eligible: bool=_perf_retain_peaceful_ground and _engine6_selected and _village_depth.reuse_ground_details and not _perf_force_inline_village and not get_tree().paused and _retained_ground_map!=null and _engine6_civilian_map() and not is_instance_valid(_engine6)
	if not eligible:
		if _peaceful_ground_owner!=null:_clear_peaceful_ground_details()
		return
	var key:=_retained_ground_map.ground_detail_key()
	if _peaceful_ground_owner!=_retained_ground_map or key!=_peaceful_ground_key:
		_peaceful_ground_owner=_retained_ground_map
		_peaceful_ground_key=key
		_peaceful_ground_details.show()
		_peaceful_ground_details.queue_redraw()

func _draw_peaceful_ground_details() -> void:
	if _peaceful_ground_owner!=null:
		_peaceful_ground_owner.draw_ground_details(_peaceful_ground_details)
		_peaceful_ground_draws+=1

func _sync_retained_ground() -> void:
	var owner: VillageA = null
	if _village_active and village!=null and village.has_static_ground_prefix() and not _perf_force_full_ground and not is_instance_valid(_engine2_layer):
		owner = village
	if owner != _retained_ground_map:
		_retained_ground_map = owner
		_retained_ground.visible = owner!=null
		_retained_ground.queue_redraw()
	_sync_peaceful_ground_details()

func _draw_retained_ground() -> void:
	if _retained_ground_map!=null:
		_retained_ground_map.draw_ground_base(_retained_ground)
		_retained_ground_draws+=1

func _draw_field(canvas: CanvasItem = null) -> void:
	if canvas == null:
		canvas = self
	if _village_active:
		var ground_started := _combat_profile.stamp()
		if (canvas==self or canvas==_world_ground_packet) and village==_retained_ground_map and _retained_ground.visible:
			if _peaceful_ground_owner!=village or not _peaceful_ground_details.visible:
				village.draw_ground_details(canvas)
		else:
			village.draw_ground(canvas)
		_combat_profile.record("village_ground_cpu",ground_started)
		return
	if forest_start:
		if _reaper_presentation.arrival_remaining>0.0:
			forest.draw_arrival(canvas,_reaper_presentation.arrival_elapsed())
		return
	var active_stage := _entry_map()
	if active_stage != null and active_stage.background_obstacles.draw_floor(canvas):
		return
	if encounter != null or tactics != null:
		canvas.draw_rect(get_viewport_rect(), Color("#101624"))
	var field := _wall_bounds()
	if battle != null:
		canvas.draw_rect(_view_bounds(), Color("#101624"))
	canvas.draw_rect(field, Color("#151f30"))
	var special_room := _gate_campaign and stage == BattleStage.Stage.MAP_B
	if special_room:
		PassageView.draw_boss_floor(canvas, field)
	elif battle != null:
		var center := field.get_center()
		var lane_offsets := [0.0] if battle.field == BattleStage.MAP_A_FIELD else [-430.0, 0.0, 430.0]
		for offset: float in lane_offsets:
			canvas.draw_rect(Rect2(field.position.x + 150.0, center.y + offset - 96.0, field.size.x - 300.0, 192.0), Color("#19283a"))
		canvas.draw_line(Vector2(center.x, field.position.y + 80.0), Vector2(center.x, field.end.y - 80.0), Color("#364862"), 2.0)
	if not special_room:
		for x in range(80, int(field.end.x), 80):
			canvas.draw_line(Vector2(x, field.position.y), Vector2(x, field.end.y), Color("#1d2a40"))
		for y in range(160, int(field.end.y), 80):
			canvas.draw_line(Vector2(field.position.x, y), Vector2(field.end.x, y), Color("#1d2a40"))
	canvas.draw_rect(field, Color("#314764"), false, 2.0)

func _entry_boundary_opacity(player: Vector2) -> float:
	var map := _entry_map()
	if map == null or map.cleared or not _playing():
		return 0.0
	if not _entry_preparing() and not map.combat_started:
		return 0.0
	var opacity:=map.entry_opacity(player)*_reaper_presentation.hud_alpha()
	return opacity if opacity>0.015 else 0.0

# Render the exact activation rectangle, under units, without tinting the interior.
func _draw_entry_boundary(player: Vector2, canvas: CanvasItem = null) -> void:
	if canvas == null:
		canvas = self
	var opacity:=_entry_boundary_opacity(player)
	if opacity<=0.015:return
	var zone := _entry_map().entry_safe_zone
	var points := PackedVector2Array([zone.position, Vector2(zone.end.x, zone.position.y), zone.end,
		Vector2(zone.position.x, zone.end.y), zone.position])
	# Broad faint feathering plus a narrow readable core; no opaque fence or filled rectangle.
	for width in [28.0, 16.0, 8.0]:
		canvas.draw_polyline(points, Color(0.48, 0.32, 0.70, opacity * (0.025 if width > 20.0 else 0.045)), width, true)
	canvas.draw_polyline(points, Color(0.76, 0.63, 0.90, opacity * 0.42), 3.0, true)
	canvas.draw_polyline(points, Color(0.91, 0.83, 1.0, opacity * 0.74), 1.0, true)

func _draw_native_navigation(id: int, center: Vector2) -> void:
	if not is_instance_valid(_engine6) or not _engine6.host.has_method("campaign_navigation_debug"):return
	var row: Array=_engine6.host.call("campaign_navigation_debug",id)
	if row.is_empty():return
	var goal_color:=Color("#edc480")
	var route_color:=Color("#67d6f2")
	var label:="HOLD"
	if row[0]:
		var goal: Vector2=row[1]
		var next: Vector2=row[2]
		_hud_motion.draw_line(center,goal,Color(goal_color,0.4),1.0,true)
		_hud_motion.draw_circle(goal,5.0,goal_color,false,1.5,true)
		_hud_motion.draw_line(center,next,route_color,1.5,true)
		_hud_motion.draw_circle(next,4.0,route_color,true,-1.0,true)
		label="DETOUR" if not next.is_equal_approx(goal) else "DIRECT"
	if row[3]:
		_hud_motion.draw_circle(row[4],5.0,Color("#ff8b7a"),false,2.0,true)
		label+=" / CONTACT"
	_hud_motion.draw_string(_font,center+Vector2(22,-23),label,HORIZONTAL_ALIGNMENT_LEFT,-1,14,route_color)

func _draw_navigation_debug(soldier: BattalionBattle.Soldier, center: Vector2) -> void:
	var travel := soldier.travel
	var clock := battle.clock
	if clock - travel.checked_at > 0.25:
		return
	var goal_color := Color("#edc480")
	var route_color := Color("#67d6f2")
	draw_line(center, travel.destination, Color(goal_color, 0.4), 1.0, true)
	draw_circle(travel.destination, 5.0, goal_color, false, 1.5, true)
	var start := center
	for point in travel.path:
		draw_line(start, point, route_color, 1.5, true)
		start = point
	if travel.next_step != soldier.position:
		draw_circle(travel.next_step, 4.0, route_color, true, -1.0, true)
	if clock - travel.contact_at < 0.65:
		draw_circle(travel.contact, 5.0, Color("#ff8b7a"), false, 2.0, true)
	var label := str(FormationCover.RouteState.keys()[travel.route_state])
	if travel.progress_at != -INF:
		label += " %.2fs" % (clock - travel.progress_at)
	draw_string(_font, center + Vector2(22.0, -23.0), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, route_color)

var _lord_visual: Node2D
var _lord_tick_layers: Array[Node2D] = []
var _lord_beam_segments: Array[Node2D] = []
var _lord_beam_split_active := false
var _lord_layer_owner := 0
var _lord_layer_clock := -INF
var _lord_layer_phase := 0
var _lord_layer_hp := -INF
var _lord_layer_draws := 0
var _perf_retain_lord_sigil:=true
var _lord_sigil_spokes: Node2D
var _lord_sigil_effects: Node2D
var _lord_sigil_enabled:=false
var _lord_sigil_key: Array=[]
var _lord_sigil_effect_key: Array=[]
var _lord_cue_key: Array=[]
var _lord_sigil_draws:=0
var _lord_sigil_effect_draws:=0
var _lord_cue_draws:=0

func _draw_lord_sigil_part(part: int) -> void:
	if not _lord_sigil_enabled or not field_boss is LORD_DUEL.LordMage:return
	var canvas:=_lord_sigil_spokes if part==1 else _lord_sigil_effects
	var started:=_combat_profile.stamp()
	field_boss.draw_retained_ring(canvas,barriers.clock,part)
	if part==1:_lord_sigil_draws+=1
	else:_lord_sigil_effect_draws+=1
	_combat_profile.record("lord_layer_draw_cpu",started)

func _sync_lord_sigil(layer: Node2D,enabled: bool,owner_changed: bool) -> bool:
	var use_packet:=enabled and _perf_retain_lord_sigil
	var changed:=use_packet!=_lord_sigil_enabled or owner_changed
	if changed:
		_lord_sigil_enabled=use_packet
		_lord_sigil_key.clear()
		_lord_sigil_effect_key.clear()
	if not use_packet:
		_lord_sigil_spokes.hide()
		_lord_sigil_effects.hide()
		return changed
	var key: Array=field_boss.retained_ring_key(barriers.clock)
	var phase_one: bool=field_boss.phase==1
	_lord_sigil_spokes.visible=phase_one
	if phase_one:
		_lord_sigil_spokes.rotation=barriers.clock*0.55
	if changed or key!=_lord_sigil_key:
		_lord_sigil_key=key
		layer.queue_redraw()
		if phase_one:_lord_sigil_spokes.queue_redraw()
	var effect_key: Array=field_boss.retained_ring_effect_key(barriers.clock)
	_lord_sigil_effects.visible=not effect_key.is_empty()
	if effect_key!=_lord_sigil_effect_key:
		_lord_sigil_effect_key=effect_key
		if _lord_sigil_effects.visible:_lord_sigil_effects.queue_redraw()
	return changed

var _perf_retain_lord_overlay:=true
var _lord_shield_base: Node2D
var _lord_marker: Node2D
var _lord_shield_key: Array=[]
var _lord_marker_key: Array=[]
var _lord_effects_live:=false
var _lord_overlay_retained:=false
var _lord_overlay_point:=Vector2.ZERO
var _lord_overlay_now:=0.0
var _lord_shield_draws:=0
var _lord_marker_draws:=0

func _draw_lord_shield_base() -> void:
	if _lord_overlay_retained and field_boss is LORD_DUEL.LordMage and not _lord_shield_key.is_empty():
		var shield: PlayerShield=field_boss.personal_shield.shield
		var started:=_combat_profile.stamp()
		shield.draw_base(_lord_shield_base,Vector2.ZERO,float(_lord_shield_key[4]))
		_lord_shield_draws+=1
		_combat_profile.record("lord_shield_base_cpu",started)

func _draw_lord_marker() -> void:
	if _lord_overlay_retained and field_boss is LORD_DUEL.LordMage and not _lord_marker_key.is_empty():
		var started:=_combat_profile.stamp()
		field_boss.draw_attack_marker(_lord_marker,Vector2.ZERO,bool(_lord_marker_key[2]))
		_lord_marker_draws+=1
		_combat_profile.record("lord_marker_cpu",started)

func _sync_lord_overlay(point: Vector2) -> void:
	var owner: int=field_boss.get_instance_id()
	var enabled:=_perf_retain_lord_overlay and not _perf_force_full_lord_draw
	if enabled!=_lord_overlay_retained:
		_lord_overlay_retained=enabled
		_lord_shield_key.clear()
		_lord_marker_key.clear()
		_lord_visual.queue_redraw()
	if not enabled:
		_lord_shield_base.hide()
		_lord_marker.hide()
		_lord_visual.queue_redraw()
		return
	var now:=CombatEffects.now()
	var alive_visual: bool=field_boss.hp>0.0 or barriers.clock-field_boss.defeated_at<1.2
	var shield: PlayerShield=field_boss.personal_shield.shield
	var fade:=shield.base_fade(now) if alive_visual else 0.0
	var key: Array=[owner,shield.radius,shield.ink,shield.enhanced,fade]
	_lord_shield_base.visible=fade>0.0
	_lord_shield_base.position=point+field_boss.BODY_OFFSET
	if key!=_lord_shield_key:
		_lord_shield_key=key
		_lord_shield_base.queue_redraw()
	var detailed: bool=show_battle_debug or get_global_mouse_position().distance_to(point+field_boss.BODY_OFFSET)<=field_boss.attack_radius()+4.0 or (_arcane_lock_target==field_boss and barriers.clock<_arcane_lock_until)
	var marker_key: Array=[owner,field_boss.hp>0.0,detailed]
	_lord_marker.visible=field_boss.hp>0.0
	_lord_marker.position=point
	if marker_key!=_lord_marker_key:
		_lord_marker_key=marker_key
		_lord_marker.queue_redraw()
	var live:=alive_visual and shield.has_visual_effects(now)
	_lord_overlay_point=point
	_lord_overlay_now=now
	if live or _lord_effects_live:_lord_visual.queue_redraw()
	_lord_effects_live=live
var _perf_force_full_lord_draw := false
const ConvergenceWarning = preload("res://battlefield/encounters/convergence_warning.gd")
var _convergence_warning: ConvergenceWarning
const BladeWarning = preload("res://battlefield/encounters/blade_warning.gd")
var _blade_warning: BladeWarning
const LordPresentation = preload("res://battlefield/encounters/lord_mage_presentation.gd")
var _lord_presentation: LordPresentation
var _lord_palette_field: BulletField

var _damage_draw_active:=false

func _draw_damage_visual() -> void:
	var started := _combat_profile.stamp()
	_draw_damage_visual_impl()
	_combat_profile.record("damage_draw_cpu",started)

func _draw_damage_visual_impl() -> void:
	if not stress:
		damage_numbers.draw(_damage_visual, _font, _view_bounds(), CombatEffects.now())

func _draw_lord_visual() -> void:
	var started:=_combat_profile.stamp()
	if field_boss is LORD_DUEL.LordMage:
		var point := field_boss.previous.lerp(field_boss.position, _render_fraction())
		var shield_started:=_combat_profile.stamp()
		if _lord_overlay_retained and not _perf_force_full_lord_draw:
			if _lord_effects_live:
				field_boss.personal_shield.shield.draw_effects(_lord_visual,_lord_overlay_point+field_boss.BODY_OFFSET,_lord_overlay_now)
		else:
			if _perf_force_full_lord_draw:
				field_boss.draw_lord(_lord_visual, point, barriers.clock)
			else:
				field_boss.draw_lord_shield(_lord_visual, point, barriers.clock)
		_combat_profile.record("lord_shield_cpu",shield_started)
		if not _lord_overlay_retained or _perf_force_full_lord_draw:
			var marker_started:=_combat_profile.stamp()
			var hover := get_global_mouse_position().distance_to(point + field_boss.BODY_OFFSET) <= field_boss.attack_radius() + 4.0
			field_boss.draw_attack_marker(_lord_visual, point, show_battle_debug or hover or (_arcane_lock_target == field_boss and barriers.clock < _arcane_lock_until))
			_combat_profile.record("lord_marker_cpu",marker_started)
	_combat_profile.record("lord_draw_cpu",started)

# World-locked effects keep world coordinates. Actor-local commands use the
# same interpolated position each render, without rebuilding tick geometry.
func _draw_lord_tick_layer(index: int) -> void:
	if not (field_boss is LORD_DUEL.LordMage) or _perf_force_full_lord_draw:
		return
	var started := _combat_profile.stamp()
	if index==LORD_DUEL.LordMage.VisualLayer.RING and _lord_sigil_enabled:
		field_boss.draw_retained_ring(_lord_tick_layers[index],barriers.clock,0)
	elif index!=LORD_DUEL.LordMage.VisualLayer.BEAM or not field_boss.split_beam_visuals:
		field_boss.draw_lord_layer(_lord_tick_layers[index],Vector2.ZERO,barriers.clock,index)
	if index==LORD_DUEL.LordMage.VisualLayer.CUE:_lord_cue_draws+=1
	_lord_layer_draws+=1
	_combat_profile.record("lord_layer_draw_cpu",started)

func _draw_lord_beam_segment(index: int) -> void:
	if not field_boss is LORD_DUEL.LordMage or not field_boss.split_beam_visuals or _perf_force_full_lord_draw:
		return
	var started:=_combat_profile.stamp()
	field_boss.draw_beam_segment(_lord_beam_segments[index],index,barriers.clock)
	_combat_profile.record("lord_layer_draw_cpu",started)

func _sync_lord_beam_segments(layer: Node2D, enabled: bool, dirty: bool) -> bool:
	var changed:=enabled!=_lord_beam_split_active
	if not changed and (not dirty or not enabled):
		return false
	_lord_beam_split_active=enabled
	var count: int=field_boss._beam_draw_segments.size() if enabled else 0
	while _lord_beam_segments.size()<count:
		var index:=_lord_beam_segments.size()
		var child:=Node2D.new()
		child.name="BeamSegment%d"%index
		child.physics_interpolation_mode=Node.PHYSICS_INTERPOLATION_MODE_OFF
		layer.add_child(child)
		child.draw.connect(_draw_lord_beam_segment.bind(index))
		_lord_beam_segments.append(child)
	for i in _lord_beam_segments.size():
		var child:=_lord_beam_segments[i]
		var live:=i<count
		var was_visible:=child.visible
		child.visible=live
		if live and (dirty or changed or not was_visible):
			child.queue_redraw()
	return changed

# All gameplay writes to the boss's pattern/layer state are completed in
# physics before _process. Keep only the local interpolation work between
# those updates; direct diagnostic refreshes always run the complete path.
var _perf_reuse_lord_layer_plan:=false
var _lord_layer_epoch:=0
var _lord_plan_epoch:=-1
var _lord_plan_flags:=-1
var _lord_plan_local: Array[Node2D]=[]
var _lord_plan_rebuilds:=0
var _lord_plan_reuses:=0

func _sync_lord_tick_layers(point: Vector2,from_process:=false) -> void:
	var owner := field_boss.get_instance_id()
	var owner_changed:=owner!=_lord_layer_owner
	var dirty: bool = owner_changed or barriers.clock!=_lord_layer_clock or field_boss.phase!=_lord_layer_phase or field_boss.hp!=_lord_layer_hp
	var cache:=from_process and _perf_reuse_lord_layer_plan
	var flags:=int(_perf_force_full_lord_draw)|int(_perf_retain_lord_sigil)<<1|int(field_boss.split_beam_visuals)<<2
	if cache and not dirty and _lord_plan_epoch==_lord_layer_epoch and _lord_plan_flags==flags:
		for layer in _lord_plan_local:
			if layer.position!=point:layer.position=point
		_lord_plan_reuses+=1
		return
	_lord_plan_epoch=_lord_layer_epoch if cache else -1
	_lord_plan_flags=flags
	_lord_plan_local.clear()
	_lord_plan_rebuilds+=1
	_lord_layer_owner=owner
	_lord_layer_clock=barriers.clock
	_lord_layer_phase=field_boss.phase
	_lord_layer_hp=field_boss.hp
	for index in _lord_tick_layers.size():
		var layer := _lord_tick_layers[index]
		var enabled: bool=not _perf_force_full_lord_draw and field_boss.visual_layer_active(index,barriers.clock)
		var was_visible := layer.visible
		layer.visible=enabled
		if index==LORD_DUEL.LordMage.VisualLayer.BEAM and (_lord_beam_split_active or (enabled and field_boss.split_beam_visuals)):
			var split_changed:=_sync_lord_beam_segments(layer,enabled and field_boss.split_beam_visuals,dirty or not was_visible)
			if enabled and split_changed:layer.queue_redraw()
		if index==LORD_DUEL.LordMage.VisualLayer.RING:
			var changed:=_sync_lord_sigil(layer,enabled,owner_changed)
			if enabled and changed:layer.queue_redraw()
		if enabled:
			var local: bool=field_boss.visual_layer_is_local(index)
			layer.position=point if local else Vector2.ZERO
			if cache and local:_lord_plan_local.append(layer)
			if index==LORD_DUEL.LordMage.VisualLayer.RING and _lord_sigil_enabled:continue
			if index==LORD_DUEL.LordMage.VisualLayer.CUE and _perf_retain_lord_sigil:
				var key: Array=field_boss.retained_cue_key(barriers.clock)
				if owner_changed or not was_visible or key!=_lord_cue_key:
					_lord_cue_key=key
					layer.queue_redraw()
				continue
			if dirty or not was_visible:
				layer.queue_redraw()

var _perf_force_warning_sync:=false
var _warning_clock:=-INF
var _warning_owner:=0
var _warning_phase:=0
var _warning_syncs:=0

func _refresh_lord_visual(delta := 0.0,from_process:=false) -> void:
	if _lord_visual == null:
		_lord_visual = Node2D.new()
		_lord_visual.name = "LordVisual"
		WorldLayers.apply(_lord_visual,WorldLayers.AIR_EFFECTS)
		add_child(_lord_visual)
		_lord_visual.draw.connect(_draw_lord_visual)
		# The original command order is retained behind the shield/marker
		# canvas. Existing warning and awakening shader children keep Z order.
		for index in LORD_DUEL.LordMage.VisualLayer.size():
			var layer := Node2D.new()
			layer.name="TickVisual%d"%index
			layer.show_behind_parent=true
			_lord_visual.add_child(layer)
			match index:
				LORD_DUEL.LordMage.VisualLayer.PATTERN, LORD_DUEL.LordMage.VisualLayer.RING, LORD_DUEL.LordMage.VisualLayer.CUE:
					WorldLayers.apply(layer,WorldLayers.WARNINGS)
				LORD_DUEL.LordMage.VisualLayer.BODY:
					WorldLayers.apply(layer,WorldLayers.NATIVE_ACTORS)
				LORD_DUEL.LordMage.VisualLayer.BEAM:
					WorldLayers.apply(layer,WorldLayers.PROJECTILES)
			layer.draw.connect(_draw_lord_tick_layer.bind(index))
			layer.hide()
			_lord_tick_layers.append(layer)
		var ring_layer:=_lord_tick_layers[LORD_DUEL.LordMage.VisualLayer.RING]
		_lord_sigil_spokes=Node2D.new()
		_lord_sigil_spokes.physics_interpolation_mode=Node.PHYSICS_INTERPOLATION_MODE_OFF
		ring_layer.add_child(_lord_sigil_spokes)
		_lord_sigil_spokes.draw.connect(_draw_lord_sigil_part.bind(1))
		_lord_sigil_spokes.hide()
		_lord_sigil_effects=Node2D.new()
		_lord_sigil_effects.physics_interpolation_mode=Node.PHYSICS_INTERPOLATION_MODE_OFF
		ring_layer.add_child(_lord_sigil_effects)
		_lord_sigil_effects.draw.connect(_draw_lord_sigil_part.bind(2))
		_lord_sigil_effects.hide()
		_lord_shield_base=Node2D.new()
		_lord_shield_base.physics_interpolation_mode=Node.PHYSICS_INTERPOLATION_MODE_OFF
		_lord_shield_base.name="RetainedShieldBase"
		_lord_shield_base.show_behind_parent=true
		_lord_visual.add_child(_lord_shield_base)
		WorldLayers.apply(_lord_shield_base,WorldLayers.GROUND_SKILLS)
		_lord_shield_base.draw.connect(_draw_lord_shield_base)
		_lord_shield_base.hide()
		_lord_marker=Node2D.new()
		_lord_marker.physics_interpolation_mode=Node.PHYSICS_INTERPOLATION_MODE_OFF
		_lord_marker.name="RetainedAttackMarker"
		_lord_visual.add_child(_lord_marker)
		_lord_marker.draw.connect(_draw_lord_marker)
		_lord_marker.hide()
		_convergence_warning = ConvergenceWarning.new()
		_convergence_warning.name = "ConvergenceWarnings"
		_lord_visual.add_child(_convergence_warning)
		_blade_warning = BladeWarning.new()
		_blade_warning.name = "RoyalBladeWarnings"
		_lord_visual.add_child(_blade_warning)
		_lord_presentation = LordPresentation.new()
		_lord_presentation.name = "RoyalAwakening"
		_lord_visual.add_child(_lord_presentation)
	_lord_visual.visible = field_boss is LORD_DUEL.LordMage
	if _lord_visual.visible:
		# The warning mesh transforms and progress use discrete combat time.
		# Between physics ticks the original arguments are identical. Keep
		# drawing the same meshes and update only when those data can change.
		var owner:=field_boss.get_instance_id()
		if _perf_force_warning_sync or owner!=_warning_owner or barriers.clock!=_warning_clock or field_boss.phase!=_warning_phase:
			var warning_started:=_combat_profile.stamp()
			_warning_owner=owner
			_warning_clock=barriers.clock
			_warning_phase=field_boss.phase
			_convergence_warning.sync(owner,field_boss.convergence_queue,barriers.clock,field_boss.phase==2)
			_blade_warning.sync(field_boss.blades.queue,field_boss.blades.releases,barriers.clock,field_boss.phase==2)
			_warning_syncs+=1
			_combat_profile.record("lord_warning_sync",warning_started)
		var point := field_boss.previous.lerp(field_boss.position,_render_fraction())
		_sync_lord_tick_layers(point,from_process)
		_sync_lord_overlay(point)
		if player_hp>0.0:
			_lord_presentation.sync(field_boss,point,barriers.clock,delta)
		else:
			_lord_presentation.clear()
	elif _warning_owner!=0:
		_lord_overlay_retained=false
		_lord_effects_live=false
		_lord_shield_key.clear()
		_lord_marker_key.clear()
		_lord_shield_base.hide()
		_lord_marker.hide()
		_lord_visual.queue_redraw()
		_lord_layer_owner=0
		_lord_plan_epoch=-1
		_lord_plan_local.clear()
		_warning_owner=0
		_warning_clock=-INF
		_convergence_warning.clear()
		_blade_warning.clear()
		_lord_presentation.clear()
	if _lord_palette_field!=bullets:
		if is_instance_valid(_lord_palette_field):
			_lord_palette_field.set_lord_phase_two(false)
		_lord_palette_field = bullets
	if is_instance_valid(bullets):
		bullets.set_lord_phase_two(field_boss is LORD_DUEL.LordMage and field_boss.phase==2 and field_boss.hp>0.0)

func _configure_campaign_paths() -> void:
	if battle == null:
		return
	battle.wards.enabled = false
	battle.rear_safety.reuse_point_queries = true
	battle.distribute_plans = true
	# Enable validated result-preserving AI paths; explicit A/B switches remain.
	battle.set_crowd_spacing(_crowd_spacing_preview and _group_preview_allowed())
	battle.individual.use_group_ai=_group_ai_preview and _group_preview_allowed()
	battle.individual.group_fire_stagger=_group_fire_preview and _group_preview_allowed()
	battle.individual.use_group_movement=_group_movement_preview and _group_preview_allowed()
	battle.use_campaign_native_motion=_native_motion_preview and _group_preview_allowed()
	battle.rear_safety.use_group_pressure_clear=battle.individual.use_group_movement
	battle.individual.begin_group_phase(-1)
	var profile_queries := _campaign_profile and _campaign_profile_mode in ["exact_queries","shared_queries"]
	var fast_ai := not stress and (not _profile_fixture or _war_mode=="campaign_current") and (not _campaign_profile or profile_queries or _campaign_profile_mode in ["optimized","ai","safe","batch","roster","roster_batch","gpu_instances","shared_roster","director_campaign","director_execution","director_resident","director_native_melee"])
	var director_available:=ClassDB.class_has_method("BulletSimulation","campaign_director_plan")
	battle.director.enabled = not stress and not _profile_fixture and _campaign_director_selected and director_available and not _courtyard_core_play
	battle.director.execution_enabled=battle.director.enabled and ClassDB.class_has_method("BulletSimulation","campaign_director_integrate") and _director_execution_selected and "--no-director-execution" not in OS.get_cmdline_user_args()
	battle.director.resident_enabled=battle.director.execution_enabled and _director_resident_selected and ClassDB.class_exists("CampaignResidentWorld")
	battle.director_melee.enabled=battle.director.execution_enabled and _director_melee_selected and ClassDB.class_exists("CampaignMeleeWorld")
	battle.director.flow_enabled="--no-director-flow" not in OS.get_cmdline_user_args()
	battle.director.spacing_enabled="--no-director-spacing" not in OS.get_cmdline_user_args()
	battle.director.batch_enabled="--no-director-batch" not in OS.get_cmdline_user_args()
	if _campaign_director_selected and not director_available:
		push_warning("Central director unavailable; restart Godot after updating the native DLL.")
	if not battle.director.enabled:
		battle.director.clear()
		battle.director_melee.clear()
	battle.campaign_fast_paths = fast_ai or battle.director.enabled
	battle.campaign_shared_roster = _campaign_profile and _campaign_profile_mode == "shared_roster"
	battle.skeleton_exact_skips = fast_ai and "--no-skeleton-exact" not in OS.get_cmdline_user_args()
	battle.skeleton_approaches.group_posts = fast_ai and "--skeleton-group-posts" in OS.get_cmdline_user_args()
	battle.skeleton_approaches.exact_skips = battle.skeleton_exact_skips
	if battle.cover != null:
		battle.cover.use_empty_query_skip = battle.skeleton_exact_skips
		battle.cover.use_group_open_navigation = battle.individual.use_group_movement
		battle.cover.use_shared_navigation = fast_ai
		battle.cover.campaign_fast_geometry = fast_ai
	# Only the individually verified geometry and ordered live target
	# traversal are enabled in the normal campaign. Other experiments
	# require explicit profile modes.
	if _campaign_profile:
		battle.individual.use_target_grid = profile_queries
		battle.individual.target_grid.share_cell_queries = _campaign_profile_mode == "shared_queries"
		battle.individual.use_role_index = _campaign_profile_mode in ["optimized","ai"]
		battle.individual.use_local_query_reuse = _campaign_profile_mode in ["optimized","ai"]
		use_batched_troop_bodies = _campaign_profile_mode in ["batch","roster_batch","gpu_instances"] or _campaign_render_batch_selected
		use_ordered_troop_triangles = use_batched_troop_bodies
		_troop_bodies.prepare_shared_atlas(use_batched_troop_bodies)
	elif not _profile_fixture:
		use_batched_troop_bodies=_campaign_render_batch_selected
		use_ordered_troop_triangles=use_batched_troop_bodies
		_troop_bodies.prepare_shared_atlas(use_batched_troop_bodies)
	_campaign_snapshot_tick = -1

func _campaign_cache_enabled() -> bool:
	return not is_instance_valid(_engine6) and battle != null and not stress and not _profile_fixture and not get_tree().paused and (not _campaign_profile or _campaign_render_batch_selected or _campaign_profile_mode in ["optimized","render","roster","roster_batch","gpu_instances","shared_roster","exact_queries","shared_queries"])

func _campaign_pose_cache_enabled() -> bool:
	return (not _profile_fixture and _campaign_render_batch_selected) or (_campaign_profile and _campaign_profile_mode in ["optimized","render","gpu_instances"])

func _build_campaign_snapshot() -> void:
	var started := _combat_profile.stamp()
	_campaign_snapshot_battle = battle
	_campaign_snapshot_tick = Engine.get_physics_frames()
	_campaign_snapshot_clock = battle.clock
	_campaign_snapshot_units.clear()
	_campaign_snapshot_flags.clear()
	_campaign_snapshot_previous.clear()
	_campaign_snapshot_current.clear()
	_campaign_snapshot_aims.clear()
	_campaign_snapshot_poses.clear()
	var cache_poses := _campaign_pose_cache_enabled()
	var now := CombatEffects.now() if cache_poses else 0.0
	# Preserve giant-first and original squad/member order. No depth sorting
	# until interpolation, so units crossing scenery boundaries stay exact.
	for pass_index in 2:
		for squad in battle.squads:
			var giant := squad.role == BattalionBattle.Role.GIANT_SKELETON
			if giant != (pass_index == 0):
				continue
			var traveler := squad.role == BattalionBattle.Role.TRAVELER
			var draw_troops := not traveler and (squad.count > 0 or BattalionBattle.is_skeleton_melee(squad.role))
			if draw_troops and squad.state == BattalionBattle.State.AIM and squad.player_aim == null:
				_campaign_snapshot_aims.append(squad)
			for soldier in squad.soldiers:
				if soldier.deployment_pending:
					continue
				var alive := soldier.hp > 0.0
				if not alive and (soldier.skeleton == null or not soldier.active or battle.clock-soldier.last_damage_at >= SkeletonInfantry.FALL_TIME):
					continue
				var occludes := alive and (soldier.active or soldier.undead or traveler)
				if not draw_troops and not occludes:
					continue
				var heals := draw_troops and squad.role == BattalionBattle.Role.CLERIC and TroopPose.has_heal_beam(soldier,battle.clock)
				var rises := alive and not soldier.active and soldier.undead
				var flags := int(draw_troops) | (int(occludes)<<1) | (int(heals)<<2) | (int(giant)<<3) | (int(alive)<<4) | (int(rises)<<5)
				_campaign_snapshot_units.append(soldier)
				_campaign_snapshot_flags.append(flags)
				_campaign_snapshot_previous.append(soldier.previous if alive else soldier.position)
				_campaign_snapshot_current.append(soldier.position)
				# These roles' effect-free body transforms depend only on
				# tick state and translation. Other roles/effects use legacy.
				if cache_poses and draw_troops and squad.role in [BattalionBattle.Role.SKELETON,BattalionBattle.Role.SHIELD,BattalionBattle.Role.RANGED] and _troop_bodies.eligible(soldier,battle.clock,now):
					var packet := TroopPose.capture_plain_body(squad,soldier,Vector2.ZERO,battle.clock,now)
					if packet.size() == 5:
						_campaign_snapshot_poses[soldier] = packet
	_campaign_snapshot_builds += 1
	_combat_profile.record("campaign_snapshot_build",started)

func _fill_campaign_snapshot(frame: TroopDrawFrame, fraction: float, depths: Array[float], gather_occluders: bool, view: Rect2, giant_view: Rect2) -> void:
	var new_tick := _campaign_snapshot_tick != Engine.get_physics_frames() and not (_campaign_profile and _campaign_profile_frozen)
	if _campaign_snapshot_battle != battle or new_tick or _campaign_snapshot_clock != battle.clock:
		_build_campaign_snapshot()
	else:
		_campaign_snapshot_hits += 1
	for squad in _campaign_snapshot_aims:
		frame.slices[depths.bsearch(squad.center.y+FOREST.FOOT_OFFSET,false)].aim_squads.append(squad)
	var visible_risers := 0
	for index in _campaign_snapshot_units.size():
		var flags := _campaign_snapshot_flags[index]
		var point := _campaign_snapshot_previous[index].lerp(_campaign_snapshot_current[index],fraction)
		if gather_occluders and (flags & 2):
			frame.occluders.append(point)
		if not (flags & 1):
			continue
		var on_screen := (giant_view if (flags & 8) else view).has_point(point)
		if not on_screen and not (flags & 4):
			continue
		var unit := _campaign_snapshot_units[index]
		var layer := frame.slices[depths.bsearch(point.y+FOREST.FOOT_OFFSET,false)]
		if flags & 4:
			layer.healers.append(unit)
			layer.healer_points.append(point)
		if on_screen:
			if _campaign_profile:
				_campaign_visible += 1
				if flags & 16:
					_campaign_visible_alive += 1
			layer.soldiers.append(unit)
			layer.points.append(point)
			if flags & 32:
				var progress := clampf(1.0-(unit.rise_until-battle.clock)/SkeletonInfantry.RISE_TIME,0.0,1.0)
				if not unit.player_raised:
					layer.rise_markers.append(Vector3(point.x,point.y,progress))
				visible_risers += 1
	if visible_risers > 0:
		for layer in frame.slices:
			layer.visible_risers = visible_risers

func _draw() -> void:
	if _reaper_corridor!=null:
		var player:=old_player.lerp(bodies[0],_render_fraction())
		_reaper_corridor.draw_floor(self,_view_bounds(),barriers.clock)
		_reaper_corridor.draw_gate(self,barriers.clock,get_global_mouse_position())
		combat_fx.draw_trail(self,player,player_velocity.length(),PLAYER_COLOR)
		_draw_player(player)
		_reaper_corridor.background_obstacles.draw_foreground(self,_view_bounds(),show_battle_debug)
		return
	var draw_started := _combat_profile.stamp()
	if _campaign_profile:
		_campaign_visible = 0
		_campaign_visible_alive = 0
		_campaign_drawn = 0
	_troop_bodies.use_ordered_triangles = use_ordered_troop_triangles
	_troop_bodies.use_retained_instances = _campaign_profile and _campaign_profile_mode == "gpu_instances"
	_troop_bodies.use_atlas_shader = _troop_bodies.use_retained_instances or (use_batched_troop_bodies and not use_ordered_troop_triangles and (not _profile_fixture or _war_mode != "mesh"))
	_troop_bodies.prepare_material(self)
	_troop_bodies.begin_frame()
	_troop_health.begin_frame()
	TroopPose.retained_skeleton_pose = use_retained_troop_packets
	TroopPose.retained_skeleton_mesh = use_retained_troop_mesh
	var split_draw: bool = is_instance_valid(_engine2_layer) and _engine2_layer._prepared
	if not split_draw:
		spells.resurrection_fx.begin_draw()
	var fraction: float = _engine2_layer.fraction if split_draw else _render_fraction()
	if _troop_bodies.use_retained_instances:
		_troop_bodies.set_interpolation_fraction(fraction)
	var player: Vector2 = _engine2_layer.player if split_draw else old_player.lerp(bodies[0], fraction)
	var retained_village: bool=_village_depth.visible and _village_depth.village==village
	var retained_native_world: bool=_native_world_prefix.visible and _native_world_owner!=null and _native_world_owner==village
	var retained_forest_background: bool=_native_world_prefix.visible and forest_start and _native_world_forest_owner!=null and _native_world_forest_owner==forest
	if not is_instance_valid(_engine6) and not split_draw and not retained_village and not retained_native_world and not retained_forest_background:
		_draw_world_background(self,player)
	var boss := old_boss.lerp(bodies[1], fraction)
	if tactics != null:
		TacticalView.draw_world(self, tactics, player, barriers.clock, _font)
	elif encounter != null:
		_draw_encounter()
	elif battle != null:
		var soldier := _inspected_target as BattalionBattle.Soldier
		if not split_draw and not retained_village and not retained_native_world:
			_draw_battle_underlay(self,fraction)
			if forest_start:
				if not _forest_player_split_active:_draw_forest_actors(fraction, player)
			elif _village_active:
				_draw_village_actors(fraction, player)
			elif not _engine2_no_troops:
				_draw_battalions(fraction, player)
		_draw_priest_self_revive_timers(self)
		_draw_field_counter()
		_draw_field_objectives(fraction)
		if show_battle_debug and soldier != null and not is_instance_valid(_engine6):
			_draw_navigation_debug(soldier, soldier.previous.lerp(soldier.position, fraction))
		if field_boss != null and barriers.clock < field_boss.stun_until:
			BattleSpells.draw_stun(self, field_boss.position, barriers.clock)
	else:
		if boss_aim != Vector2.ZERO:
			draw_line(boss, boss + boss_aim * 1350.0, Color(1, 0.3, 0.42, 0.28), 2.0, true)
		draw_circle(boss, BODY_RADIUS, ENEMY_COLOR, true, -1.0, true)
	combat_fx.draw_trail(self, player, player_velocity.length(), PLAYER_COLOR)
	dash.draw(self, barriers.clock)
	if dash.remaining > 0.0 or dash.grace_remaining>0.0:
		var protection_alpha:=1.0 if dash.remaining>0.0 else clampf(dash.grace_remaining/FlightDash.END_GRACE,0.0,1.0)
		draw_circle(player, 32.0, Color("#a2f3ff",0.13*protection_alpha),true,-1,true)
		draw_arc(player, 30.0,0.0,TAU,32,Color("#c5f8ff",0.85*protection_alpha),2.0,true)
	player_pose.draw_dash_echoes(self, player, dash, barriers.clock)
	if not (forest_start or _village_active):
		_draw_player(player)
	player_support.draw_on(self, player, 36.0, barriers.clock)
	if not is_instance_valid(_engine6):_draw_support_casts()
	if spells.hp > 0.0 and player_shield.protects(player, spells.point):
		PlayerShield.draw_protected(self, spells.point)
	spells.draw_world(self, barriers.clock,not is_instance_valid(_engine6))
	for circle in circles:
		var origin := Vector2(circle.x, circle.y)
		draw_arc(origin, 17, 0, TAU, 20, PLAYER_COLOR, 2.0, true)
		draw_arc(origin, 11, 0, TAU, 8, PLAYER_COLOR, 1.0, true)
	for wall in barriers.walls:
		if not wall.terrain:
			_draw_wall(wall)
	if stroke != null:
		var reserved := 0.0 if focus_paid else BarrierSystem.FOCUS_COST
		var valid := barriers.can_place_path(stroke.points, _wall_bounds(), reserved)
		var color := PLAYER_COLOR if valid else ENEMY_COLOR
		if stroke.points.size() > 1:
			draw_polyline(stroke.points, color, 4.0, true)
		draw_circle(stroke.points[0], 5.0, color)
		draw_string(_font, stroke.points[-1] + Vector2(15, -12), "%.0f MP / %s HP" % [barriers.cost(stroke.length), CombatHealthView.format_amount(barriers.health(stroke.length))], HORIZONTAL_ALIGNMENT_LEFT, -1, 20, color)
	var active_stage := _entry_map()
	if active_stage != null:
		active_stage.background_obstacles.draw_foreground(self, _view_bounds(), show_battle_debug)
	_combat_profile.record("world_draw_cpu",draw_started)


# These four packets are reused across stages; no per-unit Node allocation.
func _common_ground_draw_active() -> bool:
	if not is_instance_valid(_engine6):return false
	if is_instance_valid(_engine2_layer) and _engine2_layer._prepared:return false
	if _village_depth.visible and _village_depth.village==village:return false
	if _native_world_prefix.visible and ((_native_world_owner!=null and _native_world_owner==village) or (forest_start and _native_world_forest_owner!=null and _native_world_forest_owner==forest)):return false
	return true

func _draw_common_ground() -> void:
	_common_ground_callbacks+=1
	if not _common_ground_draw_active():return
	_draw_world_background(_world_ground_packet,old_player.lerp(bodies[0],_render_fraction()))

# Empty command lists can remain retained. Clear once after the last
# active frame; all active animations keep the original cadence.
func _sync_dynamic_world_commands() -> void:
	if not _perf_retain_dynamic_commands:
		_world_skill_packet.queue_redraw()
		_world_attack_packet.queue_redraw()
		_world_impact_packet.queue_redraw()
		_dynamic_was_active.fill(true)
		return
	var clock:=barriers.clock
	var skill:=false
	if is_instance_valid(_engine6):
		skill=spells.may_draw_ground_effects(clock)
		if not skill:
			for cast_at in support_cast_at:
				if clock-cast_at<.35:
					skill=true
					break
	var attack:=lightning_aiming or weapons.may_draw(clock)
	if not attack and battle!=null and not stress:
		attack=weapons.beam.may_draw() or arcane_fx.may_draw(clock,weapons.volley) or (weapons.selected==BattleWeapons.Weapon.VOLLEY and ((_native_arcane_lock_id>0 and clock<_arcane_lock_until) or _arcane_lock_target!=null))
	var impact:=combat_fx.may_draw_impacts(CombatEffects.now()) or not barriers.breaks.is_empty()
	if not impact and not stress:
		impact=weapons.shell.may_draw(clock) or weapons.chain_fx.may_draw(clock)
	if skill or _dynamic_was_active[0]:_world_skill_packet.queue_redraw()
	if attack or _dynamic_was_active[1]:_world_attack_packet.queue_redraw()
	if impact or _dynamic_was_active[2]:_world_impact_packet.queue_redraw()
	_dynamic_was_active[0]=skill
	_dynamic_was_active[1]=attack
	_dynamic_was_active[2]=impact

func _draw_common_ground_skills() -> void:
	_dynamic_draws[0]+=1
	if not is_instance_valid(_engine6):return
	_draw_support_casts(_world_skill_packet)
	spells.draw_ground_effects(_world_skill_packet,barriers.clock)

func _draw_common_attacks() -> void:
	_dynamic_draws[1]+=1
	var canvas:=_world_attack_packet
	if lightning_aiming:
		var cursor := get_global_mouse_position()
		LightningFx.draw_reticle(canvas, cursor, BattleSpells.FIELD_RADIUS, barriers.clock,
			BattleSpells.valid_field_target(bodies[0], cursor, _wall_bounds()))
	weapons.draw(canvas, barriers.clock)
	if battle != null and not stress:
		var arcane_view := _view_bounds().grow(50.0)
		var beam_time := barriers.clock + (_render_fraction() / Engine.physics_ticks_per_second if not get_tree().paused else 0.0)
		weapons.beam.draw(canvas, beam_time, arcane_fx.draw_active_beam_portal.bind(arcane_view))
		arcane_fx.draw(canvas, barriers.clock, arcane_view, bodies[0], _attack_preview_aim(), weapons.volley, Vector2.ONE, _arcane_charge_aim, _safe_arcane_origin)
		if is_instance_valid(_engine6) and weapons.selected == BattleWeapons.Weapon.VOLLEY and _native_arcane_lock_id>0 and barriers.clock<_arcane_lock_until:
			var pose: Array = _engine6.host.campaign_unit(_native_arcane_lock_id)
			if not pose.is_empty() and pose[4]>0 and pose[5] and arcane_view.has_point(pose[1]):
				var lock_fade := clampf((_arcane_lock_until - barriers.clock) / 0.10, 0.0, 1.0)
				ArcaneVolleyFx.draw_tracking_mark(canvas,pose[1],_native_arcane_lock_radius+8.0,lock_fade)
		elif (not is_instance_valid(_engine6) or _engine6_duel_map()) and weapons.selected == BattleWeapons.Weapon.VOLLEY and _arcane_lock_target != null and _arcane_lock_target.can_be_targeted_by(0):
			var lock_fade := clampf((_arcane_lock_until - barriers.clock) / 0.10, 0.0, 1.0)
			if lock_fade > 0.0 and arcane_view.has_point(_arcane_lock_target.attack_center()):
				ArcaneVolleyFx.draw_tracking_mark(canvas, _arcane_lock_target.attack_center(), _arcane_lock_target.attack_radius() + 8.0, lock_fade)

func _draw_common_impacts() -> void:
	_dynamic_draws[2]+=1
	var canvas:=_world_impact_packet
	var view := _view_bounds()
	_draw_wall_breaks(view,canvas)
	var time := CombatEffects.now()
	if combat_fx.has_souls(time):
		combat_fx.draw_souls(canvas, time, view, old_player.lerp(bodies[0], _render_fraction()))
	combat_fx.draw_impacts(canvas, time, view)
	if not stress:
		weapons.shell.draw(canvas, barriers.clock, view.grow(75.0))
		weapons.chain_fx.draw(canvas, barriers.clock, view.grow(55.0))

func _draw_world_background(canvas: CanvasItem, player: Vector2, draw_floor := true, draw_shield:=true, draw_deployment:=true) -> void:
	if draw_floor:
		_draw_field(canvas)
	_draw_stage_exit_zones(canvas)
	_draw_entry_boundary(player,canvas)
	var deployment_map := _entry_map()
	if draw_deployment and deployment_map != null:
		deployment_map.deployment.draw(canvas,battle.clock,_view_bounds())
	for wall in barriers.walls:
		if wall.terrain and not forest_start and not _village_active:
			_draw_wall(wall,canvas)
	if draw_shield:player_shield.draw(canvas,player,CombatEffects.now())

func _draw_battle_underlay(canvas: CanvasItem, fraction: float) -> void:
	if is_instance_valid(_engine6) and not _engine6_duel_map():
		return
	_draw_graves(canvas)
	var soldier := _inspected_target as BattalionBattle.Soldier
	if soldier != null and _inspection_native_row.is_empty():
		var center := soldier.previous.lerp(soldier.position,fraction)
		TroopRangeView.draw(canvas,battle.squads[soldier.squad_index],soldier,center,battle.wards.enabled)

func _draw_engine2_background(canvas: CanvasItem, fraction: float, player: Vector2) -> void:
	_draw_world_background(canvas,player,false)
	_draw_battle_underlay(canvas,fraction)

func _draw_engine2_troop_base(canvas: CanvasItem, layer: TroopDrawSlice, player: Vector2) -> void:
	for squad in layer.aim_squads:
		var color := BattalionBattle.ALLY_COLOR if squad.team == 0 else BattalionBattle.ENEMY_COLOR
		canvas.draw_dashed_line(squad.center,squad.aiming_at,Color(color,0.35),2.0,12.0)
	if use_batched_troop_rings:
		_troop_rings.draw(canvas,0,layer.soldiers,layer.points)
	if not layer.rise_markers.is_empty():
		spells.resurrection_fx.draw_rise_layer(canvas,layer.rise_markers,layer.visible_risers,player)

func _draw_engine2_member(canvas: CanvasItem, soldier: BattalionBattle.Soldier, point: Vector2, player: Vector2, now: float) -> void:
	var squad := battle.squads[soldier.squad_index]
	var giant := squad.role == BattalionBattle.Role.GIANT_SKELETON
	var protected := squad.team == 0 and soldier.hp > 0.0 and (soldier.active or not soldier.undead) and player_shield.protects(player,point)
	if soldier.hp <= 0.0:
		var age := battle.clock-soldier.last_damage_at
		if giant:
			GiantSkeletonPose.draw_death(canvas,soldier,age)
		else:
			SkeletonPose.draw_death(canvas,soldier,age)
		return
	if not soldier.active and soldier.undead:
		if giant:
			GiantSkeletonPose.draw_rise(canvas,soldier,point,battle.clock,false)
		elif soldier.skeleton != null:
			SkeletonPose.draw_rise(canvas,soldier,point,battle.clock,false)
		else:
			var progress := clampf(1.0-(soldier.rise_until-battle.clock)/SkeletonInfantry.RISE_TIME,0.0,1.0)
			TroopPose.draw_undead_rise(canvas,squad.role,point,squad.facing,progress,false,soldier.player_raised)
		return
	if protected:
		PlayerShield.draw_protected(canvas,point)
	if soldier.victory_healed_at > battle.clock-ResurrectionFx.RECOVERY_DURATION:
		var foot := point+Vector2(0,GiantSkeletonPose.FOOT_OFFSET if giant else 10.0)
		ResurrectionFx.draw_recovery(canvas,foot,soldier.hit_radius,battle.clock-soldier.victory_healed_at)
	var color := BattalionBattle.ALLY_COLOR if squad.team == 0 else BattalionBattle.ENEMY_COLOR
	TroopPose.body_batch = null
	TroopPose.draw(canvas,squad,soldier,point,color,battle.clock,now,true,not use_batched_troop_rings)
	if soldier.slowed_until > battle.clock:
		_draw_slow_mark(point,soldier,battle.clock,canvas)

func _draw_unified_pre(canvas: CanvasItem, soldier: BattalionBattle.Soldier, point: Vector2, player: Vector2, now: float) -> void:
	var squad := battle.squads[soldier.squad_index]
	if squad.team == 0 and player_shield.protects(player,point):
		PlayerShield.draw_protected(canvas,point)
	if soldier.victory_healed_at > battle.clock-ResurrectionFx.RECOVERY_DURATION:
		ResurrectionFx.draw_recovery(canvas,point+Vector2(0,10),soldier.hit_radius,battle.clock-soldier.victory_healed_at)
	TroopPose.draw_unified_pre(canvas,squad,soldier,point,battle.clock,now,not use_batched_troop_rings)

func _draw_unified_post(canvas: CanvasItem, soldier: BattalionBattle.Soldier, point: Vector2, now: float) -> void:
	var squad := battle.squads[soldier.squad_index]
	TroopPose.body_batch = null
	TroopPose.draw_unified_post(canvas,squad,soldier,point,battle.clock,now)
	if soldier.slowed_until > battle.clock:
		_draw_slow_mark(point,soldier,battle.clock,canvas)

func _draw_engine2_troop_overlay(canvas: CanvasItem, layer: TroopDrawSlice, fraction: float, now: float, health_indices: Array[int], warnings: Array[BattalionBattle.Soldier]) -> void:
	var heal_view := _view_bounds() if not layer.healers.is_empty() else Rect2()
	for index in layer.healers.size():
		var healer := layer.healers[index]
		TroopPose.draw_heal(canvas,battle.squads[healer.squad_index],healer,layer.healer_points[index],fraction,battle.clock,now,true,heal_view)
	for index in health_indices:
		var soldier := layer.soldiers[index]
		var knight := soldier.field_role == BattalionBattle.Role.KNIGHT
		var giant := soldier.field_role == BattalionBattle.Role.GIANT_SKELETON
		var offset := GiantSkeletonPose.HEALTH_OFFSET if giant else Vector2(0,38.0 if knight else 19.0)
		var size := GiantSkeletonPose.HEALTH_SIZE if giant else (Vector2(40,4) if knight else Vector2(23,3.5))
		var ink := BattalionBattle.ALLY_COLOR if soldier.team == 0 else BattalionBattle.ENEMY_COLOR
		CombatHealthView.draw(canvas,soldier,layer.points[index]+offset,size,ink,battle.clock)
	if not warnings.is_empty():
		warnings.sort_custom(_warning_is_sooner)
		var visible_limit := 2 if field_boss != null and field_boss.aiming else 4
		for index in mini(warnings.size(),visible_limit):
			var soldier := warnings[index]
			canvas.draw_dashed_line(soldier.lead_origin,soldier.lead_aim,Color("#ffd097c8"),2.0,12.0)

func _draw_support_casts(canvas: CanvasItem = null) -> void:
	if canvas==null:canvas=self
	for skill in support_cast_at.size():
		var age := barriers.clock - support_cast_at[skill]
		if age < 0.35:
			var progress := age / 0.35
			var radius := lerpf(48.0, SupportStatus.REACH, sqrt(progress))
			canvas.draw_arc(support_centers[skill], radius, 0.0, TAU, 56, Color(SupportStatus.COLORS[skill], (1.0 - progress) * 0.9), 3.0 - progress, true)

func _draw_encounter() -> void:
	var clock := barriers.clock
	var artillery := CounterEncounter.ARTILLERY
	var artillery_hit := clampf(1.0 - (CombatEffects.now() - encounter.artillery_hit_at) / 0.35, 0.0, 1.0)
	if artillery_hit > 0.0:
		var note := "ARTILLERY HIT" if encounter.artillery_health > 0.0 else "ARTILLERY LOST"
		draw_string(_font, artillery + Vector2(-65, -43), note, HORIZONTAL_ALIGNMENT_LEFT, -1, 17, Color(ENEMY_COLOR, artillery_hit))
	if encounter.artillery_health > 0.0:
		encounter.artillery_support.draw_on(self, artillery, 34.0, clock)
		for offset in [Vector2(0, 0), Vector2(-19, -15), Vector2(-19, 15)]:
			draw_rect(Rect2(artillery + offset - Vector2(7, 7), Vector2(14, 14)), COVER_COLOR)
		draw_arc(artillery, 29, 0, TAU, 28, COVER_COLOR, 2.0, true)
		draw_string(_font, artillery + Vector2(-48, 53), "ARTILLERY", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, COVER_COLOR)
	if encounter.aiming:
		var direction := encounter.attack_from.direction_to(encounter.attack_target)
		var normal := direction.orthogonal() * 19.0
		var end := encounter.attack_target + direction * 48.0
		draw_colored_polygon(PackedVector2Array([encounter.attack_from - normal, end - normal, end + normal, encounter.attack_from + normal]), Color(1.0, 0.35, 0.2, 0.16))
		draw_dashed_line(encounter.attack_from, end, Color("#f6a004"), 2.5, 13.0)
		draw_arc(encounter.attack_target, 32, 0, TAU, 34, Color("#ffb36b"), 2.0, true)
	for enemy in encounter.enemies:
		if enemy.hp <= 0.0:
			continue
		var since_hit := CombatEffects.now() - enemy.hit_at
		var flash_time := 0.13 if enemy.heavy_hit else 0.065
		var hit_strength := clampf(1.0 - since_hit / flash_time, 0.0, 1.0)
		var offset := enemy.hit_direction * hit_strength * (6.0 if enemy.heavy_hit else 3.0) if encounter.phase < 2 else Vector2.ZERO
		var center := enemy.position + offset
		var size := 24.0 if encounter.phase == 2 else 16.0
		draw_circle(center, size, ENEMY_COLOR.lerp(Color.WHITE, hit_strength), true, -1.0, true)
		if enemy.shield:
			var direction := 1.0 if encounter.phase == 1 else -1.0
			draw_arc(center, size + 5.0, -0.76 if direction > 0 else TAU * 0.5 - 0.76, 0.76 if direction > 0 else TAU * 0.5 + 0.76, 12, Color("#ffd899"), 3.0, true)
		var meter := Rect2(center + Vector2(-size, size + 9.0), Vector2(size * 2.0 * enemy.hp / enemy.max_hp, 3.0))
		draw_rect(meter, ENEMY_COLOR)
	if encounter.has_charge(clock):
		var point := encounter.charge_position
		draw_arc(point, 30, 0, TAU, 36, Color("#e7bfff"), 4.0, true)
		draw_arc(point, 21, clock * 2.0, clock * 2.0 + TAU * 0.75, 28, Color.WHITE, 2.0, true)
		draw_string(_font, point + Vector2(-45, -40), "LMB COUNTER", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color("#e7bfff"))
func _draw_wall(wall: BarrierSystem.Wall, canvas: CanvasItem = null) -> void:
	if canvas == null:
		canvas = self
	if wall.hp <= 0.0:
		return
	var points := wall.points
	if wall.terrain:
		var a := points[0]
		var b := points[1]
		if battle != null and not stress and not battle.cover.ruins.is_empty() and wall == battle.cover.ruins[0]:
			_draw_stone_wall(a, b,canvas)
			return
		canvas.draw_line(a, b, Color("#090f19"), 15.0, true)
		canvas.draw_line(a, b, Color("#53677b"), 8.0, true)
		var side := a.direction_to(b).orthogonal() * 3.0
		canvas.draw_line(a + side, b + side, Color("#adbdc9"), 2.0, true)
		for t in [0.25, 0.68]:
			var split: Vector2 = a.lerp(b, t)
			canvas.draw_line(split - side, split + side + a.direction_to(b) * 2.5, Color("#28394a"), 2.0, true)
		return
	var fade := clampf((wall.expires_at - barriers.clock) / 0.2, 0.0, 1.0)
	var color := BarrierCastFx.ward_ink(wall.team) if wall.squad_ward else (ENEMY_COLOR if wall.team == 1 else (COVER_COLOR if points.size() > 2 else PLAYER_COLOR))
	var age := barriers.clock - wall.deploy_at
	if age < 0.0:
		if wall.cast_origin.is_finite():
			BarrierCastFx.draw_seed(canvas, wall.cast_origin, wall.midpoint(), 1.0 + age / BarrierSystem.DEPLOY_DELAY, color)
		elif points.size() == 2:
			canvas.draw_dashed_line(points[0], points[1], color, 5.0, 9.0)
		else:
			for i in range(1, points.size(), 2):
				canvas.draw_line(points[i - 1], points[i], color, 5.0, true)
		return
	if wall.ward_anchor != null:
		BarrierCastFx.draw_ward(canvas, wall, barriers.clock, color)
	elif wall.squad_ward:
		var flash := 1.0 - clampf(age / 0.20, 0.0, 1.0)
		canvas.draw_polyline(points, Color(color, (0.19 + flash * 0.23) * fade), 16.0, true)
		canvas.draw_polyline(points, Color(color, fade), 6.0, true)
		canvas.draw_polyline(points, Color(Color.WHITE, fade * (0.65 + flash * 0.35)), 2.0, true)
		for knot in points:
			canvas.draw_circle(knot, 3.0, Color(color, fade), true, -1.0, true)
	else:
		_draw_player_wall_surface(wall, color, fade)
	if wall.ward_anchor == null and wall.cast_origin.is_finite() and age < BarrierCastFx.ARRIVAL_TIME:
		BarrierCastFx.draw_arrival(canvas, wall, age, color)

func _draw_player_wall_surface(wall: BarrierSystem.Wall, color: Color, fade: float) -> void:
	var points := wall.points
	draw_polyline(points, Color(color.darkened(0.58), fade), 8.0, true)
	var remaining_length := wall.length * clampf(wall.hp / wall.max_hp, 0.0, 1.0)
	var lit := PackedVector2Array([points[0]])
	for i in range(1, points.size()):
		var length := points[i - 1].distance_to(points[i])
		if remaining_length <= length:
			lit.append(points[i - 1].lerp(points[i], remaining_length / maxf(length, 0.001)))
			break
		lit.append(points[i])
		remaining_length -= length
	if lit.size() > 1:
		draw_polyline(lit, Color(color, fade), 8.0, true)

func _draw_stone_wall(a: Vector2, b: Vector2, canvas: CanvasItem = null) -> void:
	if canvas == null:
		canvas = self
	var axis := a.direction_to(b)
	var side := axis.orthogonal()
	if side.x < 0.0:
		side = -side
	canvas.draw_line(a + side * 2.0, b + side * 2.0, Color("#0c1119"), 15.0, true)
	canvas.draw_line(a + side * 2.5, b + side * 2.5, Color("#505154"), 10.0, true)
	var stones := PackedFloat32Array([0.0, 0.19, 0.34, 0.56, 0.70, 0.86, 1.0])
	for i in stones.size() - 1:
		var start := a.lerp(b, stones[i]) + axis * 0.6
		var end := a.lerp(b, stones[i + 1]) - axis * 0.6
		var cap := Color("#a8a08f").darkened(float(i % 3) * 0.075)
		canvas.draw_colored_polygon(PackedVector2Array([start - side * 4.0, end - side * 4.0,
			end + side * 3.0, start + side * 3.0]), cap)
		canvas.draw_line(start - side * 3.8, end - side * 3.8, cap.lightened(0.16), 1.1, true)
		canvas.draw_line(start + side * 3.0, end + side * 3.0, Color("#62605a"), 1.2, true)

func _draw_wall_breaks(view: Rect2, canvas: CanvasItem = null) -> void:
	if canvas==null:canvas=self
	var now := CombatEffects.now()
	for effect in barriers.breaks:
		var age := now - effect.started_at
		if age >= BarrierSystem.BREAK_DURATION:
			continue
		var ink := BarrierCastFx.ward_ink(effect.team) if effect.curved_ward else COVER_COLOR
		if effect.team == 1 and not effect.curved_ward:
			ink = ENEMY_COLOR
		var flash := 1.0 - clampf(age / 0.11, 0.0, 1.0)
		if flash > 0.0 and view.grow(25.0).has_point(effect.origin):
			canvas.draw_circle(effect.origin, 5.0 + age * 80.0, Color(Color.WHITE, flash * 0.85), true, -1.0, true)
			canvas.draw_arc(effect.origin, 8.0 + age * 140.0, 0.0, TAU, 24, Color(ink, flash), 2.0, true)
		for index in effect.fragments.size():
			var fragment := effect.fragments[index]
			var a := Vector2(fragment.x, fragment.y)
			var b := Vector2(fragment.z, fragment.w)
			var center := a.lerp(b, 0.5)
			var crack_at := minf(0.105, effect.origin.distance_to(center) * 0.00055)
			var flight := maxf(0.0, age - crack_at)
			var alpha := 1.0 - age / BarrierSystem.BREAK_DURATION
			var axis := a.direction_to(b)
			var outward := effect.origin.direction_to(center) + axis.orthogonal() * (-0.65 if index % 2 == 0 else 0.65)
			center += outward * flight * (67.0 + (index % 4) * 14.0)
			if not view.grow(a.distance_to(b) + 10.0).has_point(center):
				continue
			var spin := flight * (5.0 if index % 2 == 0 else -6.0)
			if effect.ward_panel:
				if index % 2 == 0:
					var glass_axis := axis.rotated(spin)
					var across := glass_axis.orthogonal() * (1.0 if index % 4 == 0 else -1.0)
					var size := lerpf(3.0, 9.5, alpha)
					var edge_start := center - glass_axis * size * 0.56
					var tip := center + across * size * 0.82
					var edge_end := center + glass_axis * size * 0.78 - across * size * 0.3
					canvas.draw_colored_polygon(PackedVector2Array([edge_start, tip, edge_end]), Color(ink, alpha * 0.38))
					canvas.draw_line(edge_start, tip, Color(ink.lerp(Color.WHITE, 0.55), alpha * 0.95), 1.4, true)
				continue
			var shard := (b - a).rotated(spin) * 0.43
			canvas.draw_line(center - shard, center + shard, Color(ink, alpha * 0.24), 8.0, true)
			canvas.draw_line(center - shard, center + shard, Color(ink.lerp(Color.WHITE, flash), alpha), 3.0, true)
			if flight > 0.0:
				canvas.draw_circle(center + shard, 2.0 * alpha, Color(Color.WHITE, alpha), true, -1.0, true)

func _draw_priest_self_revive_timers(canvas: CanvasItem) -> void:
	if not is_instance_valid(_engine6) or battle==null or stress or battle.resurrection_sealed or player_hp<=0.0:return
	var view:=_view_bounds().grow(30.0)
	# Native owner draws graves. Only the allied priest subset needs a timer.
	if player_hp>0.0:
		for squad in battle.squads:
			if squad.team!=0 or squad.role!=BattalionBattle.Role.CLERIC:continue
			for priest in squad.soldiers:
				if not priest.undead or priest.hp>0.0 or priest.deployment_pending or not is_finite(priest.last_damage_at) or not view.has_point(priest.position):continue
				var age:=battle.clock-priest.last_damage_at
				if age<SkeletonInfantry.FALL_TIME:continue
				var progress:=clampf(age/BattalionBattle.PRIEST_SELF_REVIVE_DELAY,0.0,1.0)
				var center:=priest.position+Vector2(0,-22)
				canvas.draw_arc(center,13.0,0,TAU,24,Color(0.12,0.30,0.28,0.85),3.0,true)
				canvas.draw_arc(center,13.0,-PI*0.5,-PI*0.5+TAU*progress,24,ResurrectionFx.JADE,3.0,true)

func _draw_graves(canvas: CanvasItem = null) -> void:
	if canvas == null:
		canvas = self
	if stress or battle.resurrection_sealed:
		return
	var view := _view_bounds().grow(30.0)
	if is_instance_valid(_engine6):
		return
	for squad in battle.squads:
		if squad.team != 0:
			continue
		for soldier in squad.soldiers:
			if view.has_point(soldier.position) and battle.has_visible_grave(soldier):
				SkeletonPose.draw_grave(canvas, soldier.position, false)

func _draw_village_actors(fraction: float, player: Vector2) -> void:
	var native_army_visuals := is_instance_valid(_engine6) or (_campaign_profile and _campaign_profile_mode in LegacyProfileCatalog.ENGINE5_STAGE_MODES)
	if not native_army_visuals or _engine6_civilian_map():
		village.draw_graves(self)
	var view := _view_bounds().grow(30.0)
	var lord_gate := village as LordGate
	var depths: Array[float] = []
	if _perf_shared_scenery_queries:depths=village.render_depths()
	if not _perf_shared_scenery_queries:
		for item in village.scenery:
			var depth: float = item[0].y
			if depths.is_empty() or depth > depths.back():depths.append(depth)
	var frame: TroopDrawFrame
	# No scenery means there is no consumer of actor occlusion points.
	var needs_occlusion:=not village.scenery.is_empty()
	var occluders := PackedVector2Array()
	if native_army_visuals:
		if needs_occlusion:occluders.append(player)
		if needs_occlusion and is_instance_valid(_engine6) and _engine6_civilian_map():
			for unit: BattalionBattle.Soldier in _engine6.records:
				if unit.hp>0.0 and unit.active:
					occluders.append(unit.previous.lerp(unit.position,fraction))
		# Native bodies already have a rendering owner; no empty legacy
		# troop packets or per-slice legacy mesh submissions are needed.
	else:
		frame = _collect_troop_draw_slices(fraction, depths, player if needs_occlusion else Vector2.INF)
		occluders = frame.occluders
	var scenery_points: Variant=OCCLUSION.frame_points(occluders,_perf_shared_scenery_queries) if needs_occlusion else null
	var people_started := _combat_profile.stamp()
	var people_slices: Array[Array] = village.people_draw_slices(fraction,depths)
	_combat_profile.record("village_people_partition",people_started)
	var slice_index := 0
	var back := -INF
	for item in village.scenery:
		var front: float = item[0].y
		if front > back:
			_draw_village_slice(null if native_army_visuals else frame.slices[slice_index], people_slices[slice_index], fraction, player, back, front, slice_index)
			slice_index += 1
		_draw_inline_scenery_item(self,item,view,lord_gate,scenery_points,player)
		back = front
	_draw_village_slice(null if native_army_visuals else frame.slices[slice_index], people_slices[slice_index], fraction, player, back, INF, slice_index)
	if lord_gate != null:
		lord_gate.draw_gate(self, _font, player, show_battle_debug)

# Shared exact per-item draw path, used by inline and depth-split owners.
func _draw_inline_scenery_item(canvas: CanvasItem,item: Array,view: Rect2,lord_gate: LordGate,scenery_points: Variant,player: Vector2) -> void:
	var bounds := lord_gate.scenery_bounds(item) if lord_gate != null else VillageA.prop_rect(item)
	if view.intersects(bounds):
		var opacity := village.update_prop_alpha(item, scenery_points, get_process_delta_time(), player)
		village.draw_prop(canvas, item, opacity)
		var geometry: Array = village.render_footprint(item)
		var force := village.prop_occludes(item, player)
		# Only skip a footprint whose maximum outline distance is
		# certainly exceeded. Forced/debug outlines still draw exactly.
		if show_battle_debug or force or (geometry[1] as Rect2).grow(91.0).has_point(player):
			battle.cover.draw_footprint(canvas, geometry[0], player, show_battle_debug, force)
	else:
		village.prop_alpha.erase(item[0])

func _draw_village_slice(troops: TroopDrawSlice, people: Array, fraction: float, player: Vector2, back: float, front: float, layer: int) -> void:
	var people_started := _combat_profile.stamp()
	village.draw_people_entries(self,people)
	_combat_profile.record("village_people_draw_cpu",people_started)
	if troops != null:
		_draw_troop_slice(troops, fraction, player, layer)
	if FOREST.in_depth_slice(player, back, front):
		_draw_player(player)

func _scenery_actor_points(player: Vector2, fraction: float) -> PackedVector2Array:
	return _collect_troop_draw_slices(fraction, [], player).occluders

# The forest specialist party is already mirrored. No legacy troop draw
# may be moved across the player unless it has a retained depth packet.
func _forest_can_split_player() -> bool:
	if not _perf_retain_forest_player or _campaign_profile or _profile_fixture or battle==null:
		return false
	for squad in battle.squads:
		if squad.role!=BattalionBattle.Role.TRAVELER:return false
	return true

func _prepare_forest_player_split() -> void:
	if _forest_split_props.is_empty():
		_forest_split_props=[_forest_roots[1],_chopping_tree,_trade_cart,_forest_roots[2],_forest_roots[0]]
		_forest_split_depths=[FOREST.ROOT_DEPTHS[1],FOREST.TREE_DEPTH,FOREST.CART_DEPTH,FOREST.ROOT_DEPTHS[2],FOREST.ROOT_DEPTHS[0]]
	var points:=PackedVector2Array([_native_world_point])
	for squad in battle.squads:
		for unit in squad.soldiers:
			if unit.hp>0.0 and not unit.deployment_pending:
				points.append(unit.previous.lerp(unit.position,_native_world_fraction))
	_forest_split_points=OCCLUSION.frame_points(points,_perf_shared_scenery_queries)
	_forest_split_index=_forest_split_depths.bsearch(_native_world_point.y+FOREST.FOOT_OFFSET,false)
	if _perf_bucket_forest_party:forest.prepare_party_slices(_native_world_fraction,_forest_split_depths)

func _draw_forest_split_party(canvas: CanvasItem,index: int) -> void:
	if _perf_bucket_forest_party:
		forest.draw_party_slice(canvas,battle.clock,index)
		return
	var back:=_forest_split_depths[index-1] if index>0 else -INF
	var front:=_forest_split_depths[index] if index<_forest_split_depths.size() else INF
	forest.draw_party(canvas,battle.clock,_native_world_fraction,back,front)

func _draw_forest_split_prop(canvas: CanvasItem,index: int) -> void:
	var sprite:=_forest_split_props[index]
	var footprint:=battle.cover.solid_footprints[_forest_split_indices[index]]
	_draw_forest_prop(sprite,_forest_split_points,_forest_split_depths[index],_native_world_point,footprint,canvas)
	battle.cover.draw_footprint(canvas,footprint,_native_world_point,show_battle_debug,float(_forest_prop_alpha.get(sprite,1.0))<0.95)

func _draw_forest_player_split(after: bool) -> void:
	var canvas:=_native_world_after_props if after else _native_world_before_props
	var started:=_combat_profile.stamp()
	if after:
		for i in range(_forest_split_index,_forest_split_props.size()):
			_draw_forest_split_prop(canvas,i)
			_draw_forest_split_party(canvas,i+1)
	else:
		for i in range(_forest_split_index):
			_draw_forest_split_party(canvas,i)
			_draw_forest_split_prop(canvas,i)
		_draw_forest_split_party(canvas,_forest_split_index)
	_combat_profile.record("forest_depth_split_draw",started)

func _draw_forest_actors(fraction: float, player: Vector2) -> void:
	# Fixed ordering by the bottom of each ground footprint, independent of sprite height.
	var props: Array[Sprite2D] = [_forest_roots[1], _chopping_tree, _trade_cart, _forest_roots[2], _forest_roots[0]]
	var depths: Array[float] = [FOREST.ROOT_DEPTHS[1], FOREST.TREE_DEPTH, FOREST.CART_DEPTH, FOREST.ROOT_DEPTHS[2], FOREST.ROOT_DEPTHS[0]]
	var indices := _forest_split_indices
	var bucketed:=_engine6_selected and _perf_bucket_forest_party and not _campaign_profile and not _profile_fixture
	if bucketed:forest.prepare_party_slices(fraction,depths)
	var frame := _collect_troop_draw_slices(fraction, depths, player)
	var scenery_points: Variant=OCCLUSION.frame_points(frame.occluders,_perf_shared_scenery_queries)
	var back := -INF
	for i in props.size():
		var depth := depths[i]
		_draw_forest_slice(frame.slices[i], fraction, player, back, depth, i,bucketed)
		var footprint := battle.cover.solid_footprints[indices[i]]
		_draw_forest_prop(props[i], scenery_points, depth, player, footprint)
		battle.cover.draw_footprint(self, footprint, player, show_battle_debug, float(_forest_prop_alpha.get(props[i], 1.0)) < 0.95)
		back = depth
	_draw_forest_slice(frame.slices[props.size()], fraction, player, back, INF, props.size(),bucketed)

func _draw_forest_slice(troops: TroopDrawSlice, fraction: float, player: Vector2, back: float, front: float, layer: int,bucketed: bool=false) -> void:
	if bucketed:forest.draw_party_slice(self,battle.clock,layer)
	else:forest.draw_party(self, battle.clock, fraction, back, front)
	_draw_troop_slice(troops, fraction, player, layer)
	if FOREST.in_depth_slice(player, back, front):
		_draw_player(player)

func _forest_prop_image(sprite: Sprite2D) -> Image:
	if not _forest_prop_pixels.has(sprite.texture):
		var pixels: Image
		if sprite.texture is AtlasTexture:
			var atlas := sprite.texture as AtlasTexture
			pixels = atlas.atlas.get_image().get_region(Rect2i(atlas.region))
		else:
			pixels = sprite.texture.get_image()
		_forest_prop_pixels[sprite.texture] = pixels
	return _forest_prop_pixels[sprite.texture]

func _forest_prop_target_alpha(sprite: Sprite2D, actors: Variant, depth: float) -> float:
	var pixels := _forest_prop_image(sprite)
	var transform := sprite.transform
	if sprite.flip_h:
		transform = transform.scaled_local(Vector2(-1, 1))
	var bounds:=sprite.get_rect()
	var inverse:=transform.affine_inverse()
	var source:=Rect2i(Vector2i.ZERO,pixels.get_size())
	if not _perf_reuse_forest_occlusion:
		return OCCLUSION.target_alpha(actors,depth,bounds,pixels,source,inverse)
	# Match the original broad phase including its inverse round trip.
	var candidates: Rect2=(inverse.affine_inverse()*bounds).grow(24.0)
	var points: PackedVector2Array=actors.query(candidates,depth) if actors is OCCLUSION.FramePoints else actors
	var relevant:=PackedVector2Array()
	for point in points:
		if candidates.has_point(point) and point.y<depth:
			relevant.append(point)
	var key: Array=[sprite.texture,transform,bounds,depth,relevant]
	var cached: Array=_forest_occlusion_cache.get(sprite,[])
	if not cached.is_empty() and cached[0]==key:
		return cached[1]
	var target:=OCCLUSION.NORMAL_ALPHA
	for point in relevant:
		if OCCLUSION.occludes(point,depth,bounds,pixels,source,inverse):
			target=OCCLUSION.OCCLUDED_ALPHA
			break
	_forest_occlusion_cache[sprite]=[key,target]
	return target

func _draw_forest_prop(sprite: Sprite2D, actors: Variant, depth: float, player := Vector2.INF, footprint := PackedVector2Array(), canvas: CanvasItem=null) -> void:
	if canvas==null:canvas=self
	if not _view_bounds().grow(30.0).intersects(sprite.transform * sprite.get_rect()):
		_forest_prop_alpha.erase(sprite)
		_forest_occlusion_cache.erase(sprite)
		return
	var target := _forest_prop_target_alpha(sprite, actors, depth)
	if player.is_finite() and not footprint.is_empty():
		var distance := FormationCover.footprint_distance(player, footprint)
		target = minf(target, lerpf(0.4, 1.0, smoothstep(19.0, 58.0, distance)))
	var alpha := OCCLUSION.fade(float(_forest_prop_alpha.get(sprite, OCCLUSION.NORMAL_ALPHA)), target, get_process_delta_time())
	_forest_prop_alpha[sprite] = alpha
	var transform := sprite.transform
	if sprite.flip_h:
		transform = transform.scaled_local(Vector2(-1, 1))
	canvas.draw_set_transform_matrix(transform)
	canvas.draw_texture_rect(sprite.texture, sprite.get_rect(), false, Color(1.0, 1.0, 1.0, alpha))
	canvas.draw_set_transform_matrix(Transform2D.IDENTITY)

const TroopRingBatch = preload("res://ui/combat/troop_ring_batch.gd")
var _troop_rings := TroopRingBatch.new()
var use_batched_troop_rings := true
var _troop_health_indices: Array[int] = []
var _troop_warning_lines: Array[BattalionBattle.Soldier] = []
var use_batched_troop_bodies := false
var use_retained_troop_packets := false
var use_retained_troop_mesh := false
var _retained_troop_frame: TroopDrawFrame
var _engine2_layer
var _engine5_fixture: Node2D
var _engine2_frame_only := false
var _engine2_no_troops := false
var _engine2_frozen := false
var _engine2_freeze_clock := 2.0
var _engine3_freeze_started := false
var _profile_size := Vector2i(1920,1080)
var use_ordered_troop_triangles := false
var _troop_bodies := preload("res://ui/combat/troop_body_batch.gd").new()
var _troop_health := preload("res://ui/combat/troop_health_batch.gd").new()

class TroopDrawSlice:
	var soldiers: Array[BattalionBattle.Soldier] = []
	var points := PackedVector2Array()
	var aim_squads: Array[BattalionBattle.Squad] = []
	var healers: Array[BattalionBattle.Soldier] = []
	var healer_points := PackedVector2Array()
	var rise_markers := PackedVector3Array()
	var visible_risers := 0

class TroopDrawFrame:
	var slices: Array[TroopDrawSlice] = []
	var occluders := PackedVector2Array()

func _draw_battalions(fraction: float, player: Vector2) -> void:
	var frame := _collect_troop_draw_slices(fraction, [])
	_draw_troop_slice(frame.slices[0], fraction, player, 0)

func _collect_troop_draw_slices(fraction: float, depths: Array[float], player := Vector2.INF) -> TroopDrawFrame:
	var started := _combat_profile.stamp()
	var frame: TroopDrawFrame
	_campaign_snapshot_active = _campaign_cache_enabled()
	var reuse_frame := use_retained_troop_packets or is_instance_valid(_engine2_layer) or _campaign_snapshot_active
	if reuse_frame:
		if _retained_troop_frame == null:
			_retained_troop_frame = TroopDrawFrame.new()
		frame = _retained_troop_frame
		frame.occluders.clear()
	else:
		frame = TroopDrawFrame.new()
	var gather_occluders := player.is_finite()
	var visible_risers := 0
	if gather_occluders:
		frame.occluders.append(player)
	if reuse_frame:
		while frame.slices.size() < depths.size()+1:
			frame.slices.append(TroopDrawSlice.new())
		frame.slices.resize(depths.size()+1)
		for slice in frame.slices:
			slice.soldiers.clear()
			slice.points.clear()
			slice.aim_squads.clear()
			slice.healers.clear()
			slice.healer_points.clear()
			slice.rise_markers.clear()
			slice.visible_risers = 0
	else:
		for index in depths.size() + 1:
			frame.slices.append(TroopDrawSlice.new())
	var view := _view_bounds().grow(30.0)
	var giant_view := view.grow(GiantSkeletonPose.CULL_MARGIN)
	if _campaign_snapshot_active:
		_fill_campaign_snapshot(frame,fraction,depths,gather_occluders,view,giant_view)
		_combat_profile.record("troop_culling_cpu",started)
		return frame
	var giants: Array[BattalionBattle.Squad] = []
	for squad in battle.squads:
		if squad.role == BattalionBattle.Role.GIANT_SKELETON:
			giants.append(squad)
	var draw_order := battle.squads
	if not giants.is_empty():
		draw_order = giants
		for squad in battle.squads:
			if squad.role != BattalionBattle.Role.GIANT_SKELETON:
				draw_order.append(squad)
	for squad in draw_order:
		var traveler := squad.role == BattalionBattle.Role.TRAVELER
		var draw_troops := not traveler and (squad.count > 0 or BattalionBattle.is_skeleton_melee(squad.role))
		if not draw_troops and not gather_occluders:
			continue
		if draw_troops and squad.state == BattalionBattle.State.AIM and squad.player_aim == null:
			var aim_slice := depths.bsearch(squad.center.y + FOREST.FOOT_OFFSET, false)
			frame.slices[aim_slice].aim_squads.append(squad)
		var draw_bounds := giant_view if squad.role == BattalionBattle.Role.GIANT_SKELETON else view
		for soldier in squad.soldiers:
			if soldier.deployment_pending:
				continue
			var point := soldier.position
			if soldier.hp > 0.0:
				point = soldier.previous.lerp(point, fraction)
				if gather_occluders and (soldier.active or soldier.undead or traveler):
					frame.occluders.append(point)
			elif soldier.skeleton == null or not soldier.active or battle.clock - soldier.last_damage_at >= SkeletonInfantry.FALL_TIME:
				continue
			if not draw_troops:
				continue
			var on_screen := draw_bounds.has_point(point)
			var has_heal := squad.role == BattalionBattle.Role.CLERIC and TroopPose.has_heal_beam(soldier, battle.clock)
			if not on_screen and not has_heal:
				continue
			var slice_index := depths.bsearch(point.y + FOREST.FOOT_OFFSET, false)
			var layer := frame.slices[slice_index]
			# A beam can cross the viewport while its caster is off-screen.
			if has_heal:
				layer.healers.append(soldier)
				layer.healer_points.append(point)
			if on_screen:
				if _campaign_profile:
					_campaign_visible += 1
					if soldier.hp > 0.0:
						_campaign_visible_alive += 1
				layer.soldiers.append(soldier)
				layer.points.append(point)
				if soldier.hp > 0.0 and not soldier.active and soldier.undead:
					var progress := clampf(1.0 - (soldier.rise_until - battle.clock) / SkeletonInfantry.RISE_TIME, 0.0, 1.0)
					if not soldier.player_raised:
						layer.rise_markers.append(Vector3(point.x, point.y, progress))
					visible_risers += 1
	if visible_risers > 0:
		for layer in frame.slices:
			layer.visible_risers = visible_risers
	_combat_profile.record("troop_culling_cpu",started)
	return frame

func _draw_troop_slice(layer: TroopDrawSlice, fraction: float, player: Vector2, depth_index: int) -> void:
	if _campaign_profile_hidden:
		return
	if _campaign_profile:
		_campaign_drawn += layer.soldiers.size()
	var started := _combat_profile.stamp()
	var now := CombatEffects.now()
	var health_indices := _troop_health_indices
	var warning_lines := _troop_warning_lines
	health_indices.clear()
	warning_lines.clear()
	for squad in layer.aim_squads:
		var color := BattalionBattle.ALLY_COLOR if squad.team == 0 else BattalionBattle.ENEMY_COLOR
		draw_dashed_line(squad.center, squad.aiming_at, Color(color, 0.35), 2.0, 12.0)
	var batch_rings := not stress and use_batched_troop_rings
	var cached_poses := _campaign_snapshot_active and batch_rings and not _campaign_snapshot_poses.is_empty()
	if batch_rings:
		_troop_rings.draw(self, depth_index, layer.soldiers, layer.points)
	if not layer.rise_markers.is_empty():
		spells.resurrection_fx.draw_rise_layer(self, layer.rise_markers, layer.visible_risers, player)
	for index in layer.soldiers.size():
		var soldier := layer.soldiers[index]
		var point := layer.points[index]
		var squad := battle.squads[soldier.squad_index]
		var giant := squad.role == BattalionBattle.Role.GIANT_SKELETON
		var protected := squad.team == 0 and soldier.hp > 0.0 and (soldier.active or not soldier.undead) and player_shield.protects(player,point)
		var plain := use_batched_troop_bodies and batch_rings and _troop_bodies.eligible(soldier,battle.clock,now) \
			and not protected \
			and soldier.victory_healed_at <= battle.clock-ResurrectionFx.RECOVERY_DURATION \
			and squad.role in [BattalionBattle.Role.SKELETON,BattalionBattle.Role.GIANT_SKELETON,BattalionBattle.Role.SHIELD,BattalionBattle.Role.RANGED,BattalionBattle.Role.MAGE,BattalionBattle.Role.CLERIC,BattalionBattle.Role.KNIGHT]
		if use_ordered_troop_triangles:
			plain = plain and squad.role in [BattalionBattle.Role.SKELETON,BattalionBattle.Role.GIANT_SKELETON,BattalionBattle.Role.SHIELD,BattalionBattle.Role.RANGED]
		if not plain and use_batched_troop_bodies:
			_troop_bodies.flush(self)
		if soldier.hp <= 0.0:
			var age := battle.clock - soldier.last_damage_at
			if giant:
				GiantSkeletonPose.draw_death(self, soldier, age)
			else:
				SkeletonPose.draw_death(self, soldier, age)
			continue
		if not soldier.active and soldier.undead:
			if giant:
				GiantSkeletonPose.draw_rise(self, soldier, point, battle.clock, false)
			elif soldier.skeleton != null:
				SkeletonPose.draw_rise(self, soldier, point, battle.clock, false)
			else:
				var progress := clampf(1.0 - (soldier.rise_until - battle.clock) / SkeletonInfantry.RISE_TIME, 0.0, 1.0)
				TroopPose.draw_undead_rise(self, squad.role, point, squad.facing, progress, false, soldier.player_raised)
			continue
		if protected:
			PlayerShield.draw_protected(self, point)
		if soldier.victory_healed_at > battle.clock - ResurrectionFx.RECOVERY_DURATION:
			var foot := point + Vector2(0, GiantSkeletonPose.FOOT_OFFSET if giant else 10.0)
			ResurrectionFx.draw_recovery(self, foot, soldier.hit_radius, battle.clock - soldier.victory_healed_at)
		var color := BattalionBattle.ALLY_COLOR if squad.team == 0 else BattalionBattle.ENEMY_COLOR
		if cached_poses and _campaign_snapshot_poses.has(soldier) and (plain or _troop_bodies.eligible(soldier,battle.clock,now)):
			var packet: Array = _campaign_snapshot_poses[soldier]
			var pose: Transform2D = packet[3]
			var tick_origin := pose.origin + soldier.previous
			pose.origin += point
			if plain:
				_troop_bodies.add_sprite(self,packet[0],packet[1],packet[2],pose,packet[4],false,tick_origin,soldier.position-soldier.previous)
			else:
				draw_set_transform_matrix(pose)
				draw_texture_rect_region(packet[0],packet[1],packet[2],packet[4])
				draw_set_transform_matrix(Transform2D.IDENTITY)
			_campaign_pose_hits += 1
		else:
			TroopPose.body_batch = _troop_bodies if plain else null
			TroopPose.draw(self, squad, soldier, point, color, battle.clock, now, not stress, not batch_rings)
			TroopPose.body_batch = null
		if soldier.slowed_until > battle.clock:
			_draw_slow_mark(point, soldier, battle.clock)
		if soldier.lead_aim != Vector2.INF and (soldier.mobile_warning != null or battle.clock <= soldier.aim_lock_until):
			warning_lines.append(soldier)
		if not stress and CombatHealthView.is_visible(soldier, battle.clock):
			health_indices.append(index)
	_troop_bodies.flush(self)
	var heal_view := _view_bounds() if not layer.healers.is_empty() else Rect2()
	for index in layer.healers.size():
		var healer := layer.healers[index]
		var squad := battle.squads[healer.squad_index]
		TroopPose.draw_heal(self, squad, healer, layer.healer_points[index], fraction, battle.clock, now, not stress, heal_view)
	for index in health_indices:
		var soldier := layer.soldiers[index]
		var knight := soldier.field_role == BattalionBattle.Role.KNIGHT
		var giant := soldier.field_role == BattalionBattle.Role.GIANT_SKELETON
		var offset := GiantSkeletonPose.HEALTH_OFFSET if giant else Vector2(0, 38.0 if knight else 19.0)
		var size := GiantSkeletonPose.HEALTH_SIZE if giant else (Vector2(40, 4) if knight else Vector2(23, 3.5))
		var ink := BattalionBattle.ALLY_COLOR if soldier.team == 0 else BattalionBattle.ENEMY_COLOR
		if (use_batched_troop_bodies and not use_ordered_troop_triangles) or (_profile_fixture and _war_mode == "health_only") or (_campaign_profile and _campaign_profile_mode in ["batch","roster_batch","gpu_instances"]):
			_troop_health.add(self,soldier,layer.points[index]+offset,size,ink,battle.clock)
		else:
			CombatHealthView.draw(self, soldier, layer.points[index] + offset, size, ink, battle.clock)
	_troop_health.flush(self)
	if not warning_lines.is_empty():
		warning_lines.sort_custom(_warning_is_sooner)
		var visible_limit := 2 if field_boss != null and field_boss.aiming else 4
		for index in mini(warning_lines.size(), visible_limit):
			var soldier := warning_lines[index]
			draw_dashed_line(soldier.lead_origin, soldier.lead_aim, Color("#ffd097c8"), 2.0, 12.0)
	_combat_profile.record("troop_draw_slice_cpu",started)


func _draw_field_counter() -> void:
	if barriers.clock < field_counter_until:
		draw_arc(field_counter_point, 30, 0, TAU, 34, Color("#e7bfff"), 3.0, true)
		draw_string(_font, field_counter_point + Vector2(-49, -39), "LMB COUNTER", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color("#e7bfff"))

func _warning_is_sooner(a: BattalionBattle.Soldier, b: BattalionBattle.Soldier) -> bool:
	var a_mage := battle.squads[a.squad_index].role == BattalionBattle.Role.MAGE
	var b_mage := battle.squads[b.squad_index].role == BattalionBattle.Role.MAGE
	var a_hit := a.response_fire_at + a.lead_origin.distance_to(a.lead_aim) / SoldierFire.speed(a_mage, a.pursuit_assigned)
	var b_hit := b.response_fire_at + b.lead_origin.distance_to(b.lead_aim) / SoldierFire.speed(b_mage, b.pursuit_assigned)
	return a_hit < b_hit

func _draw_field_objectives(fraction: float) -> void:
	if stress or forest_start or _village_active or _active_map().cleared:
		return
	if battle.rally_count > 0:
		draw_arc(battle.rally_point, 30, 0, TAU, 24, BattalionBattle.ALLY_COLOR, 2.0, true)
		draw_string(_font, battle.rally_point + Vector2(36, 6), "ESCORT %d / 3" % battle.rally_count, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, BattalionBattle.ALLY_COLOR)
	if field_boss == null or field_boss.hp <= 0.0:
		return
	var point := field_boss.previous.lerp(field_boss.position, fraction)
	if not field_boss.active:
		draw_arc(point, 68, 0, TAU, 40, ENEMY_COLOR, 3.0, true)
		draw_string(_font, point + Vector2(-66, -80), "BOSS INCOMING", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, ENEMY_COLOR)
		return
	_draw_boss_attack()
	var forward := field_boss.aim if field_boss.aim != Vector2.ZERO else Vector2.LEFT
	var side := forward.orthogonal()
	var cape := PackedVector2Array([point + forward * 8, point - forward * 12 + side * 22,
		point - forward * 32 + side * 17, point - forward * 25, point - forward * 32 - side * 17,
		point - forward * 12 - side * 22])
	draw_colored_polygon(cape, Color("#913951"))
	draw_polyline(cape, Color("#52283a"), 2.6, true)
	var armor := PackedVector2Array([point + forward * 26, point + forward * 9 + side * 17,
		point - forward * 11 + side * 19, point - forward * 17, point - forward * 11 - side * 19,
		point + forward * 9 - side * 17])
	draw_colored_polygon(armor, Color("#c2845d"))
	armor.append(armor[0])
	draw_polyline(armor, Color("#ffdf88"), 2.6, true)
	draw_line(point - side * 17, point + side * 17, Color("#905440"), 4.0, true)
	draw_circle(point + forward * 10.0, 9.0, Color("#ffeab5"), true, -1.0, true)
	draw_line(point + side * 20 - forward * 8, point + side * 20 + forward * 38, Color("#ffdf88"), 4.8, true)
	draw_colored_polygon(PackedVector2Array([point + side * 20 + forward * 48, point + side * 27 + forward * 32, point + side * 13 + forward * 32]), Color.WHITE)
	if field_boss.recovering:
		draw_string(_font, point + Vector2(-49, -30), "RECOVERING", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color("#ffe1a0"))
	if field_boss.slowed_until > battle.clock:
		_draw_slow_mark(point, field_boss, battle.clock)
	CombatHealthView.draw(self, field_boss, point + Vector2(0, 44), Vector2(54, 4), BattalionBattle.ENEMY_COLOR, battle.clock)

func _draw_slow_mark(point: Vector2, target: CombatTarget, clock: float, canvas: CanvasItem = null) -> void:
	if canvas == null:
		canvas = self
	var fade := minf(1.0, (target.slowed_until - clock) / 0.12)
	canvas.draw_arc(point, target.hit_radius + 4.0, PI * 0.16, PI * 0.84, 15, Color("#a8dcff", fade * 0.9), 2.0, true)

func _draw_boss_attack() -> void:
	if not field_boss.aiming and not field_boss.dashing:
		return
	var color := Color("#ff9258")
	match field_boss.pattern:
		FieldBoss.Pattern.CHARGE:
			var width := field_boss.aim.orthogonal() * FieldBoss.CHARGE_WIDTH
			var a := field_boss.charge_start
			var b := field_boss.charge_end
			draw_colored_polygon(PackedVector2Array([a + width, b + width, b - width, a - width]), Color(color, 0.20))
			draw_line(a + width, b + width, color, 2.0, true)
			draw_line(a - width, b - width, color, 2.0, true)
			draw_dashed_line(a, b, color, 2.0, 24.0)
		FieldBoss.Pattern.FLANK:
			for wing in field_boss.wing_origins:
				draw_arc(wing, 31, 0, TAU, 32, color, 3.0, true)
				draw_circle(wing, 8.0, color)
				draw_dashed_line(wing, field_boss.locked_target, color, 2.5, 18.0)
		FieldBoss.Pattern.SPEAR:
			for angle in [-0.114, 0.114]:
				draw_line(field_boss.position, field_boss.position + field_boss.aim.rotated(angle) * 1050.0, Color(color, 0.65), 2.0, true)

func _draw_player_ring(canvas: CanvasItem, center: Vector2, hit: float) -> void:
	if _reaper_presentation.arrival_remaining>0.0:return
	# Ground marker stays at the player's position while the robe floats above it.
	var opacity := lerpf(0.58, 0.98, hit)
	canvas.draw_set_transform(center + Vector2(0.0, 15.0), 0.0, Vector2(1.0, 0.46))
	canvas.draw_arc(Vector2.ZERO, 23.0, 0, TAU, 48, Color(0.075, 0.15, 0.11, opacity), 3.8, true)
	canvas.draw_arc(Vector2.ZERO, 23.0, 0, TAU, 48, Color(PLAYER_RING, opacity), 1.6, true)
	canvas.draw_set_transform(Vector2.ZERO)

func _advance_player_visual(delta: float, movement: Vector2, aim: Vector2, firing: bool, dashing: bool, clock: float) -> void:
	if _ground_response.visible:
		_ground_response.advance(delta, old_player, bodies[0], dashing, _view_bounds())
	# Collision can cancel displacement even while movement input is held.
	var traveled := bodies[0].distance_squared_to(old_player) > (0.5 * delta) ** 2
	player_pose.advance(delta, player_velocity, aim if firing else Vector2.ZERO, dashing, clock,
		movement, traveled, firing or player_shield.is_protecting())

func _player_render_inputs() -> Array:
	var hit_fade := clampf(1.0 - (CombatEffects.now() - combat_fx.player_hit_at) / 0.25, 0.0, 1.0)
	var direction := combat_fx.player_hit_direction
	var attack_pose := not shop_open and not upgrade_menu.visible and not run_exchange.visible and not exchange_room.visible and not pause_menu.visible and _playing() and _attack_requested()
	var blink_alpha := 1.0
	if _player_hit_immune():
		blink_alpha = 0.35 if int((_player_hit_immune_until-barriers.clock)/0.06)%2==0 else 1.0
	return [hit_fade,direction,attack_pose,blink_alpha]

func _player_render_key(inputs: Array) -> Array:
	var key:=player_pose.render_key(barriers.clock,inputs[0],inputs[1],inputs[2],inputs[3])
	key.append(spells.resurrection_fx.notice_render_key(barriers.clock) if spells!=null else [])
	key.append(_reaper_presentation.arrival_remaining if _reaper_presentation.arrival_remaining>0.0 else null)
	return key

func _draw_player(center: Vector2, canvas: CanvasItem=null, include_ring:=true,inputs: Array=[]) -> void:
	var started:=_combat_profile.stamp()
	if canvas==null:canvas=self
	if inputs.is_empty():inputs=_player_render_inputs()
	var hit_fade: float=inputs[0]
	if _reaper_presentation.arrival_remaining>0.0:
		var alpha:=_reaper_presentation.arrival_player_alpha()
		if alpha>0.001:player_pose.draw(canvas,center+_reaper_presentation.arrival_player_offset(),barriers.clock,0.0,Vector2.ZERO,false,alpha)
		return
	if include_ring:
		_draw_player_ring(canvas, center, hit_fade)
	var direction: Vector2=inputs[1]
	player_pose.draw(canvas, center, barriers.clock, hit_fade, direction, inputs[2],inputs[3])
	if spells != null:
		spells.resurrection_fx.draw_notice(canvas, _font, center, barriers.clock)
	if hit_fade > 0.0:
		var tip := center + direction * 35.0
		var side := direction.orthogonal() * 7.0
		canvas.draw_polyline(PackedVector2Array([tip - direction * 7.0 - side, tip, tip - direction * 7.0 + side]), Color(ENEMY_COLOR, hit_fade), 3.0, true)
	_combat_profile.record("player_draw_cpu",started)

# Mask only the unused viewport margins of the fixed lord arena.
# World simulation and projectile spawn distances remain resolution independent.
func _draw_lord_arena_margins() -> void:
	if not _village_active or not village is LORD_DUEL or battle == null:
		return
	var view := get_viewport_rect()
	var screen_field: Rect2 = get_canvas_transform() * battle.field
	var inner := screen_field.intersection(view)
	if not inner.has_area():
		return
	var ink := Color("#080b12")
	for margin in [
		Rect2(view.position,Vector2(view.size.x,inner.position.y-view.position.y)),
		Rect2(Vector2(view.position.x,inner.end.y),Vector2(view.size.x,view.end.y-inner.end.y)),
		Rect2(Vector2(view.position.x,inner.position.y),Vector2(inner.position.x-view.position.x,inner.size.y)),
		Rect2(Vector2(inner.end.x,inner.position.y),Vector2(view.end.x-inner.end.x,inner.size.y))
	]:
		if margin.has_area():
			_hud_margins.draw_rect(margin,ink)

func _draw_hit_marker(canvas: CanvasItem,point: Vector2,radius: float,precision: bool) -> void:
	canvas.draw_circle(point, radius + 2.5, Color("#24121b"), true, -1.0, true)
	canvas.draw_circle(point, radius + 1.2, Color("#ff4568"), true, -1.0, true)
	canvas.draw_circle(point, radius, Color.WHITE, true, -1.0, true)
	if precision:
		canvas.draw_arc(point, radius + 6.0, 0.0, TAU, 24, Color("#ffa2b6"), 1.0, true)

func _draw_retained_hit_marker() -> void:
	if not _hud_hit_key.is_empty():
		_draw_hit_marker(_hud_hit_marker,Vector2.ZERO,_hud_hit_key[0],_hud_hit_key[1])
		_hud_hit_draws+=1

func _show_player_hit_marker() -> bool:
	return _reaper_corridor==null and battle!=null and not stress and tactics==null and not _war_test and not _courtyard_core_play

func _draw_hud_motion() -> void:
	var started:=_combat_profile.stamp()
	_hud_motion_draws+=1
	if _show_player_hit_marker():
		if not _perf_retain_hit_marker:
			var point := get_global_transform_with_canvas() * old_player.lerp(bodies[0], _render_fraction())
			var radius := _player_projectile_radius() * get_canvas_transform().get_scale().x
			_draw_hit_marker(_hud_motion,point,radius,_precision_flight())
		_draw_threats()
		if show_battle_debug and not _inspection_visible and not _inspection_native_row.is_empty():
			_hud_motion.draw_set_transform_matrix(get_canvas_transform())
			_draw_native_navigation(_inspection_native_row[0],_inspection_native_row[1])
			_hud_motion.draw_set_transform_matrix(Transform2D.IDENTITY)
		if _inspected_target!=null:
			if not _inspection_native_row.is_empty() and _inspected_target is BattalionBattle.Soldier:
				_hud_motion.draw_set_transform_matrix(get_canvas_transform())
				TroopRangeView.draw_native(_hud_motion,_inspected_target,_inspection_native_row[1],_inspection_native_row[4])
				if show_battle_debug:_draw_native_navigation(_inspection_native_row[0],_inspection_native_row[1])
				_hud_motion.draw_set_transform_matrix(Transform2D.IDENTITY)
			_draw_health_tooltip(get_viewport().get_mouse_position(),_inspected_target)
	_combat_profile.record("hud_motion_draw_cpu",started)

func _draw_hud() -> void:
	_hud_info_draws+=1
	var started := _combat_profile.stamp()
	_draw_hud_impl()
	_combat_profile.record("hud_draw_cpu",started)

func _draw_hud_impl() -> void:
	if _reaper_corridor!=null:
		if _reaper_opening.active:
			_reaper_opening.draw(hud,_font,get_viewport_rect().size,get_canvas_transform()*bodies[0])
			_draw_restart_hint(get_viewport_rect().size,42.0)
			return
		if bool(GameSettings.values.get("show_fps",false)):
			var label:="%d FPS"%_hud_fps
			_draw_hud_tag(Vector2(get_viewport_rect().size.x-HUD_MARGIN-_hud_label_width(label),HUD_MARGIN),label,Color("#c0cde0"))
		_draw_restart_hint(get_viewport_rect().size,42.0)
		return
	if _courtyard_core_play:
		hud.draw_rect(Rect2(0,0,get_viewport_rect().size.x,90),Color("#101624ee"))
		var result := "교전 중"
		if player_hp <= 0.0:
			result = "패배"
		elif battle.counts.y == 0:
			result = "승리" if battle.counts.x > 0 else "무승부"
		elif battle.counts.x == 0:
			result = "패배"
		hud.draw_string(_font,Vector2(24,34),"Engine 5 성 안뜰 실험  |  아군 %d · 적군 %d  |  HP %d  |  %s  |  %d FPS" % [battle.counts.x,battle.counts.y,player_hp,result,Engine.get_frames_per_second()],HORIZONTAL_ALIGNMENT_LEFT,-1,24,Color.WHITE)
		hud.draw_string(_font,Vector2(24,67),"WASD / 방향키 이동  ·  좌클릭 발사  ·  R 재시작  ·  Esc 종료",HORIZONTAL_ALIGNMENT_LEFT,-1,19,Color.WHITE)
		return
	if _war_test:
		_draw_war_test_hud()
		return
	if tactics != null:
		_draw_tactical_hud()
		return
	if battle != null and not stress:
		_draw_campaign_hud()
		return
	if not stress:
		_draw_support_hud()
	hud.draw_rect(Rect2(0, 0, get_viewport_rect().size.x, 122), Color("#101624ee"))
	if encounter != null:
		_draw_counter_hud()
		return
	hud.draw_string(_font, Vector2(48, 48), "MAGICWAR", HORIZONTAL_ALIGNMENT_LEFT, -1, 28, Color.WHITE)
	var status := "STRESS / MOVING ARMIES" if stress else "DUEL"
	if not _playing():
		status = "VICTORY / R to restart" if player_hp > 0.0 else "DEFEAT / R to restart"
	hud.draw_string(_font, Vector2(48, 83), status, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color("#a3bdd8"))
	_draw_meter(Vector2(490, 38), "PLAYER", player_hp, player_target.max_hp, PLAYER_COLOR)
	_draw_meter(Vector2(720, 38), "FOCUS", barriers.mana[0], BarrierSystem.MAX_MANA, Color("#a897ff"))
	if battle != null:
		hud.draw_string(_font, Vector2(950, 38), "ALLIES %d    ENEMIES %d" % [battle.counts.x, battle.counts.y], HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color.WHITE)
	else:
		_draw_meter(Vector2(950, 38), "OPPONENT", boss_hp, DUEL_OPPONENT_HP, ENEMY_COLOR)
	if benchmark or bool(GameSettings.values.get("show_fps",false)):
		hud.draw_string(_font, Vector2(1450, 48), "%d FPS    %d bullets" % [Engine.get_frames_per_second(), bullets.count], HORIZONTAL_ALIGNMENT_LEFT, -1, 23, Color.WHITE)
	var help := "WASD / Arrows   Move     LMB   Fire     RMB   Drag wall     R   Reset     F1   Duel     F2   Stress     F3   Battle     F4   Siege     F6   Tactics"
	hud.draw_string(_font, Vector2(48, 111), help, HORIZONTAL_ALIGNMENT_LEFT, -1, 19, Color("#a3bdd8"))

func _draw_war_test_hud() -> void:
	var width := get_viewport_rect().size.x
	hud.draw_rect(Rect2(0,0,width,112),Color("#101624ed"))
	if _war_mode == "engine5_playable":
		hud.draw_string(_font,Vector2(30,34),"Engine 5  |  아군 %d  적군 %d" % [battle.counts.x,battle.counts.y],HORIZONTAL_ALIGNMENT_LEFT,-1,26,Color.WHITE)
		hud.draw_string(_font,Vector2(30,69),"WASD / 방향키 이동   ·   마우스 왼쪽 공격   ·   R 재시작   ·   5 맵 선택",HORIZONTAL_ALIGNMENT_LEFT,-1,19,Color("#c2d8ed"))
		hud.draw_string(_font,Vector2(width*0.65,34),"%d FPS  |  %.2f ms" % [Engine.get_frames_per_second(),_war_last_ms],HORIZONTAL_ALIGNMENT_LEFT,-1,24,Color.WHITE)
		return
	var mode := _war_mode
	if _war_suite_total > 1:
		mode += "  [%d/%d]" % [_war_suite_offset+_war_suite_total-_war_auto.size(),_war_suite_offset+_war_suite_total]
	var fps := Engine.get_frames_per_second()
	var ink := Color("#89e5af") if fps >= 118 else Color("#ffbd75")
	hud.draw_string(_font,Vector2(30,34),"%d vs %d 전쟁 테스트 · %s" % [_war_total/2,_war_total/2,mode],HORIZONTAL_ALIGNMENT_LEFT,-1,26,Color.WHITE)
	hud.draw_string(_font,Vector2(30,70),"아군 %d / %d     적군 %d / %d     탄막 %d" % [battle.counts.x,_war_total/2,battle.counts.y,_war_total/2,bullets.count],HORIZONTAL_ALIGNMENT_LEFT,-1,23,Color("#c2d8ed"))
	hud.draw_string(_font,Vector2(width*0.57,34),"%d FPS   %.2f ms" % [fps,_war_last_ms],HORIZONTAL_ALIGNMENT_LEFT,-1,28,ink)
	hud.draw_string(_font,Vector2(width*0.57,70),"최대 %.2f ms  |  %s" % [_war_peak_ms,"기록 저장 완료" if _war_report else ("성능 기록 중" if _combat_profile.enabled else "저장 실패")],HORIZONTAL_ALIGNMENT_LEFT,-1,19,Color("#a3bdd8"))
	hud.draw_string(_font,Vector2(30,100),"R 재시작  ·  5 맵 선택  ·  WASD 이동  ·  마우스 공격/방벽  ·  E 소생",HORIZONTAL_ALIGNMENT_LEFT,-1,18,Color("#a3bdd8"))

func _draw_skill_hud() -> void:
	var started := _combat_profile.stamp()
	_draw_skill_hud_impl()
	_combat_profile.record("skill_hud_draw_cpu",started)

func _combat_skill_hud_visible() -> bool:
	return _reaper_corridor==null and battle!=null and not stress and tactics==null

func _update_resource_hud(delta: float) -> void:
	var visible_now:=_combat_skill_hud_visible() and not _perf_legacy_hud
	var became_visible:=visible_now and not _resource_hud.visible
	_resource_hud.visible=visible_now
	_hud_backdrop.visible=visible_now
	if not visible_now:
		return
	var size:=get_viewport_rect().size
	var resized:=size!=_resource_last_size
	if resized or became_visible:
		_resource_last_size=size
		_hud_backdrop.queue_redraw()
	var hp:=Vector2(player_hp,player_target.max_hp)
	_health_feedback.advance(hp.x,hp.y,delta)
	var now:=Time.get_ticks_usec()
	var mana:=barriers.mana[0]
	var dash_seconds:=ceilf(maxf(0.0,dash.ready_at-barriers.clock)*10.0)*0.1
	var effects:=_health_feedback.trail>_health_feedback.hp or _health_feedback.hit_light()>0.0 or _health_feedback.heal_light()>0.0 or (_health_feedback.hp>0.0 and _health_feedback.ratio()<=0.2)
	var changed:=hp!=_resource_last_hp or mana!=_resource_last_mana or dash_seconds!=_resource_last_dash or player_shield.active!=_resource_last_shield
	if resized or became_visible or hp!=_resource_last_hp or player_shield.active!=_resource_last_shield or (now>=_resource_redraw_at and (changed or effects or _resource_effect_live)):
		_resource_redraw_at=now+16667
		_resource_last_hp=hp
		_resource_last_mana=mana
		_resource_last_dash=dash_seconds
		_resource_last_shield=player_shield.active
		_resource_effect_live=effects
		_resource_hud.queue_redraw()

func _draw_hud_backdrop() -> void:
	if _combat_skill_hud_visible() and not _perf_legacy_hud:
		_battle_skill_bar.draw_backdrop(_hud_backdrop,get_viewport_rect().size/_combat_hud_scale)

func _draw_resource_hud() -> void:
	if not _combat_skill_hud_visible() or _perf_legacy_hud:
		return
	var started:=_combat_profile.stamp()
	_battle_skill_bar.draw_live_resources(_resource_hud,_font,get_viewport_rect().size/_combat_hud_scale,_health_feedback,barriers.mana[0],player_shield.active,maxf(0.0,dash.ready_at-barriers.clock))
	_combat_profile.record("resource_hud_draw_cpu",started)

func _update_hud_icons(size: Vector2,available: bool) -> void:
	var retain:=_combat_skill_hud_visible() and not _perf_force_full_hud and not _perf_legacy_hud
	var was_visible:=_hud_icon_base.visible
	_hud_icon_base.visible=retain
	if not retain:
		return
	var signature:=_battle_skill_bar.base_signature(weapons,spells,barriers,available,lightning_field_enabled,_resurrection_available())
	if signature!=_hud_icon_signature or size!=_hud_icon_size or not was_visible:
		_hud_icon_signature=signature
		_hud_icon_size=size
		_hud_icon_base.queue_redraw()

func _draw_hud_icon_base() -> void:
	if not _hud_icon_base.visible or not _combat_skill_hud_visible():
		return
	var started:=_combat_profile.stamp()
	_battle_skill_bar.modern=true
	_battle_skill_bar.draw_retained_bases(_hud_icon_base,get_viewport_rect().size/_combat_hud_scale,_hud_icon_signature)
	_combat_profile.record("skill_icon_draw_cpu",started)

func _draw_skill_hud_impl() -> void:
	if _reaper_corridor!=null:return
	_battle_skill_bar.modern=not _perf_legacy_hud
	if battle == null or stress or tactics != null:
		return
	var size := get_viewport_rect().size / _combat_hud_scale
	var cursor := get_viewport().get_mouse_position() / _combat_hud_scale
	var dash_seconds := maxf(0.0, dash.ready_at - barriers.clock)
	_battle_skill_bar.draw(skill_hud, _font, size, cursor, weapons, spells, barriers, player_shield, _can_use_abilities(),
		Vector2(player_hp, player_target.max_hp), dash_seconds, lightning_field_enabled, _resurrection_available(), _hud_icon_base.visible and not _perf_force_full_hud and not _perf_legacy_hud)

func _draw_campaign_hud() -> void:
	var size := get_viewport_rect().size
	var stage_text := "숲길" if forest_start else "%d / 2   %s" % [stage + 1, BattleStage.TITLES[stage]]
	if _village_active:
		stage_text = village.map_title
	elif _gate_campaign and stage == BattleStage.Stage.MAP_B:
		stage_text = "보스 결투장"
	if _practice:
		stage_text += "   PRACTICE"
	if _engine6_selected:
		if is_instance_valid(_engine6):
			stage_text += "  |  Engine 6.0 (boss adapter)" if _engine6_duel_map() else "  |  Engine 6.0"
		elif _engine6_wants_map():
			stage_text += "  |  Engine 6.0 (entry)"
		elif (_village_active and (village is LordGate or _engine6_duel_map()) and _active_map().cleared) or (_engine6_civilian_map() and _engine6_last_stats.get("exports",0)>0):
			stage_text += "  |  Engine 6.0 (cleared)"
		elif _engine6_failed:
			stage_text += "  |  Engine 6 (import failed - stopped)"
		else:
			stage_text += "  |  Legacy (special encounter)"
	_draw_hud_tag(Vector2(HUD_MARGIN, HUD_MARGIN), stage_text, Color("#d6e2f6"))

	if not (_village_active and village is LORD_DUEL):
		var enemy_width := _hud_label_width("ENEMIES %d" % battle.counts.y)
		_draw_hud_tag(Vector2(size.x - HUD_MARGIN - enemy_width, HUD_MARGIN), "ENEMIES %d" % battle.counts.y, BattalionBattle.ENEMY_COLOR)
		var ally_label := "ALLIES %d" % battle.counts.x
		var deployment_map := _entry_map()
		if deployment_map != null and deployment_map.deployment.pending() > 0:
			ally_label = "\ucd9c\uc804 \ub300\uae30 %d / %d" % [deployment_map.deployment.pending(), battle.counts.x]
		_draw_hud_tag(Vector2(size.x - HUD_MARGIN - enemy_width - 8.0 - _hud_label_width(ally_label), HUD_MARGIN),
			ally_label, BattalionBattle.ALLY_COLOR)
	var metrics_visible: bool = bool(GameSettings.values.get("show_fps",false)) or show_battle_debug
	if metrics_visible:
		var metrics := "%d FPS  /  %d BULLETS" % [_hud_fps,_hud_bullets]
		_draw_hud_tag(Vector2(size.x - HUD_MARGIN - _hud_label_width(metrics), HUD_MARGIN + (0.0 if _village_active and village is LORD_DUEL else 42.0)), metrics, Color("#c0cde0"))
	if show_battle_debug and (forest_start or _village_active):
		var terrain_label := "오브젝트 충돌"
		var clearance_label := "플레이어 이동 제한"
		_draw_hud_tag(Vector2(size.x - HUD_MARGIN - _hud_label_width(terrain_label), HUD_MARGIN + 84.0), terrain_label, Color("#ffb863"))
		_draw_hud_tag(Vector2(size.x - HUD_MARGIN - _hud_label_width(clearance_label), HUD_MARGIN + 126.0), clearance_label, Color("#66dbf2"))

	if _souls != null:
		var soul_label := "영혼 %d" % _souls.balance
		if _soul_display_balance != _souls.balance:
			if _souls.balance > _soul_display_balance:
				_soul_flash_at = CombatEffects.now()
			_soul_display_balance = _souls.balance
		var glow := 1.0 - clampf((CombatEffects.now()-_soul_flash_at)/0.45,0.0,1.0)
		var soul_y := 168.0 if show_battle_debug and (forest_start or _village_active) else ((42.0 if _village_active and village is LORD_DUEL else 84.0) if metrics_visible else (0.0 if _village_active and village is LORD_DUEL else 42.0))
		_draw_hud_tag(Vector2(size.x-HUD_MARGIN-_hud_label_width(soul_label),HUD_MARGIN+soul_y),soul_label,Color("#c5a7f4").lerp(Color.WHITE,glow))
		var soul_map := _entry_map()
		if soul_map != null and soul_map.cleared and barriers.clock-soul_map.cleared_at < HUD_CLEAR_NOTICE_TIME:
			var gained := soul_map.soul_ledger.kill_earned + soul_map.soul_ledger.clear_reward + (SoulEconomy.BOSS_REWARD if soul_map.soul_ledger.boss_paid else 0)
			if gained > 0:
				var reward_label := "스테이지 영혼 +%d" % gained
				_draw_hud_tag(Vector2(size.x-HUD_MARGIN-_hud_label_width(reward_label),HUD_MARGIN+soul_y+42.0),reward_label,Color("#ddc6ff"))

	if _bullet_hell_mode():
		_draw_hud_tag(Vector2(HUD_MARGIN, HUD_MARGIN + 42.0), "CTRL: FOCUS  /  SHIFT: DASH", Color("#f5d1de"))
	_draw_campaign_notice(size)
	var restart_y:=210.0 if show_battle_debug else (126.0 if metrics_visible else 84.0)
	var restart_map:=_entry_map()
	if restart_map!=null and restart_map.cleared and barriers.clock-restart_map.cleared_at<HUD_CLEAR_NOTICE_TIME:restart_y+=42.0
	_draw_restart_hint(size,restart_y)
	if _status_hud_visible():_draw_status_hud(size)
	if shop_open:
		BattleGrowthView.draw(hud, _font, size, weapons.growth, unlocks, true)

# Reuse the 60Hz HUD; no separate redraw node or per-frame draw commands.
func _draw_restart_hint(size:Vector2,y:float)->void:
	if not _protected_restart_enabled() or shop_open or pause_menu.visible:return
	var dead:=player_hp<=0.0
	var map:=_entry_map()
	var new_run:=not dead and _can_start_new_run() and map!=null and map.cleared and not (_village_active and village is LORD_DUEL)
	var label:="[R] \ub2e4\uc2dc \ub3c4\uc804" if dead else ("[R] \uae38\uac8c: \uc0c8 \ud68c\ucc28 \ud655\uc778" if new_run else "[R] \uae38\uac8c: \uc7ac\ub3c4\uc804")
	var width:=minf(size.x-2.0*HUD_MARGIN,_hud_label_width(label)+12.0)
	if width<=0:return
	var point:=Vector2((size.x-width)*0.5,size.y*0.5+38.0) if dead else Vector2(size.x-HUD_MARGIN-width,HUD_MARGIN+y)
	var frame:=Rect2(point,Vector2(width,44.0 if dead else 35.0))
	var ink:=Color("#ffce84")
	hud.draw_rect(frame,Color("#17131fe6"))
	hud.draw_rect(frame,Color(ink,.65),false,1.0)
	var font_size:=24 if dead else 17
	font_size=mini(font_size,maxi(10,floori(font_size*(width-10.0)/maxf(1.0,_font.get_string_size(label,HORIZONTAL_ALIGNMENT_LEFT,-1,font_size).x))))
	hud.draw_string(_font,point+Vector2(0,29 if dead else 23),label,HORIZONTAL_ALIGNMENT_CENTER,width,font_size,ink)
	if _restart_hold_started>=0:
		var bar:=Rect2(frame.position+Vector2(3,frame.size.y-6),Vector2(width-6,3))
		hud.draw_rect(bar,Color("#49404b"))
		hud.draw_rect(Rect2(bar.position,Vector2(bar.size.x*_restart_hold_progress,bar.size.y)),ink)

# Screen-space retained command in the existing campaign HUD refresh.
# No independent frame callback or per-unit work.
func _status_hud_visible()->bool:
	return _can_open_status() and not get_tree().paused and _playing() and not benchmark and not _profile_fixture and not _campaign_profile and not _war_test and not _courtyard_core_play and tactics==null and not upgrade_menu.visible and not run_exchange.visible and not exchange_room.visible and not pause_menu.visible and (_development_maps==null or not _development_maps.visible)

func _status_hud_rect(size: Vector2)->Rect2:
	var y:=HUD_MARGIN+84.0 if size.x<1200.0 or _bullet_hell_mode() else HUD_MARGIN+42.0
	if size.x<720.0:y=HUD_MARGIN+168.0
	return Rect2(Vector2(HUD_MARGIN,y),Vector2(164,35))

func _draw_status_hud(size: Vector2)->void:
	var r:=_status_hud_rect(size)
	var ink:=StatusIcons.functional_accent("book")
	var hovered:=r.has_point(get_viewport().get_mouse_position())
	hud.draw_rect(r,Color("#2d2941") if hovered else Color("#201c30"))
	hud.draw_rect(r,ink if hovered else Color(ink,.65),false,1.0)
	StatusIcons.draw(hud,Rect2(r.position+Vector2(6,5),Vector2(25,25)),"book",ink)
	hud.draw_string(_font,r.position+Vector2(38,24),"상태창",HORIZONTAL_ALIGNMENT_LEFT,66,18,ink)
	var cap:=Rect2(r.position+Vector2(112,6),Vector2(45,23))
	hud.draw_rect(cap,Color("#373144"))
	hud.draw_rect(cap,Color("#77658f"),false,1.0)
	hud.draw_string(_font,cap.position+Vector2(0,17),"Tab",HORIZONTAL_ALIGNMENT_CENTER,cap.size.x,15,Color("#e6edf6"))

func _hud_label_width(label: String) -> float:
	return ceili(_font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 19).x) + 28.0

func _draw_hud_tag(origin: Vector2, label: String, ink: Color, opacity := 1.0) -> void:
	var frame := Rect2(origin, Vector2(_hud_label_width(label), 35.0))
	hud.draw_rect(frame, Color("#0b1120", 0.64 * opacity) if _perf_legacy_hud else Color("#17131f",0.88*opacity))
	if not _perf_legacy_hud:
		hud.draw_rect(frame,Color(BattleSkillBar.FRAME_INK,0.48*opacity),false,1.0)
		hud.draw_rect(Rect2(frame.position+Vector2(1,7),Vector2(3,21)),Color(ink,0.9*opacity))
	hud.draw_line(frame.position + Vector2(0.0, frame.size.y), frame.end, Color(ink, 0.38 * opacity), 1.2, true)
	hud.draw_string(_font, origin + Vector2(14.0, 24.0), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 19, Color(ink, opacity))

func _campaign_notice() -> String:
	if player_hp<=0.0 and _can_retry_campaign_stage():
		return "패배  /  [R] 다시 시작"
	if player_hp>0.0 and _entry_preparing() and barriers.clock<_retry_notice_until:
		return "재도전 / 안전구역 이탈 또는 공격 시 전투 시작"
	if _practice and player_hp>0.0 and barriers.clock<_practice_power_notice_until:
		return "PRACTICE / FULL BUILD  +  ALL ITEMS"
	var settlement := _entry_map()
	if settlement!=null and settlement.native_combat_mode==BattleStage.NativeCombatMode.PROTOTYPE:
		return "프로토타입 / 다음 맵: "+village.exit_label if CampaignRoute.next(_campaign_location())>=0 else "프로토타입 종점 / 소드마스터 미구현"
	if village is CampaignRoute.PROTOTYPE and _village_active and settlement!=null and not _entry_preparing():
		if settlement.cleared:return village.exit_label if village.exit_label!="" else "전투 완료"
		return village.map_title+"  /  남은 병력 %d"%battle.counts.y
	if player_hp > 0.0 and settlement != null and settlement.cleared and not settlement.victory_recruit_notice.is_empty() and barriers.clock - settlement.cleared_at < 2.5:
		return settlement.victory_recruit_notice
	if _run_progression_active() and settlement!=null and settlement.cleared and player_hp>0.0:
		if _village_active and village is LORD_DUEL:
			return "VICTORY / [G] reward / 제국 가도로 이동"
		if _exchange_portal_available():
			return "오른쪽 통로: 보스방 / 차원문: 교역소"
		if _village_active and (village is VillageEntrance or (village is LordGate and (not village.inside or village.hall))):
			return "[G] 전리품 / 다음 스테이지"
	if _playing() and _entry_preparing():
		if _entry_map().entry_edge_distance(bodies[0]) <= 20.0:
			return "경계 이탈 시 전투 시작"
		return "전투 준비 중  /  안전구역 이탈 또는 공격 시 전투 시작"
	if _village_active and village is LORD_DUEL:
		if player_hp <= 0.0:
			return "DEFEAT / R"
		if field_boss != null and field_boss.hp <= 0.0:
			return "VICTORY / hold R"
		return ""
	if _village_active:
		if not _playing():
			return "패배  /  [R] 다시 시작"
		var lord_gate := village as LordGate
		if lord_gate != null:
			return lord_gate.notice()
		if village.ready_to_leave():
			return village.exit_label
		if village.can_raise():
			return "격파 완료 / 아군 편입 준비 중"
		if village.raised:
			return "해골 군대 소생 중"
		return "마을 탐색" if not village.alerted else "마을 전투  /  남은 유닛 %d" % battle.counts.y
	if forest_start:
		if not _playing():
			return "쓰러짐   /   [R] 다시 시작"
		if forest.can_raise():
			return "격파 완료 / 아군 편입 준비 중"
		if forest.recruited:
			return "해골 군단을 이끌고 마을 입구로 이동"
		return "[WASD] 숲길의 일행에 접근" if not forest.alerted else "[좌클릭] 숲길의 일행을 쓰러뜨리기"
	var map := _active_map()
	var labels := PackedStringArray()
	if map.army_rewards != 0 and barriers.clock - map.cleared_at < HUD_CLEAR_NOTICE_TIME:
		for role in ArmyFormation.ROLE_NAMES.size():
			if (map.army_rewards & (1 << role)) != 0:
				labels.append(ArmyFormation.SHORT_NAMES[role])
	var rewards := "   /   %s 숙련도 +%d" % [", ".join(labels), BattleUnlocks.ARMY_CLEAR_XP] if not labels.is_empty() else ""
	if map.victory_revived > 0 and barriers.clock - map.cleared_at < HUD_CLEAR_NOTICE_TIME:
		rewards += "   /   아군 %d기 부활" % map.victory_revived
	if _run_won() or not _playing():
		var status := "VICTORY" if player_hp > 0.0 else "DEFEAT"
		var hint := "F7  PRACTICE MAP B  /  R  NEW RUN" if _practice else "G  FIELD ARSENAL  /  R  NEW RUN"
		return "%s   /   %s%s" % [status, hint, rewards]
	if map.cleared and _gate_campaign and stage == BattleStage.Stage.MAP_A:
		return "보스방으로 이동"
	if map.cleared and barriers.clock - map.cleared_at < HUD_CLEAR_NOTICE_TIME:
		return "MAP CLEARED%s" % rewards if _practice else "MAP CLEARED   /   SURVIVORS +%d GOLD%s" % [map.survival_gold, rewards]
	if field_boss != null and field_boss.hp > 0.0 and not field_boss.active:
		return "VANGUARD IN %ds" % maxi(0, ceili(field_boss.arrives_at - barriers.clock))
	return ""

# A narrow viewport puts the centered boss panel below the left/right
# status tags, leaving precision information and text readable.
static func boss_hud_offset(width: float) -> float:
	return 84.0 if width<1200.0 else (42.0 if width<1600.0 else 0.0)

func _draw_campaign_notice(size: Vector2) -> void:
	var label := _campaign_notice()
	if _playing() and _entry_preparing():
		var width:=minf(620.0,maxf(1.0,size.x-HUD_MARGIN*2.0))
		var frame:=Rect2(Vector2((size.x-width)*0.5,HUD_MARGIN),Vector2(width,53.0))
		hud.draw_rect(frame,Color("#101624e6"))
		var title_size:=mini(19,maxi(10,floori(19.0*(width-16.0)/maxf(1.0,_font.get_string_size(label,HORIZONTAL_ALIGNMENT_LEFT,-1,19).x))))
		var hint:=_inspection_hint()
		var hint_size:=mini(17,maxi(10,floori(17.0*(width-16.0)/maxf(1.0,_font.get_string_size(hint,HORIZONTAL_ALIGNMENT_LEFT,-1,17).x))))
		hud.draw_string(_font,frame.position+Vector2(0,21),label,HORIZONTAL_ALIGNMENT_CENTER,width,title_size,Color("#ffce84"))
		hud.draw_string(_font,frame.position+Vector2(0,43),hint,HORIZONTAL_ALIGNMENT_CENTER,width,hint_size,Color("#a7e0f1"))
		return
	if not label.is_empty():
		var opacity := 1.0
		var map := _active_map()
		if map != null and map.cleared and not _run_won() and _playing() and not _gate_campaign:
			opacity = clampf((HUD_CLEAR_NOTICE_TIME - (barriers.clock - map.cleared_at)) / 0.35, 0.0, 1.0)
		_draw_hud_tag(Vector2((size.x - _hud_label_width(label)) * 0.5, HUD_MARGIN), label, Color("#ffce84"), opacity)
	elif field_boss != null and field_boss.active and field_boss.hp > 0.0:
		var width := minf(size.x * 0.48, 720.0) if field_boss is LORD_DUEL.LordMage else minf(size.x * 0.25, 440.0)
		var origin := Vector2((size.x - width) * 0.5, HUD_MARGIN+(boss_hud_offset(size.x) if field_boss is LORD_DUEL.LordMage else 0.0))
		var panel := Rect2(origin, Vector2(width, 47.0))
		var track := Rect2(origin + Vector2(12.0, 29.0), Vector2(width - 24.0, 12.0 if not _perf_legacy_hud else 6.0))
		var awakened: bool = field_boss is LORD_DUEL.LordMage and field_boss.phase==2
		hud.draw_rect(panel, Color("#280d1d",0.90) if awakened else Color("#17131f", 0.90))
		hud.draw_rect(panel,Color("#e85975",0.82) if awakened else Color(BattleSkillBar.FRAME_INK,0.7),false,1.5)
		var title_text: String="%s  /  %s  /  %.0f / %.0f" % ["AWAKENED LORD MAGE II" if awakened else "LORD MAGE I",LORD_DUEL.LordMage.NAMES[field_boss.spell],field_boss.hp,field_boss.max_hp] if field_boss is LORD_DUEL.LordMage else "VANGUARD"
		var title_size:=mini(19,maxi(10,floori(19.0*(width-16.0)/maxf(1.0,_font.get_string_size(title_text,HORIZONTAL_ALIGNMENT_LEFT,-1,19).x))))
		hud.draw_string(_font,origin+Vector2(0,24),title_text,HORIZONTAL_ALIGNMENT_CENTER,width,title_size,Color("#ffafb9") if awakened else Color("#ffe4b2"))
		hud.draw_rect(track, Color("#39334a"))
		hud.draw_rect(Rect2(track.position, Vector2(track.size.x * clampf(field_boss.hp / field_boss.max_hp, 0.0, 1.0), track.size.y)),
			Color("#e73660") if awakened else BattalionBattle.ENEMY_COLOR)
		hud.draw_rect(track.grow(1),Color("#c49c7f",0.75),false,1.0)

		if field_boss is LORD_DUEL.LordMage:
			hud.draw_line(track.get_center()-Vector2(0,5),track.get_center()+Vector2(0,5),Color("#ffe8bf"),2.0)
			var ink: Color = field_boss.spell_color()
			var status: String = field_boss.defense_label()
			if status.is_empty():
				status = "CASTING" if field_boss.aiming else ("ATTACK" if field_boss.wave > 0 or barriers.clock < field_boss.beam_until else "RECOVERY")
			var status_width:=minf(width,_font.get_string_size(status,HORIZONTAL_ALIGNMENT_LEFT,-1,15).x+28.0)
			var status_box:=Rect2(origin+Vector2((width-status_width)*0.5,48.0),Vector2(status_width,21.0))
			hud.draw_rect(status_box,Color("#17131f",0.9))
			hud.draw_rect(status_box,Color(ink,0.45),false,1.0)
			hud.draw_string(_font,origin+Vector2(0,65),status,HORIZONTAL_ALIGNMENT_CENTER,width,15,ink)
			if field_boss.aiming:
				hud.draw_rect(Rect2(origin+Vector2(12,70),Vector2((width-24)*field_boss.cast_progress(barriers.clock),3)),ink)
			var age: float = barriers.clock-field_boss.awaken_at
			if age>=1.3 and age<2.8:
				var opacity := smoothstep(1.3,1.45,age)*(1.0-smoothstep(2.5,2.8,age))
				var title := "영주 각성  |  PHASE II"
				var banner := Rect2(origin+Vector2(0,79),Vector2(width,37.0))
				hud.draw_rect(banner,Color("#260d20",opacity*0.78))
				hud.draw_line(banner.position,banner.position+Vector2(width,0),Color("#ff657d",opacity*0.9),2.0)
				hud.draw_string(_font,banner.position+Vector2(0,25),title,HORIZONTAL_ALIGNMENT_CENTER,width,22,Color("#ffc3c2",opacity))

func _troop_at(cursor: Vector2, fraction: float) -> BattalionBattle.Soldier:
	var selected: BattalionBattle.Soldier
	var best_distance := INF
	for squad in battle.squads:
		if squad.count == 0:
			continue
		for soldier in squad.soldiers:
			if soldier.hp <= 0.0 or not soldier.active or soldier.deployment_pending:
				continue
			var position := soldier.previous.lerp(soldier.position, fraction)
			var distance := position.distance_squared_to(cursor)
			var radius := soldier.hit_radius + 3.0
			if distance <= radius ** 2 and distance < best_distance:
				best_distance = distance
				selected = soldier
	return selected

func _over_battle_hud(cursor: Vector2) -> bool:
	var viewport := get_viewport_rect()
	return not viewport.has_point(cursor) or BattleSkillBar.screen_rect(viewport.size,_combat_hud_scale).has_point(cursor) or (_status_hud_visible() and _status_hud_rect(viewport.size).has_point(cursor))

func _clear_inspection_input() -> void:
	_inspection_visible = false
	_inspection_cache_key.clear()
	_inspection_cached_info.clear()
	_inspected_target = null
	_inspection_native_row.clear()
	_sync_native_navigation_selection(0)

func _inspection_available() -> bool:
	return battle != null and _playing() and not stress and not benchmark and not _profile_fixture and not _campaign_profile and not _war_test and not _courtyard_core_play and tactics == null and not get_tree().paused and not shop_open and not pause_menu.visible and not upgrade_menu.visible and not run_exchange.visible and not exchange_room.visible and (_development_maps == null or not _development_maps.visible)

func _update_inspection(cursor: Vector2, fraction: float, focused: bool, _now:float=-1.0) -> void:
	if not focused or not _inspection_available():
		_clear_inspection_input()
		return
	_inspection_visible = _entry_preparing()
	_inspected_target = null
	_inspection_native_row.clear()
	# Debug navigation is a separate opt-in path, not a combat tooltip.
	if not _inspection_visible:
		_inspection_cache_key.clear()
		_inspection_cached_info.clear()
		if show_battle_debug and is_instance_valid(_engine6):
			_hovered_target(cursor,fraction)
			_sync_native_navigation_selection(int(_inspection_native_row[0]) if not _inspection_native_row.is_empty() else 0)
		else:
			_sync_native_navigation_selection(0)
		return
	_inspected_target=_hovered_target(cursor,fraction)
	if _inspected_target==null:
		_inspection_cache_key.clear()
		_inspection_cached_info.clear()
	_sync_native_navigation_selection(int(_inspection_native_row[0]) if show_battle_debug and not _inspection_native_row.is_empty() else 0)

func _sync_native_navigation_selection(id: int) -> void:
	if id==_navigation_debug_id:return
	if is_instance_valid(_engine6) and _engine6.host.has_method("campaign_navigation_select"):
		if _engine6.host.call("campaign_navigation_select",id):_navigation_debug_id=id
	else:
		_navigation_debug_id=0

func _inspection_hint() -> String:
	return "유닛에 마우스를 올려 전투 정보를 확인하세요."

func _hovered_target(cursor: Vector2, fraction: float) -> CombatTarget:
	if _over_battle_hud(cursor) or stroke != null:
		return null
	var world_cursor := get_canvas_transform().affine_inverse() * cursor
	var soldier: BattalionBattle.Soldier
	var center := Vector2.INF
	if is_instance_valid(_engine6):
		if _engine6.host.has_method("campaign_inspect_at"):
			_inspection_native_row = _engine6.host.call("campaign_inspect_at",world_cursor,fraction)
			if not _inspection_native_row.is_empty():
				soldier = _engine6.record_for(int(_inspection_native_row[0]))
				center = _inspection_native_row[1]
	else:
		soldier = _troop_at(world_cursor,fraction)
		if soldier != null:center = soldier.previous.lerp(soldier.position,fraction)
	if field_boss != null and field_boss.hp > 0.0 and (field_boss.active or (_entry_preparing() and field_boss is LORD_DUEL.LordMage)):
		var boss_position := field_boss.previous.lerp(field_boss.position, fraction) + field_boss.attack_center() - field_boss.position
		var distance := world_cursor.distance_squared_to(boss_position)
		if distance <= (field_boss.attack_radius() + 4.0) ** 2 and (soldier == null or distance <= world_cursor.distance_squared_to(center)):
			_inspection_native_row.clear()
			return field_boss
	return soldier

const InspectionData = preload("res://ui/combat/unit_inspection_data.gd")
const InspectionView = preload("res://ui/combat/unit_inspection_view.gd")

func _inspection_info(target: CombatTarget) -> Dictionary:
	var native_row: Array=_inspection_native_row if target is BattalionBattle.Soldier else []
	return InspectionData.describe(target,battle,forest if forest_start else null,village if _village_active else null,native_row,_engine6_wants_map() or is_instance_valid(_engine6))

func _draw_health_tooltip(cursor: Vector2, target: CombatTarget) -> void:
	var viewport := get_viewport_rect().size
	var rank:int=target.army_rank if target is BattalionBattle.Soldier else 0
	var phase:int=target.phase if target is LORD_DUEL.LordMage else 0
	var bonus:float=target.support.attack_bonus(battle.clock) if target is BattalionBattle.Soldier else 0.0
	var key:Array=[target.get_instance_id(),target.hp,target.max_hp,rank,phase,bonus,_inspection_native_row[2] if _inspection_native_row.size()>5 else 0,_inspection_native_row[5] if _inspection_native_row.size()>5 else 0]
	if key!=_inspection_cache_key:
		_inspection_cache_key=key
		_inspection_cached_info=_inspection_info(target)
	var info:=_inspection_cached_info
	var ink := BattalionBattle.ALLY_COLOR if target.team == 0 else BattalionBattle.ENEMY_COLOR
	# Reserve the common preparation notice and existing top HUD.
	var top := HUD_MARGIN+124.0
	var bottom := BattleSkillBar.screen_rect(viewport,_combat_hud_scale).position.y-8.0
	var safe := Rect2(Vector2(6.0,top),Vector2(maxf(0.0,viewport.x-12.0),maxf(0.0,bottom-top)))
	InspectionView.draw(_hud_motion,_font,cursor,safe,info,ink)

func _draw_tactical_hud() -> void:
	var size := get_viewport_rect().size
	var clock := barriers.clock
	hud.draw_rect(Rect2(0, 0, size.x, 142), Color("#101624"))
	hud.draw_string(_font, Vector2(48, 47), "MAGICWAR / TACTICAL TRIAL", HORIZONTAL_ALIGNMENT_LEFT, -1, 26, Color.WHITE)
	var status: String = TacticalTrial.PHASES[tactics.phase]
	if tactics.won:
		status = "VICTORY / R RESTART"
	elif player_hp <= 0.0:
		status = "DEFEAT / R RESTART"
	hud.draw_string(_font, Vector2(48, 82), "%d / 3   %s" % [tactics.phase + 1, status], HORIZONTAL_ALIGNMENT_LEFT, -1, 19, TacticalView.GOLD)
	_draw_meter(Vector2(555, 45), "PLAYER", player_hp, player_target.max_hp, PLAYER_COLOR)
	var survivors := 0
	for ally in tactics.allies:
		if ally.hp > 0.0:
			survivors += 1
	hud.draw_string(_font, Vector2(800, 51), "ALLIES  %d / %d" % [survivors, tactics.allies.size()], HORIZONTAL_ALIGNMENT_LEFT, -1, 22, TacticalView.MINT)
	if clock < tactics.notice_until:
		hud.draw_string(_font, Vector2(1090, 51), tactics.notice, HORIZONTAL_ALIGNMENT_LEFT, -1, 23, TacticalView.PURPLE)
	_draw_meter(Vector2(1400, 45), "FOCUS", barriers.mana[0], 100.0, Color("#a897ff"))
	var hint := "RMB  Draw wall     Q  Lightning     E  Golem     F  Blink to cursor     R  Restart     F3  Army     F4  Siege"
	hud.draw_string(_font, Vector2(48, 116), hint, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color("#a3bdd8"))
	TacticalView.draw_bar(hud, _font, size, support_ready_at, spells.ready, clock)

func _draw_support_hud() -> void:
	var size := get_viewport_rect().size
	var start := Vector2(size.x * 0.5 - 225.0, size.y - 62.0)
	for skill in support_ready_at.size():
		var point := start + Vector2(skill * 152.0, 0.0)
		var remaining := maxf(0.0, support_ready_at[skill] - barriers.clock)
		var ink: Color = SupportStatus.COLORS[skill]
		hud.draw_rect(Rect2(point, Vector2(144.0, 42.0)), Color("#101624ed"))
		hud.draw_rect(Rect2(point, Vector2(144.0, 42.0)), Color(ink, 0.45 if remaining > 0.0 else 0.85), false, 1.5)
		var label := "%d  %s" % [skill + 1, SupportStatus.LABELS[skill]]
		hud.draw_string(_font, point + Vector2(10.0, 25.0), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 17, ink)
		var ready := "%.0fs" % ceilf(remaining) if remaining > 0.0 else "READY"
		hud.draw_string(_font, point + Vector2(87.0, 25.0), ready, HORIZONTAL_ALIGNMENT_RIGHT, 47, 14, Color.WHITE)

func _draw_counter_hud() -> void:
	var status: String = CounterEncounter.WAVE_NAMES[encounter.phase]
	if encounter.won:
		status = "VICTORY / %.0fs / R to restart" % encounter.finish_at
	elif player_hp <= 0.0:
		status = "DEFEAT / R to restart"
	elif encounter.intermission():
		status = "NEXT FORMATION INCOMING"
	hud.draw_string(_font, Vector2(48, 43), "MAGICWAR / COUNTER SIEGE", HORIZONTAL_ALIGNMENT_LEFT, -1, 25, Color.WHITE)
	hud.draw_string(_font, Vector2(48, 76), "%d / 3    %s" % [encounter.phase + 1, status], HORIZONTAL_ALIGNMENT_LEFT, -1, 19, Color("#ffb36b"))
	_draw_meter(Vector2(490, 36), "PLAYER", player_hp, player_target.max_hp, PLAYER_COLOR)
	_draw_meter(Vector2(720, 36), "MANA", barriers.mana[0], 100.0, Color("#a897ff"))
	_draw_meter(Vector2(950, 36), "ARTILLERY", encounter.artillery_health, CounterEncounter.ARTILLERY_HP, COVER_COLOR)
	var prompt := "Block an orange volley to charge a counter."
	if encounter.has_charge(barriers.clock):
		prompt = "COUNTER READY   Click LMB   %.1fs" % (encounter.charge_until - barriers.clock)
	hud.draw_string(_font, Vector2(1200, 47), prompt, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color("#e7bfff"))
	var wall_mode := "drag wall"
	var controls := "WASD / Arrows  Move     LMB  Fire     RMB  %s     R  Restart     F1  Duel     F2  Stress     F3  Army     F4  Siege" % wall_mode
	hud.draw_string(_font, Vector2(48, 108), controls, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color("#a3bdd8"))

func _draw_threats() -> void:
	if stress or forest_start or _village_active:
		return
	var screen := get_viewport_rect()
	var safe := Rect2(Vector2(35, 80), screen.size - Vector2(70, 115))
	if stage == BattleStage.Stage.MAP_A and _can_switch_map(BattleStage.Stage.MAP_B) and _exit_clear_age()>=ExitZone.OPEN_TIME:
		var link := BattleStage.link_center(stage, battle.field)
		var exit_ink:=ExitZone.destination_ink(_forward_destination(0))
		var link_screen := get_canvas_transform() * link
		_draw_threat_arrow(link_screen, screen, safe, exit_ink)
		if not screen.has_point(link_screen):
			var label := link_screen.clamp(safe.position + Vector2(65, 0), safe.end - Vector2(65, 0))
			var title := "보스" if _gate_campaign else "Map B"
			_hud_motion.draw_string(_font, label + Vector2(-60, -18), title, HORIZONTAL_ALIGNMENT_CENTER, 120, 17, exit_ink)
	if _active_map().cleared:
		return
	var objective := field_boss.position if field_boss != null and field_boss.hp > 0.0 else battle.nearest_threat(bodies[0])
	_draw_threat_arrow(get_canvas_transform() * objective, screen, safe, Color("#ffcd79"))
	for squad in battle.squads:
		if squad.team == 0 or squad.count == 0 or (squad.waypoint == Vector2.ZERO and squad.state != BattalionBattle.State.AIM):
			continue
		_draw_threat_arrow(get_canvas_transform() * squad.center, screen, safe, ENEMY_COLOR)

func _draw_threat_arrow(point: Vector2, screen: Rect2, safe: Rect2, color: Color) -> void:
	if screen.has_point(point):
		return
	var edge := point.clamp(safe.position, safe.end)
	var axis := edge.direction_to(point)
	var across := axis.orthogonal()
	_hud_motion.draw_colored_polygon(PackedVector2Array([edge + axis * 12, edge - axis * 8 + across * 9, edge - axis * 8 - across * 9]), color)

func _draw_meter(origin: Vector2, label: String, value: float, maximum: float, color: Color) -> void:
	var amount := str(ceili(value)) if label == "MANA" or label == "FOCUS" else CombatHealthView.format_amount(value)
	hud.draw_string(_font, origin, "%s  %s" % [label, amount], HORIZONTAL_ALIGNMENT_LEFT, -1, 18, color)
	hud.draw_rect(Rect2(origin + Vector2(0, 8), Vector2(180, 6)), Color("#314764"))
	hud.draw_rect(Rect2(origin + Vector2(0, 8), Vector2(180 * value / maximum, 6)), color)

func _report_benchmark() -> void:
	frame_times.sort()
	var size := frame_times.size()
	var total := 0.0
	var over := 0
	for ms in frame_times:
		total += ms
		if ms > 1000.0 / 120.0:
			over += 1
	print("MAGICWAR benchmark bodies=%d bullets=%d size=%s avg_fps=%.1f p99_ms=%.2f max_ms=%.2f over_8.33ms=%d/%d max_tick_ms=%.2f" % [battle.counts.x + battle.counts.y, bullets.count, get_window().size, 1000.0 * size / total, frame_times[ceili(size * 0.99) - 1], frame_times[-1], over, size, worst_tick])
	get_tree().quit()

# Normal campaign and interactive Practice share the same progression.
# Only explicit measurement fixtures and non-campaign stress modes opt out.
func _run_progression_active() -> bool:
	return _souls!=null and not _fixed_work_progression_disabled and not stress and not benchmark and not _war_test and not _campaign_profile and not _profile_fixture and (forest_start or _village_active)

func _run_visit(map: BattleStage) -> Dictionary:
	if not _run_progression_active() or map==null or not map.cleared or player_hp<=0.0:return {}
	var reward: bool=CampaignRoute.reward_at(_campaign_location())
	var shop: bool=_next_village_is_boss()
	if not reward and not shop:return {}
	return run_items.visit(map.recruitment_seed,reward,shop)

# Reward remains separate from an optional peaceful exchange visit.
func _open_run_exchange() -> bool:
	if exchange_room.visible:return false
	var v:=_run_visit(_entry_map())
	if v.is_empty() or v.claimed:return false
	run_exchange.display("reward",v.reward,[],run_items,_souls)
	_exchange_visit=v
	_exit_zone.reset()
	_pause_combat()
	return true

func _exit_progression_pending() -> bool:
	var v:=_run_visit(_entry_map())
	return not v.is_empty() and not v.claimed

# Pure availability query: never draw loot or create visits from rendering.
func _exchange_portal_present() -> bool:
	return _run_progression_active() and _next_village_is_boss() and player_hp>0.0 and not exchange_room.visible

func _exchange_portal_available() -> bool:
	return _exchange_portal_present() and _exit_clear_age()>=ExitZone.OPEN_TIME and village.ready_to_leave() and not is_instance_valid(_engine6)

func _try_enter_exchange_room() -> bool:
	if not _can_use_abilities() or not _exchange_portal_available() or not ExitZone.ellipse_contains(bodies[0],EXCHANGE_PORTAL_CENTER,Vector2(EXCHANGE_PORTAL_RADIUS,EXCHANGE_PORTAL_RADIUS*ExitZone.PORTAL_ASPECT)):return false
	var map:=_entry_map()
	var v:=_run_visit(map)
	if v.is_empty() or v.visited:return false
	if not v.claimed:return _open_run_exchange()
	run_items.prepare_room(v)
	_room_visit=v
	_room_source=map
	_exit_zone.reset()
	_pause_combat()
	exchange_room.enter(v.guests,_souls)
	return true

func _room_interaction(id:String) -> void:
	if not exchange_room.visible or exchange_room.blocked or _room_visit.is_empty() or _entry_map()!=_room_source:return
	var v:=_room_visit
	var near:=exchange_room.nearby()
	if id=="exit" and near=="exit":
		_leave_exchange_room()
		return
	if id=="merchant" and near=="merchant":
		run_items.prepare_shop(v)
		run_exchange.display("shop",v.stock,v.sold,run_items,_souls)
	elif id=="librarian" and near=="librarian" and v.guests.has(id):
		run_items.prepare_library(v)
		if not v.library_sold.is_empty():
			exchange_room.feedback("이번 방문에서는 이미 마법서를 구매했습니다.")
			return
		run_exchange.display("library",v.library_stock,v.library_sold,run_items,_souls)
	elif id=="gambler" and near=="gambler" and v.guests.has(id):
		if v.gambled:
			exchange_room.feedback("이미 운명을 시험했습니다.")
		elif run_items.candidates().is_empty() or _souls.balance<run_items.GAMBLE_COST:
			exchange_room.feedback("영혼 부족 또는 남은 아이템 없음")
		else:
			exchange_room.confirm_gamble=true
			exchange_room.feedback("영혼 30개로 무작위 아이템 획득 / G키로 확정, ESC 취소")
		return
	elif id=="gamble_confirm" and near=="gambler" and exchange_room.confirm_gamble:
		exchange_room.confirm_gamble=false
		var item:=run_items.gamble(v,_souls)
		if item.is_empty():exchange_room.feedback("교환 실패");return
		_apply_run_item(item)
		exchange_room.feedback("획득: "+String(run_items.definition(item).name))
		return
	else:return
	_exchange_visit=v
	exchange_room.blocked=true

func _leave_exchange_room() -> void:
	if not exchange_room.visible or exchange_room.blocked or _entry_map()!=_room_source or not village.ready_to_leave():return
	_room_visit.visited=true
	exchange_room.leave()
	_room_visit={}
	_room_source=null
	_resume_combat()
	# Same production transfer pipeline as the direct boss exit.
	_leave_village()

func _grant_practice_full_build() -> bool:
	# _practice alone is insufficient: a normal campaign boss retry also
	# sets that flag. Require an actual development-map session.
	if not _developer_build or not _practice or _development_location==DevelopmentMapMenu.Location.CAMPAIGN:
		return false
	if not _run_progression_active() or not _can_use_abilities() or get_tree().paused:
		return false
	if _development_maps==null or _development_maps.visible:return false
	var added:=run_items.grant_practice_full_build()
	# Apply each changed family once using the same effects as earned items.
	# Repeated presses never clear live native beams or duplicate items.
	for id in ["beam_4","circles_4","speed_4"]:
		if added.has(id):_apply_run_item(id)
	for id: String in added:
		if run_items.SINGLE.has(id):_apply_run_item(id)
	if weapons.selected!=BattleWeapons.Weapon.VOLLEY:
		weapons.selected=BattleWeapons.Weapon.VOLLEY
		weapons.volley.cancel_pending()
	_practice_power_notice_until=barriers.clock+2.0
	return true

func _apply_run_item(id: String) -> void:
	var d: Dictionary=run_items.definition(id)
	match String(d.series):
		"beam": _equip_arcane_projectile(ArcaneVolley.Projectile.BEAM,int(d.rank))
		"shell": _equip_arcane_projectile(ArcaneVolley.Projectile.SHELL,int(d.rank))
		"circles": _set_arcane_rank(int(d.rank))
		"speed":
			weapons.volley.cast_speed=1.0+float(d.rank)*.1
			weapons.volley.cancel_pending()
		"tracking": _set_arcane_tracking(true)
		"ricochet": _set_arcane_ricochet(true)
		"slow": _set_arcane_slow(true)
		"health":
			player_target.max_hp+=5.0
			player_hp=minf(player_target.max_hp,player_hp+5.0)
			if is_instance_valid(_engine6) and not _engine6_duel_map():
				var support_shield := player_support.shield if player_support.shielded(barriers.clock) else 0.0
				if not _engine6.host.campaign_player_support(support_shield,5.0,player_target.max_hp):
					push_error("Engine 6 health item state rejected")
		"flight": _set_responsive_flight(true)
		"lightning": _set_lightning_field(true)
		"crown": _recruitment_override_percent=100
	if String(d.series) in ["beam","shell","circles","speed","tracking","ricochet","slow"]:
		weapons.selected=BattleWeapons.Weapon.VOLLEY
		weapons.volley.cancel_pending()

func _exchange_option(id: String) -> void:
	if not run_exchange.visible or _exchange_visit.is_empty():return
	var v:=_exchange_visit
	if run_exchange.mode=="reward":
		if not run_items.choose(v,id):
			run_exchange.feedback("선택할 수 없는 보상입니다.")
			return
		_apply_run_item(id)
		_close_run_exchange()
	elif run_exchange.mode=="library":
		if not exchange_room.visible or not run_items.buy_library(v,id,_souls):
			run_exchange.feedback("영혼 부족 또는 구매 불가 상품")
			return
		_apply_run_item(id)
		_close_run_exchange()
		exchange_room.feedback("구매 완료 / "+String(run_items.definition(id).name))
	else:
		if not exchange_room.visible or not run_items.buy(v,id,_souls):
			run_exchange.feedback("영혼 부족 또는 구매 불가 상품")
			return
		_apply_run_item(id)
		run_exchange.display("shop",v.stock,v.sold,run_items,_souls)
		run_exchange.feedback("구매 완료 / "+String(run_items.definition(id).name))

func _exchange_refresh() -> void:
	if not exchange_room.visible or not run_exchange.visible or run_exchange.mode!="shop":return
	if run_items.refresh(_exchange_visit,_souls):
		run_exchange.display("shop",_exchange_visit.stock,_exchange_visit.sold,run_items,_souls)
	else:run_exchange.feedback("새로고침 불가 / 영혼 부족 또는 남은 상품 없음")

func _close_run_exchange() -> void:
	if not run_exchange.visible:return
	var v:=_exchange_visit
	if run_exchange.mode=="reward" and not v.is_empty():v.claimed=true
	run_exchange.hide()
	_exchange_visit={}
	_exit_zone.reset()
	_resume_combat()

func _sync_run_status() -> void:
	upgrade_menu.run_items=run_items
	upgrade_menu.status_player_rows=PackedStringArray([
		"체력 %.0f / %.0f" % [player_hp,player_target.max_hp],
		"마나 %.0f / %.0f" % [barriers.mana[0],BarrierSystem.MAX_MANA],
		"이동 속도 %.0f / 즉응 이동 %s" % [FLIGHT_SPEED,"활성" if responsive_flight else "기본"],
		"영혼 %d" % (_souls.balance if _souls!=null else 0),
		"Q : %s" % ("뇌전 결계" if lightning_field_enabled else "번개"),
		"E : 반경 360 / 재사용 30초 / 아군 소생",
		"F : 순간이동 / 재사용 10초",
	])
	var volley:=weapons.volley
	upgrade_menu.status_weapon_rows=PackedStringArray([
		"현재 무기 : "+["관통 레이저","비전 연사","부채꼴 화염"][weapons.selected],
		"공격 형태 : "+["마법탄","광선","포격"][volley.projectile_type()],
		"광선 마법 %d / 4" % volley.beam_rank,
		"포격 마법 %d / 4" % volley.shell_rank,
		"다중 영창 %d / 4" % volley.rank,
		"신속 영창 %d / 4 (발사 속도 +%.0f%%)" % [run_items.rank_of("speed"),(volley.cast_speed-1.0)*100],
		"자동 추적 : "+("획득" if volley.auto_tracking else "미획득"),
		"반향 마법 : "+("획득" if volley.ricochet else "미획득"),
		"감속 각인 : "+("획득" if volley.slow_sigil else "미획득"),
	])
	var role_names: Dictionary={BattalionBattle.Role.WARRIOR:"스켈레톤 전사",BattalionBattle.Role.SKELETON:"스켈레톤",BattalionBattle.Role.RANGED:"궁수",BattalionBattle.Role.SHIELD:"방패병",BattalionBattle.Role.MAGE:"마법병",BattalionBattle.Role.CLERIC:"사제",BattalionBattle.Role.KNIGHT:"기사",BattalionBattle.Role.GIANT_SKELETON:"거대 스켈레톤"}
	var living: Dictionary={}
	var totals: Dictionary={}
	var reserves: Dictionary={}
	var ranks: Dictionary={}
	if battle!=null:
		for squad in battle.squads:
			if squad.team!=0:continue
			for u in squad.soldiers:
				if not u.undead:continue
				ranks[u.field_role]=maxi(int(ranks.get(u.field_role,0)),u.army_rank)
				var hp: float=u.hp
				if is_instance_valid(_engine6) and _engine6.ids_by_unit.has(u):
					var row: Array=_engine6.host.campaign_unit(_engine6.ids_by_unit[u])
					if not row.is_empty():hp=float(row[4])
				totals[u.field_role]=int(totals.get(u.field_role,0))+1
				living[u.field_role]=int(living.get(u.field_role,0))+int(hp>0.0)
				if hp>0.0 and u.deployment_pending:reserves[u.field_role]=int(reserves.get(u.field_role,0))+1
	var rows:=PackedStringArray(["현재 지역 : "+upgrade_menu.army_location])
	var total:=0
	var live:=0
	for role in totals:
		total+=int(totals[role])
		live+=int(living[role])
	rows.append("군단 전체 %d / 생존 %d / 전사 %d" % [total,live,total-live])
	for role in role_names:
		rows.append("%s : 생존 %d / 전체 %d" % [role_names[role],int(living.get(role,0)),int(totals.get(role,0))])
	upgrade_menu.status_army_rows=rows
	var army_rows:Array=[]
	for role in upgrade_menu.dashboard.ROLES:
		var role_live:=int(living.get(role,0))
		var reserve:=int(reserves.get(role,0))
		army_rows.append({"live":role_live-reserve,"dead":int(totals.get(role,0))-role_live,"reserve":reserve})
	upgrade_menu.dashboard.capture(self,army_rows,ranks)

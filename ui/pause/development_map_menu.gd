class_name DevelopmentMapMenu
extends Control

signal map_selected(location: int)
signal close_requested
signal crowd_spacing_changed(enabled: bool)
signal group_ai_changed(enabled: bool)
signal group_fire_changed(enabled: bool)
signal group_movement_changed(enabled: bool)
signal native_motion_changed(enabled: bool)
signal war_selected(total: int, mode: String, uncapped: bool, replenish: bool)

enum Location { CAMPAIGN, FOREST_PATH, VILLAGE_ENTRANCE, VILLAGE_A, LORD_GATE, LORD_COURTYARD, LORD_HALL, LORD_DUEL, WAR_TEST, WAR_TEST_BASELINE }

const CHOICES := [
	["정상 시나리오 시작", "숲길부터 순서대로 플레이"],
	["숲길", "첫 전투  ·  아군 없음"],
	["마을 입구", "첫 경비 병력"],
	["마을 A", "마을 전투"],
	["영주성 성문 앞", "수비대 9기"],
	["영주성 안뜰", "내부 입장"],
	["영주성 알현실", "수비대 15기"],
	["영주 결투장", "보스전"],
]

var preferences_path := "user://development_map.cfg"
var _buttons: Array[Button] = []
var _war_count: OptionButton
var _campaign_ai: OptionButton
var _campaign_record: CheckBox
var _campaign_render_batch: CheckBox
var _loot_count: OptionButton
var _war_uncapped: CheckBox
var _war_replenish: CheckBox
var _war_deep_ai: CheckBox
var _crowd_spacing: CheckBox
var _group_ai: CheckBox
var _group_fire: CheckBox
var _group_movement: CheckBox
var _native_motion: CheckBox
var _optimization_panel: VBoxContainer
var _optimization_toggle: Button
var _menu_scroll: ScrollContainer
var _menu_content: VBoxContainer
const WAR_COUNTS := [100,200,300,500,1000,2000]
const WAR_MODES := ["director_serial","director_thread","director_courtyard","baseline","campaign_current","engine5_auto","engine5_scale","engine5_bridge_profile","engine5_core_serial","engine5_core_thread","engine5_core_no_troops","engine4_auto","engine4_scale","engine4_state","engine4_resident","engine4_shadow","engine4_planned","engine4_planned_shadow","engine4_direct_shadow","engine4_full","engine4_thread","engine4_no_troops","engine3_auto","engine3_scale","engine3_slots","engine3_snapshot","engine3_pose_shadow","engine3_batch","engine3_motion_shadow","engine3_motion","engine3_async_shadow","engine3_async","engine3_full","engine3_full_batch","engine3_full_async","engine3_no_troops","engine3_frozen_legacy","engine3_frozen_native","engine2_proven","engine2_open_nav","engine2_motion_shadow","engine2_motion","engine2_canvas_native","engine2_full_motion","engine2_proven_motion","engine2_world","engine2_world_4","engine2_world_shadow","engine2_canvas","engine2_full","engine2_full_4","engine2_frame_only","engine2_no_troops","engine2_frozen","engine2_auto","engine2_resume_auto","engine2_scale","target","movement","ward","rear","mesh","shader","optimized","recommended","army","parallel","ordered","next_gen","ward_batch","ward_batch_parallel","ward_batch_2","ward_batch_6","army_only","ward_score_only","ward_victims_only","health_only","ordered_atlas","ward_grouped","ward_grouped_2","ward_grouped_4","ward_grouped_6","ward_combined","ward_combined_4","skeleton_batch","approach_batch","skeleton_motion","skeleton_combined","local_queries","retained_pose","retained_mesh","focused_all","auto_legacy","scale_auto","auto"]


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_WHEN_PAUSED
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var font := SystemFont.new()
	font.font_names = PackedStringArray(["Malgun Gothic", "Noto Sans CJK KR", "Apple SD Gothic Neo"])
	theme = Theme.new()
	theme.default_font = font
	theme.default_font_size = 21
	theme.set_stylebox("normal", "Button", _frame(Color("#172439"), Color("#324861")))
	theme.set_stylebox("hover", "Button", _frame(Color("#263b52"), Color("#81bac1")))
	theme.set_stylebox("pressed", "Button", _frame(Color("#28424e"), Color("#a9e6d3")))
	var focus := _frame(Color.TRANSPARENT, Color("#9ee0cb"))
	focus.border_width_left = 4
	theme.set_stylebox("focus", "Button", focus)

	var shade := ColorRect.new()
	shade.color = Color("#080e1ae8")
	add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel := PanelContainer.new()
	panel.custom_minimum_size.x = 0
	var surface := _frame(Color("#101a29"), Color("#53738b"))
	surface.content_margin_left = 29
	surface.content_margin_right = 29
	surface.content_margin_top = 18
	surface.content_margin_bottom = 18
	surface.shadow_size = 15
	surface.shadow_color = Color("#00000097")
	panel.add_theme_stylebox_override("panel", surface)
	center.add_child(panel)
	_menu_scroll = ScrollContainer.new()
	_menu_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_menu_scroll.follow_focus = true
	panel.add_child(_menu_scroll)
	var column := VBoxContainer.new()
	_menu_content=column
	column.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation", 5)
	_menu_scroll.add_child(column)
	resized.connect(_resize_menu)
	column.add_child(_label("개발용 맵 선택", 33, Color("#edf3fb")))
	column.add_child(_label("개별 맵 테스트는 임시 프로필로 실행돼요.", 18, Color("#aebfd4")))

	_campaign_ai=OptionButton.new()
	_campaign_ai.add_item("기존 캠페인 AI")
	_campaign_ai.add_item("중앙 통제 AI + 일괄 실행기 (실험)")
	_campaign_ai.add_item("중앙 통제 AI (이전 실행기)")
	_campaign_ai.add_item("데이터 지향 상주형 실행기 (실험)")
	_campaign_ai.add_item("네이티브 해골병 전투 (실험)")
	_campaign_ai.add_item("Engine 6.0 성문·안뜰·알현실 (실험)")
	_campaign_ai.tooltip_text="선택한 실제 캠페인 맵부터 적용. 기존 스킬·보상 사용."
	column.add_child(_campaign_ai)
	_campaign_record=CheckBox.new()
	_campaign_record.text="실제 캠페인 맵 성능 기록 (최대 20초)"
	_campaign_record.tooltip_text="전투 진입부터 측정. 클리어·일시 정지 시 종료. 기존 FPS 설정 유지."
	column.add_child(_campaign_record)
	_campaign_render_batch=CheckBox.new()
	_campaign_render_batch.text="유닛 렌더링 일괄 처리 (비교 실험)"
	_campaign_render_batch.tooltip_text="기존 스프라이트와 가림 순서 유지. 실제 화면 검증 전 기본 OFF."
	column.add_child(_campaign_render_batch)
	for index in Location.WAR_TEST:
		var choice: Array = CHOICES[index]
		var button := Button.new()
		button.text = choice[0]
		button.tooltip_text = choice[1]
		button.custom_minimum_size.y = 34
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.pressed.connect(_select.bind(index))
		column.add_child(button)
		_buttons.append(button)
	for index in _buttons.size():
		var button := _buttons[index]
		button.focus_neighbor_top = button.get_path_to(_buttons[posmod(index - 1, _buttons.size())])
		button.focus_neighbor_bottom = button.get_path_to(_buttons[(index + 1) % _buttons.size()])
	var loot_row := HBoxContainer.new()
	column.add_child(loot_row)
	loot_row.add_child(_label("희귀 보물 유닛 (개별 맵)",18,Color("#aebfd4")))
	_loot_count = OptionButton.new()
	for entry in ["랜덤 (5%)","0명 강제","1명 강제","2명 강제"]:
		_loot_count.add_item(entry)
	loot_row.add_child(_loot_count)
	column.add_child(HSeparator.new())
	column.add_child(_label("성능 테스트",18,Color("#aebfd4")))
	var war := HBoxContainer.new()
	column.add_child(war)
	_war_count = OptionButton.new()
	for count in WAR_COUNTS:
		_war_count.add_item("%d vs %d" % [count/2,count/2])
	_war_count.select(1)
	war.add_child(_war_count)
	var run := Button.new()
	run.text = "전쟁 테스트 실행"
	run.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	run.pressed.connect(_run_war)
	war.add_child(run)
	var director := Button.new()
	director.text = "중앙 통제 전쟁 테스트 (실험)"
	director.pressed.connect(func() -> void: war_selected.emit(WAR_COUNTS[_war_count.selected],"director_serial",_war_uncapped.button_pressed,_war_replenish.button_pressed))
	column.add_child(director)
	var courtyard := Button.new()
	courtyard.text = "중앙 통제 안뜰 100 vs 100 (플레이 실험)"
	courtyard.pressed.connect(func() -> void: war_selected.emit(200,"director_courtyard",true,false))
	column.add_child(courtyard)
	var flags := HBoxContainer.new()
	column.add_child(flags)
	_war_uncapped = CheckBox.new()
	_war_uncapped.text = "FPS 제한 해제"
	_war_uncapped.button_pressed = true
	flags.add_child(_war_uncapped)
	_war_replenish = CheckBox.new()
	_war_replenish.text = "병력 자동 보충"
	_war_replenish.button_pressed = true
	flags.add_child(_war_replenish)
	_war_deep_ai = CheckBox.new()
	_war_deep_ai.text = "정밀 AI 기록 (계측 부하 포함)"
	column.add_child(_war_deep_ai)
	column.add_child(HSeparator.new())
	_optimization_toggle=Button.new()
	_optimization_toggle.text="▸ 최적화 비교 설정"
	_optimization_toggle.alignment=HORIZONTAL_ALIGNMENT_LEFT
	_optimization_toggle.toggle_mode=true
	column.add_child(_optimization_toggle)
	_optimization_panel=VBoxContainer.new()
	_optimization_panel.add_theme_constant_override("separation",3)
	column.add_child(_optimization_panel)
	_optimization_panel.hide()
	_optimization_toggle.toggled.connect(_toggle_optimizations)
	_crowd_spacing = CheckBox.new()
	_crowd_spacing.text = "병사 간격 개선"
	_crowd_spacing.toggled.connect(func(enabled: bool) -> void: crowd_spacing_changed.emit(enabled))
	_optimization_panel.add_child(_crowd_spacing)
	_group_ai=CheckBox.new()
	_group_ai.text="집단 AI 후보 공유"
	_group_ai.toggled.connect(func(enabled: bool) -> void: group_ai_changed.emit(enabled))
	_optimization_panel.add_child(_group_ai)
	_group_fire=CheckBox.new()
	_group_fire.text="원거리 최초 공격 분산"
	_group_fire.toggled.connect(func(enabled: bool) -> void: group_fire_changed.emit(enabled))
	_optimization_panel.add_child(_group_fire)
	_group_movement=CheckBox.new()
	_group_movement.text="이동·행동 중복 연산 제거"
	_group_movement.toggled.connect(func(enabled: bool) -> void: group_movement_changed.emit(enabled))
	_optimization_panel.add_child(_group_movement)
	_native_motion=CheckBox.new()
	_native_motion.text="C++ 이동 실행 (실험)"
	_native_motion.toggled.connect(func(enabled: bool) -> void: native_motion_changed.emit(enabled))
	_optimization_panel.add_child(_native_motion)
	_optimization_panel.add_child(_label("전쟁 테스트는 실행할 때 설정을 반영합니다.",15,Color("#aebfd4")))
	column.add_child(_label("↑ ↓ 선택    Enter 실행    Esc 닫기", 17, Color("#aebfd4")))
	_resize_menu.call_deferred()
	hide()

func loot_force_count() -> int:
	return _loot_count.selected-1 if _loot_count != null else -1

func _resize_menu() -> void:
	if _menu_scroll==null or _menu_content==null:
		return
	var room := get_viewport_rect().size
	_menu_scroll.custom_minimum_size=Vector2(maxf(280.0,minf(590.0,room.x-90.0)),maxf(100.0,minf(_menu_content.get_combined_minimum_size().y,room.y-60.0)))

func _toggle_optimizations(expanded: bool) -> void:
	_optimization_panel.visible=expanded
	_optimization_toggle.text=("▾" if expanded else "▸")+" 최적화 비교 설정"
	_resize_menu.call_deferred()

func open() -> void:
	var config := ConfigFile.new()
	var last := Location.CAMPAIGN
	if config.load(preferences_path) == OK:
		last = clampi(int(config.get_value("map", "last", Location.CAMPAIGN)), 0, _buttons.size() - 1)
	show()
	_resize_menu.call_deferred()
	_buttons[last].grab_focus()

func _input(event: InputEvent) -> void:
	if not visible or not event is InputEventKey or not event.pressed or event.echo:
		return
	if event.physical_keycode in [KEY_ESCAPE, KEY_F10]:
		get_viewport().set_input_as_handled()
		close_requested.emit()

func _select(index: int) -> void:
	if not visible:
		return
	var config := ConfigFile.new()
	config.set_value("map", "last", index)
	if config.save(preferences_path) != OK:
		push_warning("Could not save the last development map.")
	map_selected.emit(index)

func _run_war() -> void:
	war_selected.emit(WAR_COUNTS[_war_count.selected],"campaign_current",_war_uncapped.button_pressed,_war_replenish.button_pressed)

func _label(content: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = content
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	return label

func _frame(fill: Color, border: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = border
	style.set_border_width_all(1)
	style.set_corner_radius_all(7)
	style.content_margin_left = 15
	style.content_margin_right = 15
	return style

class_name DevelopmentMapMenu
extends Control

signal map_selected(location: int)
signal close_requested
signal crowd_spacing_changed(enabled: bool)
signal group_ai_changed(enabled: bool)
signal group_fire_changed(enabled: bool)
signal group_movement_changed(enabled: bool)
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
	["전쟁 테스트 50 vs 50", "최적화 적용 · 실제 AI"],
	["전쟁 테스트 50 vs 50 (비교)", "기존 탐색 및 렌더링"],
]

var preferences_path := "user://development_map.cfg"
var _buttons: Array[Button] = []
var _war_count: OptionButton
var _war_mode: OptionButton
var _war_uncapped: CheckBox
var _war_replenish: CheckBox
var _crowd_spacing: CheckBox
var _group_ai: CheckBox
var _group_fire: CheckBox
var _group_movement: CheckBox
const WAR_COUNTS := [100,200,300,500,1000]
const WAR_MODES := ["baseline","engine5_auto","engine5_scale","engine5_bridge_profile","engine5_core_serial","engine5_core_thread","engine5_core_no_troops","engine4_auto","engine4_scale","engine4_state","engine4_resident","engine4_shadow","engine4_planned","engine4_planned_shadow","engine4_direct_shadow","engine4_full","engine4_thread","engine4_no_troops","engine3_auto","engine3_scale","engine3_slots","engine3_snapshot","engine3_pose_shadow","engine3_batch","engine3_motion_shadow","engine3_motion","engine3_async_shadow","engine3_async","engine3_full","engine3_full_batch","engine3_full_async","engine3_no_troops","engine3_frozen_legacy","engine3_frozen_native","engine2_proven","engine2_open_nav","engine2_motion_shadow","engine2_motion","engine2_canvas_native","engine2_full_motion","engine2_proven_motion","engine2_world","engine2_world_4","engine2_world_shadow","engine2_canvas","engine2_full","engine2_full_4","engine2_frame_only","engine2_no_troops","engine2_frozen","engine2_auto","engine2_resume_auto","engine2_scale","target","movement","ward","rear","mesh","shader","optimized","recommended","army","parallel","ordered","next_gen","ward_batch","ward_batch_parallel","ward_batch_2","ward_batch_6","army_only","ward_score_only","ward_victims_only","health_only","ordered_atlas","ward_grouped","ward_grouped_2","ward_grouped_4","ward_grouped_6","ward_combined","ward_combined_4","skeleton_batch","approach_batch","skeleton_motion","skeleton_combined","local_queries","retained_pose","retained_mesh","focused_all","auto_legacy","scale_auto","auto"]
const WAR_LABELS := ["기존 방식","Engine 5.0 비교 및 진단 (9회)","Engine 5.0 규모별 진단 (21회)","5.0 기존 엔진 연결 비용 계측","5.0 독립 코어 실험 (동등성 미확인·직렬)","5.0 독립 코어 실험 (동등성 미확인·스레드)","5.0 독립 코어 연산만 (동등성 미확인)","Engine 4.0 자동 비교 (13회)","Engine 4.0 규모별 비교 (21회)","4.0 스켈레톤 상태 머신","4.0 지속형 스켈레톤 상태","4.0 상태 동등성 검사","4.0 재계획 후 네이티브 전투","4.0 재계획 포함 동등성","4.0 직접 스냅샷 동등성","4.0 스켈레톤 통합 + 직접 스냅샷","4.0 스켈레톤 작업 스레드","4.0 병사 렌더링 제외","Engine 3.0 자동 비교 (18회)","Engine 3.0 규모별 비교 (28회)","3.0 고정 슬롯","3.0 네이티브 스냅샷","3.0 자세 동등성 검사","3.0 C++ 순서 보존 배치","3.0 이동 상태 동등성","3.0 지속형 이동 상태","3.0 전용 스레드 동등성","3.0 전용 스레드 탐색","3.0 통합","3.0 통합 + 배치","3.0 통합 + 전용 스레드","3.0 병사 렌더링 제외","3.0 동일 전투 정지 (기존)","3.0 동일 전투 정지 (신규)","2.0 proven (ward + common AI)","2.0 open-ground navigation","2.0 movement shadow parity","2.0 native movement phase","2.0 native CanvasItem + pose","2.0 integrated + movement","2.0 proven + movement","2.0 native team planner (1)","2.0 native team planner (4)","2.0 planner shadow parity","2.0 persistent CanvasItem","2.0 integrated (1)","2.0 integrated (4)","Diagnostic: frame-only profiling","Diagnostic: no troop drawing","Diagnostic: frozen battle","Engine 2.0 자동 비교 (전체 17회)","Engine 2.0 이어서 (10~17 / 8회)","Engine 2.0 scale (28)","공격 대상 탐색","이동 연산","방벽 AI","후방 위협","MultiMesh","GPU 아틀라스","전체 최적화 (실험)","방벽 개선","네이티브 병사 AI","병렬 방벽 AI","순서 보존 렌더링","통합 개선","방벽 후보 일괄 계산","방벽 후보 병렬 계산","방벽 후보 2스레드","방벽 후보 6스레드","네이티브 병사 검색만","방벽 점수 계산만","방벽 피격 예측만","체력바 배치만","공용 아틀라스 + 순서 보존","방벽 피격 일괄 (1)","방벽 피격 일괄 (2)","방벽 피격 일괄 (4)","방벽 피격 일괄 (6)","방벽 통합 (1)","방벽 통합 (4)","스켈레톤 대상 일괄","스켈레톤 접근 일괄","스켈레톤 이동 일괄","스켈레톤 통합","공통 AI 조회 재사용","지속형 자세 데이터","지속형 Mesh","신규 통합","이전 자동 비교 (17)","규모별 자동 비교 (100/200/500/1000)","신규 자동 비교 (17)"]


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
	panel.custom_minimum_size.x = 595
	var surface := _frame(Color("#101a29"), Color("#53738b"))
	surface.content_margin_left = 29
	surface.content_margin_right = 29
	surface.content_margin_top = 23
	surface.content_margin_bottom = 23
	surface.shadow_size = 15
	surface.shadow_color = Color("#00000097")
	panel.add_theme_stylebox_override("panel", surface)
	center.add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 9)
	panel.add_child(column)
	column.add_child(_label("개발용 맵 선택", 33, Color("#edf3fb")))
	column.add_child(_label("개별 맵 테스트는 임시 프로필로 실행돼요.", 18, Color("#aebfd4")))

	for index in Location.WAR_TEST:
		var choice: Array = CHOICES[index]
		var button := Button.new()
		button.text = "%s   ·   %s" % [choice[0], choice[1]]
		button.custom_minimum_size.y = 44
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.pressed.connect(_select.bind(index))
		column.add_child(button)
		_buttons.append(button)
	for index in _buttons.size():
		var button := _buttons[index]
		button.focus_neighbor_top = button.get_path_to(_buttons[posmod(index - 1, _buttons.size())])
		button.focus_neighbor_bottom = button.get_path_to(_buttons[(index + 1) % _buttons.size()])
	var war := HBoxContainer.new()
	column.add_child(war)
	_war_count = OptionButton.new()
	for count in WAR_COUNTS:
		_war_count.add_item("%d vs %d" % [count/2,count/2])
	_war_count.select(1)
	war.add_child(_war_count)
	_war_mode = OptionButton.new()
	for label in WAR_LABELS:
		_war_mode.add_item(label)
	_war_mode.select(0)
	war.add_child(_war_mode)
	var run := Button.new()
	run.text = "전쟁 테스트 실행"
	run.pressed.connect(_run_war)
	war.add_child(run)
	var play_engine5 := Button.new()
	play_engine5.text = "Engine 5 100 vs 100 체험"
	play_engine5.pressed.connect(func() -> void: war_selected.emit(200,"engine5_playable",true,true))
	column.add_child(play_engine5)
	var play_engine5_courtyard := Button.new()
	play_engine5_courtyard.text = "Engine 5 안뜰 100 vs 100 (지형 실험)"
	play_engine5_courtyard.pressed.connect(func() -> void: war_selected.emit(200,"engine5_terrain",true,false))
	column.add_child(play_engine5_courtyard)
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
	_crowd_spacing = CheckBox.new()
	_crowd_spacing.text = "병사 간격 개선 (실험 · 일반 캠페인)"
	_crowd_spacing.toggled.connect(func(enabled: bool) -> void: crowd_spacing_changed.emit(enabled))
	column.add_child(_crowd_spacing)
	_group_ai=CheckBox.new()
	_group_ai.text="집단 AI 후보 공유 (실험 · 일반 캠페인)"
	_group_ai.toggled.connect(func(enabled: bool) -> void: group_ai_changed.emit(enabled))
	column.add_child(_group_ai)
	_group_fire=CheckBox.new()
	_group_fire.text="원거리 최초 공격 분산 (실험)"
	_group_fire.toggled.connect(func(enabled: bool) -> void: group_fire_changed.emit(enabled))
	column.add_child(_group_fire)
	_group_movement=CheckBox.new()
	_group_movement.text="이동·행동 중복 연산 제거 (실험)"
	_group_movement.toggled.connect(func(enabled: bool) -> void: group_movement_changed.emit(enabled))
	column.add_child(_group_movement)
	column.add_child(_label("↑ ↓ 선택    Enter 실행    Esc 닫기", 17, Color("#aebfd4")))
	hide()

func open() -> void:
	var config := ConfigFile.new()
	var last := Location.CAMPAIGN
	if config.load(preferences_path) == OK:
		last = clampi(int(config.get_value("map", "last", Location.CAMPAIGN)), 0, _buttons.size() - 1)
	show()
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
	war_selected.emit(WAR_COUNTS[_war_count.selected],WAR_MODES[_war_mode.selected],_war_uncapped.button_pressed,_war_replenish.button_pressed)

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

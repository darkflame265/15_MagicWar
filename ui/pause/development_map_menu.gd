class_name DevelopmentMapMenu
extends Control

signal map_selected(location: int)
signal close_requested
signal crowd_spacing_changed(enabled: bool)
signal group_ai_changed(enabled: bool)
signal group_fire_changed(enabled: bool)
signal group_movement_changed(enabled: bool)
signal native_motion_changed(enabled: bool)
signal performance_requested

enum Location { CAMPAIGN, FOREST_PATH, VILLAGE_ENTRANCE, VILLAGE_A, LORD_GATE, LORD_COURTYARD, LORD_HALL, LORD_DUEL, WAR_TEST, WAR_TEST_BASELINE, IMPERIAL_ROAD, ADVENTURER_GUILD, IMPERIAL_BRIDGE, EXPEDITION_CAMP, DUEL_PLAIN, REAPER_CORRIDOR }

const CHOICE_LOCATIONS := [Location.CAMPAIGN,Location.FOREST_PATH,Location.VILLAGE_ENTRANCE,Location.VILLAGE_A,Location.LORD_GATE,Location.LORD_COURTYARD,Location.LORD_HALL,Location.LORD_DUEL,Location.IMPERIAL_ROAD,Location.ADVENTURER_GUILD,Location.IMPERIAL_BRIDGE,Location.EXPEDITION_CAMP,Location.DUEL_PLAIN,Location.REAPER_CORRIDOR]
const CHOICES := [
	["정상 시나리오 시작", "첫 플레이는 사신계, 이후는 숲길부터"],
	["숲길", "첫 전투  ·  아군 없음"],
	["마을 입구", "첫 경비 병력"],
	["마을 A", "마을 전투"],
	["영주성 성문 앞", "수비대 14기"],
	["영주성 안뜰", "내부 입장"],
	["영주성 알현실", "수비대 15기"],
	["영주 결투장", "보스전"],
	["제국 가도", "Prototype / no enemies"],
	["모험가 길드", "Prototype / no enemies"],
	["제국 대교", "Prototype / no enemies"],
	["토벌군 주둔지", "Prototype / no enemies"],
	["결전의 평원", "Swordmaster arena prototype"],
	["튜토리얼 복도", "Independent prologue practice"],
]

const ConfigPersistence = preload("res://systems/config_persistence.gd")
var preferences_path := "user://development_map.cfg"
var _buttons: Array[Button] = []
var _campaign_ai: OptionButton
var _campaign_record: CheckBox
var _campaign_render_batch: CheckBox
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
var _performance_button: Button
var _performance_result: Label
var _native_version: Label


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

	_native_version = _label("", 15, Color("#aebfd4"))
	column.add_child(_native_version)
	_refresh_native_version()
	for index in CHOICE_LOCATIONS.size():
		var choice: Array = CHOICES[index]
		var button := Button.new()
		button.text = choice[0]
		button.tooltip_text = choice[1]
		button.custom_minimum_size.y = 34
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.pressed.connect(_select.bind(CHOICE_LOCATIONS[index]))
		column.add_child(button)
		_buttons.append(button)
	column.add_child(HSeparator.new())
	_performance_button = Button.new()
	_performance_button.text = "성능 테스트"
	_performance_button.custom_minimum_size.y = 42
	_performance_button.tooltip_text = "Engine 6.0 · 100 vs 100 · 20초 · FPS 제한 해제"
	_performance_button.pressed.connect(_run_war)
	column.add_child(_performance_button)
	column.add_child(_label("100 vs 100  ·  20초  ·  Engine 6.0", 16, Color("#aebfd4")))
	_performance_result = _label("", 16, Color("#9ee0cb"))
	_performance_result.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_performance_result.hide()
	column.add_child(_performance_result)
	var focus_buttons: Array[Button] = _buttons.duplicate()
	focus_buttons.append(_performance_button)
	for index in focus_buttons.size():
		var button := focus_buttons[index]
		button.focus_neighbor_top = button.get_path_to(focus_buttons[posmod(index - 1, focus_buttons.size())])
		button.focus_neighbor_bottom = button.get_path_to(focus_buttons[(index + 1) % focus_buttons.size()])
	column.add_child(_label("↑ ↓ 선택    Enter 실행    Esc 닫기", 17, Color("#aebfd4")))
	# Historical script fixtures may still explicitly exercise old diagnostics.
	# The real Practice menu never creates or exposes these controls.
	if DisplayServer.get_name() == "headless" or "--script" in OS.get_cmdline_args() or "--engine5-playtest" in OS.get_cmdline_user_args():
		_build_diagnostic_controls()
	_resize_menu.call_deferred()
	hide()

func _build_diagnostic_controls() -> void:
	var diagnostics := Control.new()
	diagnostics.name = "HistoricalDiagnostics"
	diagnostics.hide()
	add_child(diagnostics)
	_campaign_ai=OptionButton.new()
	_campaign_ai.add_item("기존 캠페인 AI")
	_campaign_ai.add_item("중앙 통제 AI + 일괄 실행기 (실험)")
	_campaign_ai.add_item("중앙 통제 AI (이전 실행기)")
	_campaign_ai.add_item("데이터 지향 상주형 실행기 (실험)")
	_campaign_ai.add_item("네이티브 해골병 전투 (실험)")
	_campaign_ai.add_item("Engine 6.0 (default campaign)")
	_campaign_ai.select(5 if "--legacy-campaign" not in OS.get_cmdline_user_args() else 0)
	_campaign_ai.tooltip_text="선택한 실제 캠페인 맵부터 적용. 기존 스킬·보상 사용."
	diagnostics.add_child(_campaign_ai)
	_campaign_record=CheckBox.new()
	_campaign_record.text="실제 캠페인 맵 성능 기록 (최대 20초)"
	_campaign_record.tooltip_text="전투 진입부터 측정. 클리어·일시 정지 시 종료. 기존 FPS 설정 유지."
	diagnostics.add_child(_campaign_record)
	_campaign_render_batch=CheckBox.new()
	_campaign_render_batch.text="유닛 렌더링 일괄 처리 (비교 실험)"
	_campaign_render_batch.tooltip_text="기존 스프라이트와 가림 순서 유지. 실제 화면 검증 전 기본 OFF."
	diagnostics.add_child(_campaign_render_batch)
	_war_replenish = CheckBox.new()
	_war_replenish.button_pressed = true
	diagnostics.add_child(_war_replenish)
	_war_deep_ai = CheckBox.new()
	diagnostics.add_child(_war_deep_ai)
	_optimization_toggle=Button.new()
	_optimization_toggle.text="▸ 최적화 비교 설정"
	_optimization_toggle.alignment=HORIZONTAL_ALIGNMENT_LEFT
	_optimization_toggle.toggle_mode=true
	diagnostics.add_child(_optimization_toggle)
	_optimization_panel=VBoxContainer.new()
	_optimization_panel.add_theme_constant_override("separation",3)
	diagnostics.add_child(_optimization_panel)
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

func _resize_menu() -> void:
	if _menu_scroll==null or _menu_content==null:
		return
	var room := get_viewport_rect().size
	_menu_scroll.custom_minimum_size=Vector2(maxf(280.0,minf(590.0,room.x-90.0)),maxf(100.0,minf(_menu_content.get_combined_minimum_size().y,room.y-60.0)))

func _toggle_optimizations(expanded: bool) -> void:
	_optimization_panel.visible=expanded
	_optimization_toggle.text=("▾" if expanded else "▸")+" 최적화 비교 설정"
	_resize_menu.call_deferred()

func _refresh_native_version() -> void:
	var loaded := "legacy / unknown"
	if ClassDB.class_exists("IndependentBattleHost"):
		var host = ClassDB.instantiate("IndependentBattleHost")
		if host != null and host.has_method("native_build_id"):
			loaded = str(host.call("native_build_id"))
	var expected := ""
	if FileAccess.file_exists("res://native/.objects/deployed_build_id.txt"):
		expected = FileAccess.get_file_as_string("res://native/.objects/deployed_build_id.txt").strip_edges()
	_native_version.text = "DLL: " + loaded + (" / restart required" if not expected.is_empty() and loaded != expected else "")

func open() -> void:
	_refresh_native_version()
	var config := ConfigFile.new()
	var last := Location.CAMPAIGN
	if config.load(preferences_path) == OK:
		last = maxi(0,CHOICE_LOCATIONS.find(ConfigPersistence.integer(config,"map","last",Location.CAMPAIGN)))
	show()
	_resize_menu.call_deferred()
	_buttons[last].grab_focus()

func _input(event: InputEvent) -> void:
	if not visible or not event is InputEventKey or not event.pressed or event.echo:
		return
	if event.physical_keycode in [KEY_ESCAPE, KEY_5]:
		get_viewport().set_input_as_handled()
		close_requested.emit()

func _select(index: int) -> void:
	if not visible:
		return
	var config := ConfigFile.new()
	config.set_value("map", "last", index)
	if ConfigPersistence.replace(config,preferences_path) != OK:
		push_warning("Could not save the last development map.")
	map_selected.emit(index)

func _run_war() -> void:
	if visible:
		performance_requested.emit()

func set_performance_result(message: String, details := "") -> void:
	_performance_result.text = message
	_performance_result.tooltip_text = details
	_performance_result.visible = not message.is_empty()
	_resize_menu.call_deferred()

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

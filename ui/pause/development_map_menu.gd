class_name DevelopmentMapMenu
extends Control

signal map_selected(location: int)
signal close_requested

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

	for index in CHOICES.size():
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
	column.add_child(_label("↑ ↓ 선택    Enter 실행    Esc 닫기", 17, Color("#aebfd4")))
	hide()

func open() -> void:
	var config := ConfigFile.new()
	var last := Location.CAMPAIGN
	if config.load(preferences_path) == OK:
		last = clampi(int(config.get_value("map", "last", Location.CAMPAIGN)), 0, CHOICES.size() - 1)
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

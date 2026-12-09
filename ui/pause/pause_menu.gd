extends Control

signal resume_requested
signal restart_requested
signal quit_requested

enum Action { NONE, RESTART, QUIT, CONTROLS, SETTINGS }

const BATTLE_CONTROLS := [
	["WASD / 방향키", "이동"],
	["Shift", "대시 (이동키 없이도 가능)"],
	["마우스 좌클릭", "공격"],
	["1 / 2 / 3", "무기 교체"],
	["마우스 우클릭", "누르는 동안 방패 유지"],
	["Q / E / F", "번개 / 사자 소생 / 순간이동"],
	["Tab", "업그레이드"],
	["Alt / 마우스 오버", "정보 확인 모드 (설정에서 방식 변경)"],
	["마우스 휠 / Home", "줌 / 줌 초기화"],
	["R / Esc", "새 런 / 일시정지"],
	["F9", "FPS · 투사체 수 표시"],
	["Ctrl + F9", "전투 디버그 표시"],
]

var _action := Action.NONE
var _can_restart := false
var _campaign := false
var _title := Label.new()
var _detail := Label.new()
var _resume := Button.new()
var _restart := Button.new()
var _quit := Button.new()
var _confirm := Button.new()
var _back := Button.new()
var _controls := Button.new()
var _settings := Button.new()
var _settings_menu := preload("res://ui/settings/settings_menu.gd").new()
var _main_center := CenterContainer.new()
var _control_grid := GridContainer.new()
var _upgrade_control: Label

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_WHEN_PAUSED
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var font := SystemFont.new()
	font.font_names = PackedStringArray(["Malgun Gothic", "Noto Sans CJK KR", "Apple SD Gothic Neo"])
	theme = Theme.new()
	theme.default_font = font
	theme.default_font_size = 24
	theme.set_stylebox("normal", "Button", _button_style(Color("#252c44"), Color("#54617e")))
	theme.set_stylebox("hover", "Button", _button_style(Color("#39345a"), Color("#ad9fe4")))
	theme.set_stylebox("pressed", "Button", _button_style(Color("#463663"), Color("#c6b8ff")))

	var shade := ColorRect.new()
	shade.color = Color("#080c19b5")
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	add_child(_main_center)
	_main_center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel := PanelContainer.new()
	panel.custom_minimum_size.x = 490.0
	var frame := _button_style(Color("#161c30"), Color("#8476bb"))
	frame.content_margin_left = 38.0
	frame.content_margin_right = 38.0
	frame.content_margin_top = 30.0
	frame.content_margin_bottom = 32.0
	frame.shadow_size = 16
	frame.shadow_color = Color("#080b16a6")
	panel.add_theme_stylebox_override("panel", frame)
	_main_center.add_child(panel)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 13)
	panel.add_child(column)
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.add_theme_font_size_override("font_size", 36)
	_title.add_theme_color_override("font_color", Color("#f1eaff"))
	column.add_child(_title)

	_detail.custom_minimum_size = Vector2(0.0, 55.0)
	_detail.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_detail.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_detail.add_theme_font_size_override("font_size", 20)
	_detail.add_theme_color_override("font_color", Color("#c9cde3"))
	column.add_child(_detail)

	_control_grid.columns = 2
	_control_grid.add_theme_constant_override("h_separation", 24)
	_control_grid.add_theme_constant_override("v_separation", 8)
	for row in BATTLE_CONTROLS:
		for cell in row.size():
			var label := Label.new()
			label.text = row[cell]
			if cell == 0 and row[0] == "Tab":
				_upgrade_control = label
			label.add_theme_font_size_override("font_size", 19)
			label.add_theme_color_override("font_color", Color("#decaff") if cell == 0 else Color("#e0e8f6"))
			_control_grid.add_child(label)
	column.add_child(_control_grid)
	for button in [_resume, _settings, _controls, _restart, _quit, _confirm, _back]:
		button.custom_minimum_size.y = 56.0
		column.add_child(button)
	_resume.text = "계속하기"
	_settings.text = "설정"
	_controls.text = "조작 안내"
	_restart.text = "현재 맵 다시 시작"
	_quit.text = "게임 종료"
	_back.text = "돌아가기"
	_resume.pressed.connect(func(): resume_requested.emit())
	_controls.pressed.connect(_show_controls)
	_settings.pressed.connect(_show_settings)
	add_child(_settings_menu)
	_settings_menu.back_requested.connect(_back_to_menu)
	_restart.pressed.connect(func(): _show_confirmation(Action.RESTART))
	_quit.pressed.connect(func(): _show_confirmation(Action.QUIT))
	_confirm.pressed.connect(_confirm_action)
	_back.pressed.connect(_back_to_menu)
	hide()

func open(can_restart: bool, campaign: bool) -> void:
	_can_restart = can_restart
	_campaign = campaign
	_upgrade_control.text = "Tab"
	show()
	_show_main()

func _show_main() -> void:
	_action = Action.NONE
	_main_center.show()
	_settings_menu.hide()
	_title.text = "일시정지"
	_detail.text = "ESC를 눌러 돌아가기"
	_detail.show()
	_control_grid.hide()
	_resume.show()
	_settings.show()
	_controls.visible = _campaign
	_restart.visible = _can_restart
	_quit.show()
	_confirm.hide()
	_back.hide()
	_resume.grab_focus()

func _show_confirmation(action: Action) -> void:
	_action = action
	var restarting := action == Action.RESTART
	_title.text = "현재 맵 다시 시작" if restarting else "게임 종료"
	_detail.text = "연습 모드로 전환하여 전투를 다시 시작합니다.\n이번 회차의 보상은 지급되지 않습니다." if restarting else "게임을 종료하시겠습니까?"
	_confirm.text = "다시 시작" if restarting else "종료"
	_resume.hide()
	_settings.hide()
	_controls.hide()
	_restart.hide()
	_quit.hide()
	_confirm.show()
	_back.show()
	_back.grab_focus()

func _show_controls() -> void:
	_action = Action.CONTROLS
	_title.text = "전투 조작"
	_detail.hide()
	_resume.hide()
	_settings.hide()
	_controls.hide()
	_restart.hide()
	_quit.hide()
	_confirm.hide()
	_control_grid.show()
	_back.show()
	_back.grab_focus()

func _show_settings() -> void:
	_action = Action.SETTINGS
	_main_center.hide()
	_settings_menu.open()

func _back_to_menu() -> void:
	var previous := _action
	_show_main()
	if previous == Action.RESTART:
		_restart.grab_focus()
	elif previous == Action.QUIT:
		_quit.grab_focus()
	elif previous == Action.CONTROLS:
		_controls.grab_focus()
	elif previous == Action.SETTINGS:
		_settings.grab_focus()

func _confirm_action() -> void:
	if _action == Action.RESTART:
		restart_requested.emit()
	elif _action == Action.QUIT:
		quit_requested.emit()

func _input(event: InputEvent) -> void:
	if not visible or not event is InputEventKey or not event.pressed or event.echo or event.physical_keycode != KEY_ESCAPE:
		return
	get_viewport().set_input_as_handled()
	if _action == Action.NONE:
		resume_requested.emit()
	elif _action == Action.SETTINGS:
		_settings_menu.back()
	else:
		_back_to_menu()

func _button_style(fill: Color, border: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = border
	style.set_border_width_all(1)
	style.set_corner_radius_all(7)
	return style

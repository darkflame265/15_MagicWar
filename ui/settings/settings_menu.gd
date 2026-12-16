extends Control
const Visuals=preload("res://ui/pause/menu_visuals.gd")
const Icons=preload("res://ui/upgrades/run_item_icons.gd")
signal back_requested

var _mode := OptionButton.new()
var _resolution := OptionButton.new()
var _fps := OptionButton.new()
var _vsync := CheckButton.new()
var _show_fps := CheckButton.new()
var _dash_direction := OptionButton.new()
var _hud_size := OptionButton.new()
var _target_ring := OptionButton.new()
var _apply_button := Button.new()
var _back := Button.new()
var _defaults := Button.new()
var _message := Label.new()
var _panel := PanelContainer.new()
var _scroll := ScrollContainer.new()
var _sizes: Array[Vector2i] = []
var _waiting := false
var _locked := false
var _windowed_size := Vector2i(1280,720)

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.add_child(_panel)
	var frame := StyleBoxFlat.new()
	frame.bg_color = Color("#161c30")
	frame.border_color = Color("#8476bb")
	frame.set_border_width_all(1)
	frame.set_corner_radius_all(9)
	frame.content_margin_left = 30
	frame.content_margin_right = 30
	frame.content_margin_top = 24
	frame.content_margin_bottom = 24
	_panel.add_theme_stylebox_override("panel",frame)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation",14)
	_panel.add_child(column)
	var title := Label.new()
	title.text = "설정"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size",36)
	title.add_theme_color_override("font_color",Color("#f1eaff"))
	column.add_child(title)
	column.add_child(_scroll)
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var rows := VBoxContainer.new()
	rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rows.add_theme_constant_override("separation",12)
	_scroll.add_child(rows)
	_section(rows,"화면 설정","monitor")
	_add_row(rows,"화면 모드","전체 화면 / 테두리 없는 창 / 창 모드",_mode)
	for name in ["전체 화면","테두리 없는 창","창 모드"]:
		_mode.add_item(name)
	_add_row(rows,"해상도","전체 화면에서는 모니터 기본 해상도를 사용합니다.",_resolution)
	_add_row(rows,"전투 HUD 크기","기존 하단 HP·MP 및 스킬 UI 기준. 전장 확대와 별도입니다.",_hud_size)
	for percent in GameSettings.HUD_SIZE_CHOICES:
		_hud_size.add_item("%d%%"%percent+(" (기본)" if percent==GameSettings.DEFAULT_HUD_SIZE else ""))
	_add_row(rows,"적군 타겟 강조","플레이어를 노리는 적의 발밑 원을 강조합니다.",_target_ring)
	for label in ["끄기","낮음","보통 (기본)","높음"]:
		_target_ring.add_item(label)
	_section(rows,"성능 설정","gauge")
	_add_row(rows,"최대 FPS","전투 및 물리 연산 주기는 변하지 않습니다.",_fps)
	for cap in GameSettings.FPS_LIMITS:
		_fps.add_item("제한 없음" if cap == 0 else "%d FPS" % cap)
	_add_row(rows,"수직 동기화 (VSync)","켜면 모니터 주사율에 의해 FPS가 제한될 수 있습니다.",_vsync)
	_add_row(rows,"FPS 표시","현재 FPS 및 탄환 수",_show_fps,"F9")
	_vsync.text = "켜기"
	_show_fps.text = "켜기"
	_section(rows,"조작 설정","controls")
	_add_row(rows,"정지 상태 대시 방향","이동키 없이 Shift를 누를 때 적용됩니다. 마지막 이동 입력은 공격 방향과 무관합니다.",_dash_direction)
	_dash_direction.add_item("마지막 이동 방향 (기본)")
	_dash_direction.add_item("마우스 커서 방향")
	_mode.item_selected.connect(_mode_selected)
	_resolution.item_selected.connect(_resolution_selected)
	_message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_message.custom_minimum_size.y = 46
	_message.add_theme_font_size_override("font_size",19)
	_message.add_theme_color_override("font_color",Color("#d9c5fa"))
	column.add_child(_message)
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation",12)
	column.add_child(buttons)
	for button in [_defaults,_back,_apply_button]:
		button.custom_minimum_size.y = 48
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		buttons.add_child(button)
	_defaults.text = "기본값"
	_back.text = "돌아가기"
	_apply_button.text = "적용"
	Visuals.button_style(_defaults,Color("#aeb8ce"))
	Visuals.button_style(_back,Icons.functional_accent("monitor"))
	Visuals.button_style(_apply_button,Icons.functional_accent("play"))
	_defaults.pressed.connect(_reset_defaults)
	_back.pressed.connect(back)
	_apply_button.pressed.connect(_apply)
	get_viewport().size_changed.connect(_resize)
	_resize()
	hide()

func _resize() -> void:
	var available := get_viewport_rect().size
	_panel.custom_minimum_size.x = minf(850.0,maxf(280.0,available.x-64.0))
	_scroll.custom_minimum_size.y = minf(545.0,maxf(150.0,available.y-260.0))

func _section(parent: VBoxContainer,title: String,key: String)->void:
	parent.add_child(HSeparator.new())
	var row:=HBoxContainer.new()
	row.add_theme_constant_override("separation",10)
	parent.add_child(row)
	var ink:=Icons.functional_accent(key)
	row.add_child(Visuals.icon(key,ink,28))
	var heading:=Label.new()
	heading.text=title
	heading.add_theme_font_size_override("font_size",22)
	heading.add_theme_color_override("font_color",ink)
	row.add_child(heading)

func _add_row(parent: VBoxContainer, title: String, hint: String, control: Control,shortcut: String="") -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation",16)
	parent.add_child(row)
	var labels := VBoxContainer.new()
	labels.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(labels)
	var name_label := Label.new()
	name_label.text = title
	var heading:=HBoxContainer.new()
	labels.add_child(heading)
	heading.add_child(name_label)
	if not shortcut.is_empty():heading.add_child(Visuals.keycap(shortcut))
	var detail := Label.new()
	detail.text = hint
	detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	detail.add_theme_font_size_override("font_size",17)
	detail.add_theme_color_override("font_color",Color("#aeb8ce"))
	labels.add_child(detail)
	control.custom_minimum_size = Vector2(205,42)
	control.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(control)

func open() -> void:
	_waiting = false
	_locked = GameSettings.is_locked()
	_load_values(GameSettings.values)
	_message.text = "전쟁 성능 테스트 중에는 측정 조건을 변경할 수 없습니다." if _locked else "변경 후 적용을 눌러 저장합니다."
	_update_controls()
	show()
	_back.grab_focus()

func _load_values(data: Dictionary) -> void:
	var normalized := GameSettings.normalize_for_screen(data)
	_mode.select(GameSettings.MODES.find(normalized["mode"]))
	_windowed_size = normalized["size"]
	_fps.select(GameSettings.FPS_LIMITS.find(normalized["max_fps"]))
	_vsync.set_pressed_no_signal(bool(normalized["vsync"]))
	_show_fps.set_pressed_no_signal(bool(normalized["show_fps"]))
	_dash_direction.select(GameSettings.DASH_DIRECTIONS.find(normalized["dash_direction"]))
	_hud_size.select(GameSettings.HUD_SIZE_CHOICES.find(normalized["hud_size"]))
	_target_ring.select(GameSettings.TARGET_RING_LEVELS.find(normalized["target_ring_level"]))
	_rebuild_resolutions()

func _rebuild_resolutions() -> void:
	_resolution.clear()
	_sizes.clear()
	if _mode.selected != 2:
		_sizes.append(GameSettings.desktop_size())
	else:
		_sizes.assign(GameSettings.window_choices())
	for size_value in _sizes:
		_resolution.add_item("%d × %d" % [size_value.x,size_value.y])
	var index := _sizes.find(_windowed_size)
	if index < 0:
		index = _sizes.size()-1
	_resolution.select(index)
	_resolution.disabled = _locked or _waiting or _mode.selected != 2

func _mode_selected(_index: int) -> void:
	_rebuild_resolutions()

func _resolution_selected(index: int) -> void:
	if _mode.selected == 2 and index >= 0 and index < _sizes.size():
		_windowed_size = _sizes[index]

func _collect() -> Dictionary:
	return {
		"mode":GameSettings.MODES[_mode.selected],
		"size":_sizes[_resolution.selected],
		"max_fps":GameSettings.FPS_LIMITS[_fps.selected],
		"vsync":_vsync.button_pressed,
		"show_fps":_show_fps.button_pressed,
		"dash_direction":GameSettings.DASH_DIRECTIONS[_dash_direction.selected],
		"hud_size":GameSettings.HUD_SIZE_CHOICES[_hud_size.selected],
		"target_ring_level":GameSettings.TARGET_RING_LEVELS[_target_ring.selected]
	}

func _update_controls() -> void:
	var blocked := _locked or _waiting
	for control in [_mode,_fps,_vsync,_show_fps,_dash_direction,_hud_size,_target_ring,_defaults]:
		control.disabled = blocked
	_resolution.disabled = blocked or _mode.selected != 2
	_apply_button.disabled = _locked
	_apply_button.text = "변경 유지" if _waiting else "적용"
	_back.text = "이전 설정 복구" if _waiting else "돌아가기"

func _reset_defaults() -> void:
	_load_values(GameSettings.defaults(GameSettings.desktop_size()))
	_message.text = "기본값으로 변경했습니다. 적용을 눌러 저장합니다."

func _apply() -> void:
	if _locked:
		return
	if _waiting:
		var result := GameSettings.confirm_preview()
		_waiting = false
		_load_values(GameSettings.values)
		_update_controls()
		_message.text = "화면 설정을 저장했습니다." if result == OK else "설정을 저장하지 못했습니다. 이전 설정으로 복구했습니다."
		return
	var data := GameSettings.normalize_for_screen(_collect())
	if GameSettings.display_changed(data):
		if GameSettings.begin_preview(data):
			_waiting = true
			_update_controls()
			_message.text = "화면이 정상적으로 표시됩니까? 15초 안에 변경 유지를 눌러주세요."
			_apply_button.grab_focus()
	else:
		var result := GameSettings.apply_performance(data)
		_message.text = "설정을 저장했습니다." if result == OK else "설정을 저장하지 못했습니다: %s" % error_string(result)

func _process(_delta: float) -> void:
	if not visible or not _waiting:
		return
	if not GameSettings.has_preview():
		_waiting = false
		_load_values(GameSettings.values)
		_update_controls()
		_message.text = "확인 시간이 지나 이전 화면 설정으로 복구했습니다."
	else:
		_message.text = "화면이 정상적으로 표시됩니까? %d초 안에 변경 유지를 눌러주세요." % GameSettings.preview_seconds()

func back() -> void:
	if _waiting:
		GameSettings.cancel_preview()
		_waiting = false
		_load_values(GameSettings.values)
		_update_controls()
		_message.text = "이전 화면 설정으로 복구했습니다."
		return
	hide()
	back_requested.emit()

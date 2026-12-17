extends Control
const Visuals=preload("res://ui/pause/menu_visuals.gd")
const Icons=preload("res://ui/upgrades/run_item_icons.gd")

signal resume_requested
signal restart_requested
signal new_run_requested
signal quit_requested
signal status_requested
signal prologue_requested

enum Action { NONE, RESTART, QUIT, CONTROLS, SETTINGS, PROLOGUE, NEW_RUN }

const BATTLE_CONTROLS := [
	["WASD / 방향키","이동","move"],
	["Shift","대시 (이동키 없이도 가능)","speed"],
	["마우스 좌클릭","공격","sword"],
	["1 / 2 / 3","무기 교체","bolt"],
	["마우스 우클릭","누르는 동안 방패 유지","shield"],
	["Q","번개 (해금 시)","lightning"],
	["E","사자 소생","raise"],
	["F","순간이동","flight"],
	["Tab","상태창","book"],
	["마우스 오버","전투 준비 중 유닛 정보 확인","book"],
	["마우스 휠 / Home","줌 / 줌 초기화","monitor"],
	["R","길게: 재도전 / 패배 후: 즉시","restart"],
	["Esc","일시정지","pause"],
	["F9","FPS · 투사체 수 표시","gauge"],
	["Ctrl + F9","전투 디버그 표시","settings"],
]

var _action := Action.NONE
var _can_restart := false
var _can_new_run:=false
var _stage_retry:=false
var _new_run:=Button.new()
var _campaign := false
var _can_status:=false
var _can_replay:=false
var _in_prologue:=false
var _prologue:=Button.new()
var _status:=Button.new()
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
var _menu_scroll:=ScrollContainer.new()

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
	panel.custom_minimum_size.x = 0.0
	var frame := _button_style(Color("#161c30"), Color("#8476bb"))
	frame.content_margin_left = 20.0
	frame.content_margin_right = 20.0
	frame.content_margin_top = 20.0
	frame.content_margin_bottom = 20.0
	frame.shadow_size = 16
	frame.shadow_color = Color("#080b16a6")
	panel.add_theme_stylebox_override("panel", frame)
	_main_center.add_child(panel)

	panel.add_child(_menu_scroll)
	_menu_scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	_menu_scroll.follow_focus=true
	var column := VBoxContainer.new()
	column.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation", 8)
	_menu_scroll.add_child(column)
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.add_theme_font_size_override("font_size", 36)
	_title.add_theme_color_override("font_color", Color("#f1eaff"))
	column.add_child(_title)

	_detail.custom_minimum_size = Vector2(0.0, 36.0)
	_detail.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	_detail.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_detail.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_detail.add_theme_font_size_override("font_size", 20)
	_detail.add_theme_color_override("font_color", Color("#c9cde3"))
	column.add_child(_detail)

	_control_grid.columns=3
	_control_grid.add_theme_constant_override("h_separation",12)
	_control_grid.add_theme_constant_override("v_separation",6)
	for row in BATTLE_CONTROLS:
		_control_grid.add_child(Visuals.keycap(row[0]))
		_control_grid.add_child(Visuals.icon(row[2],Icons.functional_accent(row[2]),25))
		var label:=Label.new()
		label.text=row[1]
		label.add_theme_font_size_override("font_size",17)
		label.add_theme_color_override("font_color",Icons.functional_accent(row[2]))
		_control_grid.add_child(label)
	column.add_child(_control_grid)
	for button in [_resume,_status,_settings,_controls,_restart,_new_run,_prologue,_quit,_confirm,_back]:
		button.custom_minimum_size.y=48
		column.add_child(button)
	Visuals.action_button(_resume,"계속하기","전투로 돌아가기","play","Esc")
	Visuals.action_button(_status,"상태창","능력치 · 마법서 · 군단 현황","book","Tab")
	Visuals.action_button(_settings,"설정","그래픽 및 조작 환경","settings")
	Visuals.action_button(_controls,"조작 안내","전투 조작법 확인","controls")
	Visuals.action_button(_restart,"현재 맵 다시 시작","현재 스테이지 재도전","restart")
	Visuals.action_button(_new_run,"새 회차 시작","현재 회차를 종료합니다","restart")
	Visuals.action_button(_prologue,"프롤로그 다시 보기","사신계부터 새 회차 시작","restart")
	Visuals.action_button(_quit,"게임 종료","MagicWar 종료","quit")
	_back.text="돌아가기"
	Visuals.button_style(_back,Color("#91b9fa"))
	_status.pressed.connect(func(): status_requested.emit())
	_resume.pressed.connect(func(): resume_requested.emit())
	_controls.pressed.connect(_show_controls)
	_settings.pressed.connect(_show_settings)
	add_child(_settings_menu)
	_settings_menu.back_requested.connect(_back_to_menu)
	_restart.pressed.connect(func(): _show_confirmation(Action.RESTART))
	_new_run.pressed.connect(confirm_new_run)
	_prologue.pressed.connect(func(): _show_confirmation(Action.PROLOGUE))
	_quit.pressed.connect(func(): _show_confirmation(Action.QUIT))
	_confirm.pressed.connect(_confirm_action)
	_back.pressed.connect(_back_to_menu)
	get_viewport().size_changed.connect(_resize)
	_resize()
	hide()

func _resize()->void:
	var available:=get_viewport_rect().size
	_menu_scroll.custom_minimum_size=Vector2(minf(530.0,maxf(240.0,available.x-64.0)),minf(570.0,maxf(180.0,available.y-64.0)))

func open(can_restart: bool, campaign: bool, can_status:=true, can_replay:=false, in_prologue:=false,can_new_run:=false,stage_retry:=false) -> void:
	_can_new_run=can_new_run
	_stage_retry=stage_retry
	_can_replay=can_replay
	_in_prologue=in_prologue
	_can_restart=can_restart
	_campaign=campaign
	_can_status=campaign and can_status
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
	_status.visible=_can_status
	_settings.show()
	_controls.visible = _campaign
	_restart.visible = _can_restart
	_new_run.visible=_can_new_run
	_prologue.visible=_can_replay
	_quit.show()
	_confirm.hide()
	_back.hide()
	_menu_scroll.scroll_vertical=0
	_resume.grab_focus()

func confirm_new_run()->void:
	if _can_new_run:_show_confirmation(Action.NEW_RUN)

func _show_confirmation(action: Action) -> void:
	_action = action
	var replaying:=action==Action.PROLOGUE
	var restarting := action == Action.RESTART or replaying or action==Action.NEW_RUN
	_title.text = "현재 맵 다시 시작" if restarting else "게임 종료"
	_detail.text = "연습 모드로 전환하여 전투를 다시 시작합니다.\n이번 회차의 보상은 지급되지 않습니다." if restarting else "게임을 종료하시겠습니까?"
	if action==Action.NEW_RUN:
		_title.text="새 회차 시작"
		_detail.text="현재 회차를 종료하고 새로 시작합니다.\n저장된 해금은 유지됩니다."
	elif action==Action.RESTART and _stage_retry:
		_title.text="현재 스테이지 재도전"
		_detail.text="현재 스테이지 입장 상태로 돌아갑니다.\n시도 중 획득한 영혼은 복원됩니다."
	elif replaying:
		_title.text="프롤로그 다시 보기"
		_detail.text="현재 회차를 종료하고 사신계부터 새로 시작합니다.\n이미 저장된 해금 및 보상은 유지됩니다."
	elif restarting and _in_prologue:
		_title.text="프롤로그 다시 시작"
		_detail.text="사신계 처음부터 다시 시작합니다."
	_confirm.text = "다시 시작" if restarting else "종료"
	Visuals.button_style(_confirm,Icons.functional_accent("restart" if restarting else "quit"))
	_resume.hide()
	_status.hide()
	_settings.hide()
	_controls.hide()
	_restart.hide()
	_new_run.hide()
	_prologue.hide()
	_quit.hide()
	_confirm.show()
	_back.show()
	_back.grab_focus()

func _show_controls() -> void:
	_action = Action.CONTROLS
	_title.text = "전투 조작"
	_detail.hide()
	_resume.hide()
	_status.hide()
	_settings.hide()
	_controls.hide()
	_restart.hide()
	_new_run.hide()
	_prologue.hide()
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
	if previous == Action.NEW_RUN:
		_new_run.grab_focus()
	elif previous == Action.RESTART:
		_restart.grab_focus()
	elif previous == Action.PROLOGUE:
		_prologue.grab_focus()
	elif previous == Action.QUIT:
		_quit.grab_focus()
	elif previous == Action.CONTROLS:
		_controls.grab_focus()
	elif previous == Action.SETTINGS:
		_settings.grab_focus()

func _confirm_action() -> void:
	if _action == Action.NEW_RUN and _can_new_run:
		new_run_requested.emit()
	elif _action == Action.RESTART:
		restart_requested.emit()
	elif _action == Action.PROLOGUE and _can_replay:
		prologue_requested.emit()
	elif _action == Action.QUIT:
		quit_requested.emit()

func focus_status()->void:
	if _status.visible:_status.grab_focus()

func _input(event: InputEvent) -> void:
	if not visible or not event is InputEventKey or not event.pressed or event.echo:return
	if event.physical_keycode==KEY_TAB and event.alt_pressed:
		get_viewport().set_input_as_handled()
		return
	if event.physical_keycode==KEY_TAB and _action==Action.NONE and _can_status:
		get_viewport().set_input_as_handled()
		status_requested.emit()
		return
	if event.physical_keycode!=KEY_ESCAPE:return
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

class_name UpgradeMenu
extends Control
const Icons=preload("res://ui/upgrades/run_item_icons.gd")

signal close_requested
signal arcane_rank_changed(rank: int)
signal arcane_beam_rank_changed(rank: int)
signal arcane_projectile_changed(type: int, rank: int)
signal arcane_slow_changed(enabled: bool)
signal arcane_tracking_changed(enabled: bool)
signal arcane_ricochet_changed(enabled: bool)
signal responsive_flight_changed(enabled: bool)
signal lightning_field_changed(enabled: bool)

enum Tab { WEAPONS, SPELLS, PLAYER, ARMY }

const TABS := ["무기", "스킬", "플레이어", "병력"]
const TAB_ORDER := [Tab.ARMY, Tab.WEAPONS, Tab.SPELLS, Tab.PLAYER]
const ARMY_ATLASES := [
	SkeletonPose.ATLAS, GiantSkeletonPose.ATLAS, TroopPose.SKELETON_ARCHER_ATLAS,
	TroopPose.MINIATURE_ATLAS, TroopPose.SKELETON_SHIELD_ATLAS,
]
const BACKGROUND := preload("res://ui/upgrades/upgrade_background.gdshader")
const ROOTS_BY_TAB := [
	[&"laser", &"arcane_volley", &"flame_fan"],
	[&"aegis", &"lightning", &"resurrection", &"blink"],
	[&"health", &"mana", &"utility"],
]
const HEADER_HEIGHT := 100.0
const FOOTER_HEIGHT := 52.0
const DETAIL_HEIGHT := 218.0
const PAPER := BattleSkillBar.TEXT_INK
const MUTED := Color("#b7aabc")
const STROKE := BattleSkillBar.FRAME_INK
const GOLD := Color("#edc58b")
const MIN_LAYOUT:=Vector2(1920,1080)
const UPGRADE_POINTS := 0
const UPDATE_STEP := 1.0 / 30.0
const NODES := {
	&"laser": {"slot": 0, "name": "관통 레이저", "hint": "일직선의 적을 관통하는 광선을 쏜다.", "detail": "일직선으로 늘어선 적을 공격한다. 적을 관통할 때마다 피해가 줄고, 정면 방패나 방벽에 닿으면 멈춘다."},
	&"arcane_volley": {"slot": 1, "name": "비전 연사"},
	&"arcane_double": {"slot": 1, "row": 1, "parent": &"arcane_volley", "name": "이중 마법진"},
	&"arcane_quad": {"slot": 1, "row": 2, "parent": &"arcane_double", "name": "사중 마법진"},
	&"arcane_surround": {"slot": 1, "row": 3, "parent": &"arcane_quad", "name": "전방위 마법진"},
	&"arcane_constellation": {"slot": 1, "row": 4, "parent": &"arcane_surround", "name": "성좌 개방"},
	&"arcane_flash_beam": {"slot": 1, "row": 1, "beam": true, "parent": &"arcane_volley", "name": "섬광 빔", "detail": "마법진에서 짧은 빔을 쏴 가장 먼저 닿은 대상을 즉시 타격한다."},
	&"arcane_pulse_beam": {"slot": 1, "row": 2, "beam": true, "parent": &"arcane_flash_beam", "name": "맥동 빔", "detail": "같은 경로를 두 번 타격하고, 두 번째 타격에 강한 맥동이 일어난다."},
	&"arcane_sweep_beam": {"slot": 1, "row": 3, "beam": true, "parent": &"arcane_pulse_beam", "name": "회전 빔", "detail": "마법진마다 직선 빔 한 줄을 쏜다. 나선형 마력이 감아 돌며 최대 세 번 타격한다."},
	&"arcane_over_beam": {"slot": 1, "row": 4, "beam": true, "parent": &"arcane_sweep_beam", "name": "초과 빔", "detail": "가는 빔이 최대 다섯 번 타격한다. 마지막 타격이 닿으면 빔이 표적 쪽으로 모이며 사라진다."},
	&"arcane_tracking": {"slot": 1, "row": 1, "independent": &"tracking", "name": "자동 추적", "hint": "커서에 가장 가까운 적을 찾는다.", "detail": "사거리 안에서 커서와 가장 가까운 적을 겨눈다. 날아가는 탄은 표적을 잃으면 남은 사거리 안에서 다시 찾는다."},
	&"arcane_ricochet": {"slot": 1, "row": 2, "independent": &"ricochet", "name": "튕기기", "hint": "사선이 열린 다른 적에게 무작위로 이어진다.", "detail": "첫 피격 지점에서 사선이 열린 다른 적에게 무작위로 한 번 이어진다."},
	&"arcane_focus_shell": {"slot": 1, "row": 1, "shell": true, "parent": &"arcane_volley", "name": "응집 포탄", "detail": "직격 지점에서 폭발해 곁에 있는 적을 한 명 더 공격한다."},
	&"arcane_rupture_shell": {"slot": 1, "row": 2, "shell": true, "parent": &"arcane_focus_shell", "name": "파열 포탄", "detail": "폭발 범위가 넓어지고 주변의 적을 두 명까지 공격한다."},
	&"arcane_nebula_shell": {"slot": 1, "row": 3, "shell": true, "parent": &"arcane_rupture_shell", "name": "성운 포탄", "detail": "넓은 폭발로 가까이 모인 적에게 더 큰 피해를 준다."},
	&"arcane_twin_shell": {"slot": 1, "row": 4, "shell": true, "parent": &"arcane_nebula_shell", "name": "쌍성 파열", "detail": "0.18초 뒤 같은 자리에서 다시 폭발한다. 각 폭발은 주변 적 두 명까지 맞힐 수 있다."},
	&"arcane_slow": {"slot": 1, "row": 3, "independent": &"slow", "name": "감속 각인", "hint": "직격한 적의 이동을 늦춘다.", "detail": "원본 공격에 직격한 적의 이동속도를 15% 낮춘다. 0.35초 동안 지속되며 다시 맞히면 갱신된다."},
	&"flame_fan": {"slot": 2, "name": "부채꼴 화염", "hint": "가까운 범위의 적 여럿을 태운다.", "detail": "커서 방향으로 부채꼴 화염을 뿜어 가까이 모인 적을 공격한다. 방벽에 가려진 적은 피해를 피할 수 있다."},
	&"aegis": {"slot": 3, "name": "원형 방패", "hint": "버튼을 누르는 동안 자신과 주변 아군을 보호한다.", "detail": "플레이어를 따라다니는 원형 방패를 펼친다. 바깥에서 들어오는 적 탄을 막으며, 유지와 차단에 마나를 쓴다."},
	&"lightning": {"slot": 4, "name": "번개", "hint": "적을 마비시키고 준비 중인 공격을 끊는다.", "detail": "커서 방향으로 빠른 번개를 발사한다. 적에게 명중하면 잠시 마비시키고 진행 중인 공격을 취소한다."},
	&"resurrection": {"slot": BattleSkillBar.RESURRECTION_SLOT, "name": "사자 소생", "hint": "플레이어 주변의 사망한 아군 언데드를 부활시킨다.", "detail": "E 시전 위치 반경 360 안의 아군 무덤을 개수 제한 없이 최대 체력으로 부활시킨다. 대상이 없으면 재사용 대기시간이 소모되지 않는다."},
	&"blink": {"slot": 6, "name": "순간이동", "hint": "현재 맵에서 커서 위치로 순간이동한다.", "detail": "F를 누르면 플레이어가 즉시 이동한다. 커서 위치가 막혀 있으면 주변의 빈 공간에 착지한다. 재사용 대기시간 10초."},
	&"health": {"stat": &"health", "name": "체력", "hint": "플레이어가 버틸 수 있는 최대 체력.", "detail": "피격으로 체력이 줄어든다. 체력이 0이 되면 전투가 끝난다.", "stat_name": "최대 체력", "ink": Color("#ef849e")},
	&"mana": {"stat": &"mana", "name": "마나", "hint": "마법에 사용하는 최대 마나.", "detail": "무기 공격과 원형 방패에 마나를 쓴다. 소모한 마나는 전투 중에 회복된다.", "stat_name": "최대 마나", "ink": Color("#88c8ff")},
	&"utility": {"stat": &"utility", "name": "유틸", "hint": "플레이어의 기본 이동 속도.", "detail": "기본 이동 속도는 평상시에 이동할 때 적용되는 최대 속도다.", "stat_name": "기본 이동 속도", "ink": Color("#87dec1"), "unit": " px/s"},
	&"responsive_flight": {"stat": &"utility", "row": 1, "independent": &"responsive_flight", "name": "즉응 이동", "hint": "이동 입력에 맞춰 즉시 가속·정지·반전한다.", "detail": "이동 입력을 누르면 즉시 최고속도에 도달하고, 떼면 바로 멈춘다. 반대 방향 입력도 즉시 반영한다.", "ink": Color("#a5ecd9")},
	&"lightning_field": {"slot": BattleSkillBar.LIGHTNING_SLOT, "row": 1, "independent": &"lightning_field", "name": "뇌전 결계", "hint": "Q로 조준하고 떼면 원 안의 적을 마비시킨다.", "detail": "Q를 누른 채 지면을 조준하고 떼면 범위 안의 적을 동시에 마비시킨다. 피해 없이 준비 중인 공격을 끊는다."},
}

var read_only := false
var run_items
var status_player_rows := PackedStringArray()
var status_weapon_rows := PackedStringArray()
var status_army_rows := PackedStringArray()
var dashboard=preload("res://ui/upgrades/status_dashboard.gd").new()
var active_tab: int = Tab.ARMY
var arcane_rank := 0
var arcane_beam_rank := 0
var arcane_shell_rank := 0
var arcane_slow := false
var arcane_projectile := ArcaneVolley.Projectile.BOLT
var arcane_tracking := false
var arcane_ricochet := false
var selected: Array[StringName] = [&"arcane_volley", &"aegis", &"health"]
var player_base_values: Dictionary[StringName, float] = {}
var responsive_flight := false
var lightning_field := false
var flight_inertia := Vector3.ZERO
var run_xp := 0
var army_location := ""
var recruitment_override_percent := -1
var recruitment_opening_guarantee := false
var army_live_by_role := PackedInt32Array([0, 0, 0, 0, 0])
var army_total_by_role := PackedInt32Array([0,0,0,0,0])
var souls: SoulEconomy
var _font: Font
var _preview_view: SubViewport
var _preview: UpgradeSpellPreview
var _elapsed := 0.0
var _last_tick := 0
var _draw_debt := 0.0
var _preview_debt := 0.0
var _hover_strength: Dictionary[StringName, float] = {}
var _burst_at := -INF
var _burst_name := ""
var _army_hover_tab := -1
var _army_draw_count := 0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	get_viewport().size_changed.connect(_fit_layout)
	_fit_layout()
	var korean := SystemFont.new()
	korean.font_names = PackedStringArray(["Malgun Gothic", "Noto Sans CJK KR", "Apple SD Gothic Neo"])
	_font = korean
	if read_only:
		hide()
		visibility_changed.connect(_on_visibility_changed)
		set_process(false)
		return
	var backdrop := ColorRect.new()
	backdrop.name = "Backdrop"
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	backdrop.show_behind_parent = true
	var background := ShaderMaterial.new()
	background.shader = BACKGROUND
	backdrop.material = background
	add_child(backdrop)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_preview_view = SubViewport.new()
	_preview_view.name = "SpellPreview"
	_preview_view.size = UpgradeSpellPreview.SIZE
	_preview_view.disable_3d = true
	_preview_view.gui_disable_input = true
	_preview_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_preview_view)
	_preview = UpgradeSpellPreview.new()
	_preview_view.add_child(_preview)
	hide()
	visibility_changed.connect(_on_visibility_changed)
	set_process(false)

func _on_visibility_changed() -> void:
	if read_only:
		set_process(false)
		self_modulate.a=1.0
		dashboard.reset_codex()
		if visible:
			_fit_layout()
		return
	set_process(visible)
	if not visible:
		_preview_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
		return
	_fit_layout()
	_elapsed = 0.0
	_draw_debt = 0.0
	_last_tick = Time.get_ticks_usec()
	_hover_strength.clear()
	_army_hover_tab=-1
	_burst_at = -INF
	self_modulate.a = 0.0
	_sync_preview()
	queue_redraw()

func _process(_delta: float) -> void:
	var now := Time.get_ticks_usec()
	var step := minf(0.10, (now - _last_tick) / 1000000.0)
	_last_tick = now
	_elapsed += step
	_draw_debt += step
	self_modulate.a = smoothstep(0.0, 0.19, _elapsed)
	# Paused roster content is static; the shader and fade remain animated.
	if active_tab == Tab.ARMY:
		var hover_tab := _tab_at(get_local_mouse_position(),_panel_rect())
		if hover_tab!=_army_hover_tab:
			_army_hover_tab=hover_tab
			queue_redraw()
		_draw_debt=0.0
		return
	_advance_preview(step)
	if _draw_debt < UPDATE_STEP:
		return
	var hover := _node_at(get_local_mouse_position(), _panel_rect())
	if hover != &"" and not _hover_strength.has(hover):
		_hover_strength[hover] = 0.0
	for id in _hover_strength.keys():
		var level := move_toward(_hover_strength[id], 1.0 if id == hover else 0.0, _draw_debt * 10.0)
		if is_zero_approx(level) and id != hover:
			_hover_strength.erase(id)
		else:
			_hover_strength[id] = level
	_draw_debt = 0.0
	queue_redraw()

func _advance_preview(step: float) -> void:
	if active_tab in [Tab.ARMY] or not _has_arcane_preview(NODES[selected[active_tab]]):
		return
	_preview_debt += step
	var interval := UPDATE_STEP * 0.5 if _preview.beam_rank > 0 else UPDATE_STEP
	if _preview_debt >= interval:
		_preview.advance(_preview_debt)
		_preview_debt = 0.0
		_preview_view.render_target_update_mode = SubViewport.UPDATE_ONCE

func _sync_preview() -> void:
	if read_only:return
	_preview_debt = 0.0
	if not visible:
		return
	if active_tab in [Tab.ARMY]:
		_preview_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
		return
	var node: Dictionary = NODES[selected[active_tab]]
	if _has_arcane_preview(node):
		var type := _projectile_for(node)
		var preview_rank := _arcane_rank_for(node)
		var independent := _is_independent(node)
		var formation := arcane_rank if type != ArcaneVolley.Projectile.BOLT or independent else preview_rank
		var beam_rank := preview_rank if _is_beam(node) else 0
		var shell_rank := preview_rank if _is_shell(node) else 0
		if independent:
			beam_rank = arcane_beam_rank if arcane_projectile == ArcaneVolley.Projectile.BEAM else 0
			shell_rank = arcane_shell_rank if arcane_projectile == ArcaneVolley.Projectile.SHELL else 0
		_preview.set_configuration(formation, beam_rank,
			independent and (arcane_tracking or node.get("independent") == &"tracking"),
			independent and (arcane_ricochet or node.get("independent") == &"ricochet"), shell_rank,
			independent and (arcane_slow or node.get("independent") == &"slow"))
		_preview_view.render_target_update_mode = SubViewport.UPDATE_ONCE
	else:
		_preview_view.render_target_update_mode = SubViewport.UPDATE_DISABLED

func _has_arcane_preview(node: Dictionary) -> bool:
	return node.get("slot", -1) == BattleWeapons.Weapon.VOLLEY and not node.get("planned", false)

func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventKey and event.physical_keycode==KEY_TAB and event.alt_pressed:
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode == KEY_ESCAPE or event.physical_keycode == KEY_TAB:
			get_viewport().set_input_as_handled()
			if read_only and event.physical_keycode==KEY_ESCAPE and dashboard.dismiss_detail():
				queue_redraw()
				return
			close_requested.emit()
			return
	if read_only:
		var point:Vector2=get_global_transform_with_canvas().affine_inverse()*event.position if event is InputEventMouse else Vector2.INF
		if event is InputEventMouseButton and event.pressed and event.button_index==MOUSE_BUTTON_LEFT:
			if dashboard.select_at(point,_panel_rect()):queue_redraw()
		elif event is InputEventMouseMotion:
			if dashboard.hover_at(point,_panel_rect()):queue_redraw()
			mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND if dashboard.hover_unit>=0 or dashboard.hover_close else Control.CURSOR_ARROW
		get_viewport().set_input_as_handled()
		return
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_LEFT:
			_select_at(get_global_transform_with_canvas().affine_inverse()*event.position)
		elif event.button_index == MOUSE_BUTTON_RIGHT:
			_cancel_at(get_global_transform_with_canvas().affine_inverse()*event.position)
		if event.button_index in [MOUSE_BUTTON_LEFT,MOUSE_BUTTON_RIGHT]:
			_sync_preview()
			queue_redraw()
	if event is InputEventMouseMotion and active_tab!=Tab.ARMY:
		queue_redraw()
	get_viewport().set_input_as_handled()

func _tab_at(point: Vector2, panel: Rect2) -> int:
	for tab in TABS.size():
		if _tab_rect(panel,tab).has_point(point):
			return tab
	return -1

func _select_at(point: Vector2) -> void:
	if read_only:return
	var panel := _panel_rect()
	var tab := _tab_at(point,panel)
	if tab>=0:
		active_tab=tab
		_army_hover_tab=-1
		return
	if read_only or active_tab == Tab.ARMY:
		return
	var focused: Dictionary = NODES[selected[active_tab]]
	if _action_rect(_detail_rect(panel)).has_point(point) and _can_apply(focused):
		_apply_node(focused)
		return
	var root_id := _sidebar_at(point, panel)
	if root_id != &"":
		selected[active_tab] = root_id
		return
	var id := _node_at(point, panel)
	if id != &"":
		var node: Dictionary = NODES[id]
		if selected[active_tab] == id and _can_apply(node):
			_apply_node(node)
		selected[active_tab] = id

func _cancel_at(point: Vector2) -> void:
	if read_only:return
	var id := _node_at(point, _panel_rect())
	if id == &"":
		return
	var node: Dictionary = NODES[id]
	var rank := _arcane_rank_for(node)
	if rank >= 1 and rank <= _applied_rank(node):
		selected[active_tab] = id
		_update_rank(node, rank - 1)

# Purchased ranks are kept when the player swaps projectile types.
func _can_apply(node: Dictionary) -> bool:
	if read_only:return false
	return _unlock_steps(node) > 0 or _can_equip(node)

func _can_equip(node: Dictionary) -> bool:
	if node == NODES[&"arcane_volley"]:
		return arcane_projectile != ArcaneVolley.Projectile.BOLT
	var type := _projectile_for(node)
	return type != ArcaneVolley.Projectile.BOLT and type != arcane_projectile and _arcane_rank_for(node) == _applied_rank(node)

func _apply_node(node: Dictionary) -> void:
	if read_only:return
	var rank := _arcane_rank_for(node)
	if _unlock_steps(node) > 0:
		_update_rank(node, rank)
	else:
		_equip(_projectile_for(node), rank)

func _equip(type: ArcaneVolley.Projectile, rank: int) -> void:
	arcane_projectile = type
	arcane_projectile_changed.emit(type, rank)

func _update_rank(node: Dictionary, rank: int) -> void:
	var unlocking := rank > _applied_rank(node)
	if unlocking:
		_burst_name = node.name
		_burst_at = _elapsed
	if node.get("independent") == &"lightning_field":
		lightning_field = rank > 0
		lightning_field_changed.emit(lightning_field)
	elif node.get("independent") == &"responsive_flight":
		responsive_flight = rank > 0
		responsive_flight_changed.emit(responsive_flight)
	elif node.get("independent") == &"ricochet":
		arcane_ricochet = rank > 0
		arcane_ricochet_changed.emit(arcane_ricochet)
	elif node.get("independent") == &"slow":
		arcane_slow = rank > 0
		arcane_slow_changed.emit(arcane_slow)
	elif _is_independent(node):
		arcane_tracking = rank > 0
		arcane_tracking_changed.emit(arcane_tracking)
	elif _is_beam(node) or _is_shell(node):
		var type := _projectile_for(node)
		if _is_beam(node):
			arcane_beam_rank = rank
			arcane_beam_rank_changed.emit(rank)
		else:
			arcane_shell_rank = rank
		if unlocking or arcane_projectile == type:
			_equip(type if rank > 0 else ArcaneVolley.Projectile.BOLT, rank)
	else:
		arcane_rank = rank
		arcane_rank_changed.emit(rank)

func _unlock_steps(node: Dictionary) -> int:
	return maxi(0, _arcane_rank_for(node) - _applied_rank(node))

func _previews_unlock(node: Dictionary) -> bool:
	if _unlock_steps(node) == 0:
		return false
	var focused: Dictionary = NODES[selected[active_tab]]
	if _is_independent(node) or _is_independent(focused):
		return node == focused
	return _has_arcane_preview(focused) and _projectile_for(node) == _projectile_for(focused) and (
		_arcane_rank_for(node) <= _arcane_rank_for(focused))

func _is_beam(node: Dictionary) -> bool:
	return node.get("beam", false)

func _is_shell(node: Dictionary) -> bool:
	return node.get("shell", false)

func _projectile_for(node: Dictionary) -> ArcaneVolley.Projectile:
	if _is_shell(node):
		return ArcaneVolley.Projectile.SHELL
	return ArcaneVolley.Projectile.BEAM if _is_beam(node) else ArcaneVolley.Projectile.BOLT

func _is_independent(node: Dictionary) -> bool:
	return node.has("independent")

func _applied_rank(node: Dictionary) -> int:
	if node.get("independent") == &"lightning_field":
		return int(lightning_field)
	if node.get("independent") == &"responsive_flight":
		return int(responsive_flight)
	if node.get("independent") == &"ricochet":
		return int(arcane_ricochet)
	if node.get("independent") == &"slow":
		return int(arcane_slow)
	if _is_independent(node):
		return int(arcane_tracking)
	if _is_shell(node):
		return arcane_shell_rank
	return arcane_beam_rank if _is_beam(node) else arcane_rank

func _arcane_rank_for(node: Dictionary) -> int:
	if _is_independent(node):
		return 1
	return int(node.get("row", 0)) if _has_arcane_preview(node) else 0

static func layout_scale(viewport_size: Vector2) -> float:
	return maxf(0.1,minf(1.0,minf(viewport_size.x/MIN_LAYOUT.x,viewport_size.y/MIN_LAYOUT.y)))

func _fit_layout() -> void:
	var viewport_size:=get_viewport_rect().size
	var factor:=layout_scale(viewport_size)
	scale=Vector2.ONE*factor
	position=Vector2.ZERO
	size=viewport_size/factor
	queue_redraw()

func _panel_rect() -> Rect2:
	return Rect2(Vector2.ZERO,size)

func _tab_rect(panel: Rect2, tab: int) -> Rect2:
	var width := clampf((panel.size.x-700.0)/5.0-10.0, 105.0, 200.0)
	var stride := width + 10.0
	var left := panel.get_center().x - (stride * TAB_ORDER.size() - 10.0) * 0.5
	return Rect2(Vector2(left + TAB_ORDER.find(tab) * stride, 29.0), Vector2(width, 62.0))

func _detail_rect(panel: Rect2) -> Rect2:
	return Rect2(Vector2(24.0, panel.end.y - FOOTER_HEIGHT - DETAIL_HEIGHT - 18.0), Vector2(panel.size.x - 48.0, DETAIL_HEIGHT))

func _sidebar_width(panel: Rect2) -> float:
	return clampf(panel.size.x * 0.155, 270.0, 335.0)

func _sidebar_rect(panel: Rect2, row: int) -> Rect2:
	return Rect2(Vector2(23.0, HEADER_HEIGHT + 47.0 + row * 98.0), Vector2(_sidebar_width(panel) - 46.0, 81.0))

func _sidebar_at(point: Vector2, panel: Rect2) -> StringName:
	var roots: Array = ROOTS_BY_TAB[active_tab]
	for row in roots.size():
		if _sidebar_rect(panel, row).has_point(point):
			return roots[row]
	return &""

func _tree_rect(panel: Rect2) -> Rect2:
	var sidebar := _sidebar_width(panel)
	return Rect2(Vector2(sidebar, HEADER_HEIGHT), Vector2(panel.size.x - sidebar, _detail_rect(panel).position.y - HEADER_HEIGHT))

func _node_rect(node: Dictionary, panel: Rect2) -> Rect2:
	var tree := _tree_rect(panel)
	var row := int(node.get("row", 0))
	var column := 0.50
	if row > 0 and node.get("slot", -1) == BattleWeapons.Weapon.VOLLEY:
		column = 0.085 if _is_independent(node) else (0.78 if _is_shell(node) else (0.55 if _is_beam(node) else 0.23))
	var center_x := tree.position.x + tree.size.x * column
	var width := 106.0 if row == 0 or row == ArcaneVolley.CONSTELLATION else 82.0
	var start_y := tree.position.y + 43.0
	var y := start_y if row == 0 else lerpf(start_y + 187.0, tree.end.y - 125.0, (row - 1) / 3.0)
	return Rect2(Vector2(center_x - width * 0.5, y), Vector2.ONE * width)

func _node_at(point: Vector2, panel: Rect2) -> StringName:
	if active_tab in [Tab.ARMY]:
		return &""
	for id: StringName in NODES:
		var node: Dictionary = NODES[id]
		if _is_visible_node(node) and _node_rect(node, panel).has_point(point):
			return id
	return &""

func _root_id(node: Dictionary) -> StringName:
	if node.has("stat"):
		return node.stat
	var slot: int = node.slot
	if slot < BattleSkillBar.WALL:
		return ROOTS_BY_TAB[Tab.WEAPONS][slot]
	return ROOTS_BY_TAB[Tab.SPELLS][slot - BattleSkillBar.WALL]

func _node_ink(node: Dictionary) -> Color:
	return node.ink if node.has("stat") else BattleSkillBar.COLORS[node.slot]

func _draw_item_icon(node: Dictionary, frame: Rect2, ink: Color) -> void:
	if node.get("independent") == &"lightning_field":
		LightningFx.draw_emblem(self, frame.get_center(), frame.size.x * 0.39)
	elif node.get("independent") == &"responsive_flight":
		UpgradeArt.responsive_flight_icon(self, frame, ink)
	elif node.has("stat"):
		UpgradeArt.player_stat_icon(self, frame, node.stat, ink)
	else:
		UpgradeArt.ability_icon(self, frame, node.slot, ink)

func _is_visible_node(node: Dictionary) -> bool:
	return active_tab not in [Tab.ARMY] and _root_id(node) == _root_id(NODES[selected[active_tab]])

func _draw() -> void:
	if read_only:
		_draw_status()
		return
	var panel := _panel_rect()
	var cursor := get_local_mouse_position()
	if active_tab == Tab.ARMY:
		_army_draw_count+=1
		var roster := _army_roster_rect(panel)
		var preview := Rect2(Vector2(26.0,roster.position.y),Vector2(roster.position.x-45.0,roster.size.y))
		_draw_army_formation(preview)
		_draw_army_roster(roster)
		_draw_header(panel,cursor)
		_draw_footer(panel)
		return
	var focused: Dictionary = NODES[selected[active_tab]]
	var tree := _tree_rect(panel)
	var sigil_center := Vector2(tree.position.x + tree.size.x * 0.50, tree.position.y + tree.size.y * 0.58)
	UpgradeArt.halo(self, sigil_center, tree.size.y * 0.56, Color("#7446d62b"))
	UpgradeArt.sigil(self, sigil_center, minf(tree.size.x * 0.40, tree.size.y * 0.65), Color("#7954d22b"))
	UpgradeArt.sigil(self, sigil_center, tree.size.y * 0.36, Color("#9d65ed2c"))
	_draw_header(panel, cursor)
	_draw_sidebar(panel, cursor, focused)
	_draw_tree_title(tree, focused)
	var hovered := _node_at(cursor, panel)
	for id: StringName in NODES:
		var node: Dictionary = NODES[id]
		var parent_id: StringName = node.get("parent", &"")
		if _is_visible_node(node) and parent_id != &"arcane_volley" and NODES.has(parent_id):
			_draw_link(_node_rect(NODES[parent_id], panel), _node_rect(node, panel), node)
	if _has_arcane_preview(focused):
		_draw_arcane_branches(panel, tree)
	for id: StringName in NODES:
		var node: Dictionary = NODES[id]
		if _is_visible_node(node):
			_draw_node(node, _node_rect(node, panel), id == selected[active_tab], _hover_strength.get(id, 0.0))
	_draw_detail(focused, _detail_rect(panel))
	_draw_footer(panel)
	if hovered != &"":
		_draw_tooltip(NODES[hovered], panel)

func _army_roster_rect(panel: Rect2) -> Rect2:
	var top := HEADER_HEIGHT + 30.0
	var bottom := panel.end.y - FOOTER_HEIGHT - 32.0
	var width := clampf(panel.size.x * 0.285, 420.0, 600.0)
	return Rect2(Vector2(panel.end.x - width - 26.0, top), Vector2(width, bottom - top))

func army_preview_count(role: int) -> int:
	return clampi(army_live_by_role[role],0,24)

func army_summary() -> Vector3i:
	var living:=0
	var total:=0
	for role in army_total_by_role.size():
		living+=army_live_by_role[role]
		total+=army_total_by_role[role]
	return Vector3i(living,total,maxi(0,total-living))

func _draw_army_formation(box: Rect2) -> void:
	UpgradeArt.plate(self, box, Color("#1b1726"), Color("#806b51"), 16.0, true)
	draw_string(_font, box.position + Vector2(24, 46), "생존 병력 · 자동 배치 미리보기", HORIZONTAL_ALIGNMENT_LEFT, -1, 29, PAPER)
	var inner := box.grow(-30.0)
	inner.position.y += 48.0
	inner.size.y -= 84.0
	UpgradeArt.sigil(self, inner.get_center(), minf(inner.size.x * 0.46, inner.size.y * 0.48), Color("#9275df38"))
	var bands := [[ArmyFormation.GIANT,ArmyFormation.SHIELD],[ArmyFormation.WEAK],[ArmyFormation.ARCHER,ArmyFormation.MAGE]]
	var names := ["전방","중앙","후방"]
	for band in 3:
		var area := Rect2(inner.position + Vector2(0, inner.size.y * band / 3.0), Vector2(inner.size.x, inner.size.y / 3.0))
		if band > 0:
			draw_line(area.position, area.position + Vector2(area.size.x,0), Color("#524778"), 1.5, true)
		draw_string(_font, area.position + Vector2(2,24), names[band], HORIZONTAL_ALIGNMENT_LEFT, -1, 19, MUTED)
		var count := 0
		for role: int in bands[band]:
			count += army_preview_count(role)
		if count == 0:
			continue
		var columns := mini(count, maxi(1, floori((area.size.x - 40.0) / 58.0)))
		var rows := ceili(float(count) / float(columns))
		var spacing := minf(58.0, minf((area.size.x - 36.0) / columns, (area.size.y - 30.0) / rows))
		var index := 0
		for role: int in bands[band]:
			for i in army_preview_count(role):
				var row := floori(float(index) / columns)
				var row_count := mini(columns, count - row * columns)
				var point := area.get_center() + Vector2((index % columns - (row_count - 1)*0.5)*spacing, (row-(rows-1)*0.5)*spacing + 9.0)
				var radius := spacing * (0.49 if role == ArmyFormation.GIANT else 0.40)
				var ink := Color.WHITE
				TroopPose.draw_team_ring(self, point + Vector2(0,radius*0.44), radius*0.82, true)
				_draw_army_portrait(Rect2(point-Vector2.ONE*radius,Vector2.ONE*radius*2.0),role,ink)
				index += 1
	var summary:=army_summary()
	if summary.x==0:
		_draw_army_center("현재 생존 병력이 없습니다.",box.get_center(),26,MUTED,box.size.x-48.0)
	_draw_army_center("생존 %d기 · 병과별 최대 24기 표시 (실제 위치 아님)" % summary.x, Vector2(box.get_center().x,box.end.y-18.0), 18, MUTED,box.size.x-48.0)

func _draw_army_roster(box: Rect2) -> void:
	UpgradeArt.plate(self,box,Color("#1b1726"),Color("#806b51"),16.0,true)
	draw_string(_font,box.position+Vector2(24,42),"군단 현황",HORIZONTAL_ALIGNMENT_LEFT,-1,29,PAPER)
	draw_string(_font,box.position+Vector2(24,70),army_location,HORIZONTAL_ALIGNMENT_LEFT,-1,18,MUTED)
	var summary:=army_summary()
	draw_string(_font,box.position+Vector2(24,111),"생존 %d / 전체 %d · 전사 %d" % [summary.x,summary.y,summary.z],HORIZONTAL_ALIGNMENT_LEFT,box.size.x-48,25,GOLD)
	var height := minf(112.0,(box.size.y-260.0)/ArmyFormation.SIZES.size())
	for role in ArmyFormation.SIZES.size():
		var row := Rect2(box.position+Vector2(16,135+role*height),Vector2(box.size.x-32,height-6))
		UpgradeArt.plate(self,row,Color("#292132"),STROKE,9.0)
		var side := minf(48.0,row.size.y-8)
		_draw_army_portrait(Rect2(row.position+Vector2(8,4),Vector2.ONE*side),role)
		draw_string(_font,row.position+Vector2(side+18,28),ArmyFormation.ROLE_NAMES[role],HORIZONTAL_ALIGNMENT_LEFT,-1,24,PAPER)
		draw_string(_font,row.position+Vector2(side+18,54),"생존 %d / 전체 %d · 전사 %d" % [army_live_by_role[role],army_total_by_role[role],maxi(0,army_total_by_role[role]-army_live_by_role[role])],HORIZONTAL_ALIGNMENT_LEFT,-1,21,MUTED)
		var base_hp := BattalionBattle.unit_max_health(ArmyFormation.BATTLE_ROLES[role],0,true)
		var attacks := [SkeletonInfantry.POWER,GiantSkeleton.SWEEP_DAMAGE,SoldierFire.base_power(false),SoldierFire.base_power(true),0.0]
		var base_attack := BattalionBattle.unit_base_power(attacks[role],0,true,ArmyFormation.BATTLE_ROLES[role])
		var stats := "기본 HP %d · 공격 %d" % [int(base_hp),int(base_attack)] if role != ArmyFormation.SHIELD else "기본 HP %d · 방어" % int(base_hp)
		draw_string(_font,row.position+Vector2(side+18,79),stats,HORIZONTAL_ALIGNMENT_LEFT,row.size.x-side-30.0,20,GOLD)
		var track:=Rect2(row.position+Vector2(side+18,row.size.y-13),Vector2(maxf(1.0,row.size.x-side-30),5))
		var share:=float(army_live_by_role[role])/maxf(1.0,army_total_by_role[role])
		draw_rect(track,Color("#100d17"))
		draw_rect(Rect2(track.position,Vector2(track.size.x*clampf(share,0.0,1.0),5)),Color("#91c9c2"))
		draw_rect(track,Color(STROKE,0.5),false,1.0)
	var chances := recruitment_probability_lines()
	_draw_army_center(chances[0],Vector2(box.get_center().x,box.end.y-72),18,GOLD,box.size.x-32.0)
	_draw_army_center(chances[1],Vector2(box.get_center().x,box.end.y-48),16,MUTED,box.size.x-32.0)
	_draw_army_center("언데드 기본 체력·공격 50% · 최소 1",Vector2(box.get_center().x,box.end.y-18),17,MUTED,box.size.x-48.0)

func recruitment_probability_lines() -> PackedStringArray:
	var percent := 100 if recruitment_opening_guarantee else BattalionBattle.recruitment_percent(recruitment_override_percent)
	var detail := "숯길 초기 모집 보장" if recruitment_opening_guarantee else "모든 편입 가능 병종 공통"
	return PackedStringArray(["아군 편입 확률 %d%%" % percent, detail])

func _draw_army_center(label: String, origin: Vector2, size: int, ink: Color, available: float) -> void:
	draw_string(_font,origin-Vector2(available*0.5,0),label,HORIZONTAL_ALIGNMENT_CENTER,available,size,ink)

func _draw_army_portrait(frame: Rect2, role: int, tint := Color.WHITE) -> void:
	var cell := Rect2(Vector2.ZERO, SkeletonPose.CELL)
	if role == ArmyFormation.GIANT:
		cell = GiantSkeletonPose.PORTRAIT
	elif role == ArmyFormation.SHIELD or role == ArmyFormation.ARCHER:
		cell = Rect2(Vector2.ZERO, TroopPose.DIRECTIONAL_CELL)
	elif role == ArmyFormation.MAGE:
		cell = Rect2(Vector2(1.0, TroopPose.MAGE_ROW) * TroopPose.MINIATURE_REGION, TroopPose.MINIATURE_REGION)
		frame.size.y *= 0.83
		frame.position.y += frame.size.y * 0.13
	draw_texture_rect_region(ARMY_ATLASES[role], frame, cell, tint)

func _draw_arcane_branches(panel: Rect2, tree: Rect2) -> void:
	var root := _node_rect(NODES[&"arcane_volley"], panel)
	var formation := _node_rect(NODES[&"arcane_double"], panel)
	var beam := _node_rect(NODES[&"arcane_flash_beam"], panel)
	var homing := _node_rect(NODES[&"arcane_focus_shell"], panel)
	var y := formation.position.y - 43.0
	var formation_heading := Vector2(formation.get_center().x, y)
	var type_x := (beam.get_center().x + homing.get_center().x) * 0.5
	var type_heading := Vector2(minf(type_x, tree.end.x - 130.0), y)
	var stem_y := root.get_center().y
	var left_stem := PackedVector2Array([Vector2(root.position.x, stem_y),
		Vector2(formation_heading.x, stem_y), formation_heading])
	var right_stem := PackedVector2Array([Vector2(root.end.x, stem_y), Vector2(type_heading.x, stem_y), type_heading])
	var formation_node: Dictionary = NODES[&"arcane_double"]
	var beam_node: Dictionary = NODES[&"arcane_flash_beam"]
	_draw_link_path(left_stem, formation_node)
	var shell_node: Dictionary = NODES[&"arcane_focus_shell"]
	_draw_link_path(right_stem, shell_node if arcane_projectile == ArcaneVolley.Projectile.SHELL or _previews_unlock(shell_node) else beam_node)
	_draw_heading_link(formation_heading, formation, formation_node)
	_draw_heading_link(type_heading, homing, NODES[&"arcane_focus_shell"])
	_draw_heading_link(type_heading, beam, beam_node)
	var independent := _node_rect(NODES[&"arcane_tracking"], panel)
	var independent_heading := Vector2(independent.get_center().x, y)
	_draw_heading_link(independent_heading, independent, NODES[&"arcane_tracking"])
	var ricochet := _node_rect(NODES[&"arcane_ricochet"], panel)
	var rail_x := independent.position.x - 15.0
	_draw_link_path(PackedVector2Array([Vector2(rail_x, y), Vector2(rail_x, ricochet.get_center().y),
		Vector2(ricochet.position.x, ricochet.get_center().y)]), NODES[&"arcane_ricochet"])
	var slow_node: Dictionary = NODES[&"arcane_slow"]
	var slow := _node_rect(slow_node, panel)
	_draw_link_path(PackedVector2Array([Vector2(rail_x, ricochet.get_center().y), Vector2(rail_x, slow.get_center().y),
		Vector2(slow.position.x, slow.get_center().y)]), slow_node)
	_draw_branch_heading(independent_heading, "독립 테크", 156.0)
	_draw_branch_heading(formation_heading, "발사 방식")
	_draw_branch_heading(type_heading, "투사체 유형")

func _draw_heading_link(heading: Vector2, child: Rect2, node: Dictionary) -> void:
	var fork_y := child.position.y - 12.0
	var x := child.get_center().x
	_draw_link_path(PackedVector2Array([heading, Vector2(heading.x, fork_y),
		Vector2(x, fork_y), Vector2(x, child.position.y)]), node)

func _draw_branch_heading(center: Vector2, title: String, width := 206.0) -> void:
	var box := Rect2(center - Vector2(width * 0.5, 17.0), Vector2(width, 34.0))
	UpgradeArt.plate(self, box, Color("#12172f"), Color("#575282"), 8.0)
	draw_string(_font, box.position + Vector2(0, 24), title, HORIZONTAL_ALIGNMENT_CENTER, box.size.x, 21, PAPER)

func _draw_link(parent: Rect2, child: Rect2, node: Dictionary) -> void:
	var line := PackedVector2Array([Vector2(parent.get_center().x, parent.end.y), Vector2(child.get_center().x, child.position.y)])
	_draw_link_path(line, node)

func _draw_link_path(line: PackedVector2Array, node: Dictionary) -> void:
	var rank := _arcane_rank_for(node)
	if rank > 0 and rank <= _applied_rank(node):
		draw_polyline(line, Color("#8274f751"), 12.0, true)
		draw_polyline(line, Color("#a88affb4"), 5.0, true)
		draw_polyline(line, Color("#cfbcff"), 2.5, true)
	elif _previews_unlock(node):
		var pulse := 0.5 + 0.5 * sin(_elapsed * 4.2)
		draw_polyline(line, Color("#8764f5", 0.18 + pulse * 0.18), 8.0, true)
		draw_polyline(line, Color("#9b89e7", 0.70 + pulse * 0.25), 2.0, true)
	else:
		draw_polyline(line, Color("#343653"), 2.5, true)

func _draw_header(panel: Rect2, cursor: Vector2) -> void:
	var header := Rect2(0.0, -10.0, panel.size.x, HEADER_HEIGHT + 10.0)
	UpgradeArt.plate(self, header, Color("#1a1423"), Color("#806b51"), 3.0)
	UpgradeArt.halo(self, Vector2(64.0, 49.0), 60.0, Color("#7547f295"))
	UpgradeArt.header_icon(self, Vector2(64.0, 50.0))
	draw_string(_font, Vector2(110.0, 64.0), "상태 및 강화", HORIZONTAL_ALIGNMENT_LEFT, -1, 39, PAPER)
	draw_line(Vector2(0.0, HEADER_HEIGHT), Vector2(panel.end.x, HEADER_HEIGHT), Color("#a58a64"), 1.7, true)
	for tab in TABS.size():
		var frame := _tab_rect(panel, tab)
		var current := tab == active_tab
		var edge := Color("#ac97ff") if current else Color("#695842")
		var fill := Color("#392849") if current else (Color("#292033") if frame.has_point(cursor) else Color("#181320"))
		UpgradeArt.plate(self, frame, fill, edge, 14.0, current)
		var text_ink := PAPER if current else MUTED
		var label_width := _font.get_string_size(TABS[tab], HORIZONTAL_ALIGNMENT_LEFT, -1, 30).x
		var group_x := frame.get_center().x - (label_width + 48.0) * 0.5
		var icon_center := Vector2(group_x + 17.0, frame.get_center().y)
		UpgradeArt.tab_icon(self, icon_center, tab, current)
		draw_string(_font, Vector2(group_x + 48.0, frame.position.y + 41.0), TABS[tab], HORIZONTAL_ALIGNMENT_LEFT, -1, 30, text_ink)
	_draw_points(panel)

func _draw_points(panel: Rect2) -> void:
	var overview := active_tab in [Tab.ARMY]
	if overview and souls == null:
		return
	var label := "업그레이드 포인트"
	var amount := UPGRADE_POINTS
	var last_tab := _tab_rect(panel, Tab.PLAYER)
	var available: float = panel.end.x-last_tab.end.x-38.0
	var width := minf(300.0,available)
	if width < 100.0:
		return
	var box := Rect2(Vector2(panel.end.x-width-24.0,20.0),Vector2(width,64.0))
	UpgradeArt.plate(self,box,Color("#211a2b"),Color("#806b51"),10.0)
	if souls != null:
		UpgradeArt.points_crystal(self,box.position+Vector2(24.0,32.0))
		var y := 41.0 if overview else 27.0
		draw_string(_font,box.position+Vector2(45,y),"영혼",HORIZONTAL_ALIGNMENT_LEFT,-1,23,Color("#c5a7f4"))
		draw_string(_font,box.position+Vector2(0,y),str(souls.balance),HORIZONTAL_ALIGNMENT_RIGHT,box.size.x-13,26,Color("#e3ceff"))
		if overview:
			return
		draw_string(_font,box.position+Vector2(45,50),"강화 포인트",HORIZONTAL_ALIGNMENT_LEFT,-1,15,MUTED)
		draw_string(_font,box.position+Vector2(0,50),str(amount),HORIZONTAL_ALIGNMENT_RIGHT,box.size.x-13,17,PAPER)
	else:
		draw_string(_font,box.position+Vector2(12,40),label,HORIZONTAL_ALIGNMENT_LEFT,-1,18,PAPER)
		draw_string(_font,box.position+Vector2(0,40),str(amount),HORIZONTAL_ALIGNMENT_RIGHT,box.size.x-12,23,GOLD)

func _draw_sidebar_backdrop(panel: Rect2, bottom: float) -> void:
	var width := _sidebar_width(panel)
	draw_rect(Rect2(0.0, HEADER_HEIGHT, width, bottom - HEADER_HEIGHT), Color("#110e1ade"))
	draw_line(Vector2(width, HEADER_HEIGHT), Vector2(width, bottom - 8.0), Color("#806b51"), 1.2, true)

func _draw_sidebar(panel: Rect2, cursor: Vector2, focused: Dictionary) -> void:
	_draw_sidebar_backdrop(panel, _detail_rect(panel).position.y)
	var roots: Array = ROOTS_BY_TAB[active_tab]
	for row in roots.size():
		var id: StringName = roots[row]
		var node: Dictionary = NODES[id]
		var frame := _sidebar_rect(panel, row)
		var current := _root_id(focused) == id
		var ink := _node_ink(node)
		var edge := ink if current else (Color("#8580ad") if frame.has_point(cursor) else Color("#695842"))
		UpgradeArt.plate(self, frame, Color("#382844") if current else Color("#1b1726"), edge, 14.0, current)
		if current:
			UpgradeArt.corners(self, frame, Color(ink, 0.48), 12.0)
		_draw_item_icon(node, Rect2(frame.position + Vector2(14.0, 9.0), Vector2(63, 63)), ink)
		var label_x := 88.0
		if node.has("slot"):
			var slot: int = node.slot
			draw_string(_font, frame.position + Vector2(82.0, 49.0), BattleSkillBar.KEY_LABELS[slot], HORIZONTAL_ALIGNMENT_LEFT, -1, 17, MUTED)
			label_x = 127.0 if slot == BattleSkillBar.WALL else 103.0
		draw_string(_font, frame.position + Vector2(label_x, 50.0), node.name, HORIZONTAL_ALIGNMENT_LEFT, frame.size.x - label_x - 8.0, 22, PAPER)

func _draw_tree_title(tree: Rect2, focused: Dictionary) -> void:
	var root: Dictionary = NODES[_root_id(focused)]
	var ink := _node_ink(root)
	var icon := Rect2(tree.position + Vector2(37.0, 31.0), Vector2(83.0, 83.0))
	_draw_item_icon(root, icon, ink)
	var title := icon.position + Vector2(105.0, 34.0)
	draw_string_outline(_font, title, root.name, HORIZONTAL_ALIGNMENT_LEFT, -1, 39, 4, Color("#080b16"))
	draw_string(_font, title, root.name, HORIZONTAL_ALIGNMENT_LEFT, -1, 39, PAPER)
	if root.has("hint"):
		draw_string(_font, title + Vector2(0.0, 38.0), root.hint, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, MUTED)

func _draw_node(node: Dictionary, frame: Rect2, pinned: bool, hover: float) -> void:
	var ink := _node_ink(node)
	var rank := _arcane_rank_for(node)
	var rise := smoothstep(0.0, 1.0, hover)
	var visual := frame.grow(4.5 * rise)
	if rank > 0:
		var applied := _applied_rank(node)
		var owned := rank <= applied
		var available := _unlock_steps(node) > 0
		var on_path := _previews_unlock(node)
		var ultimate := rank == ArcaneVolley.CONSTELLATION
		var pulse := (0.5 + sin(_elapsed * 4.0) * 0.5) if on_path else 0.0
		var edge := Color("#fff0a9") if pinned else (Color("#b690ff") if owned or on_path else Color("#786f9a"))
		edge = edge.lerp(Color.WHITE, rise * 0.40 + 0.13 * pulse)
		var fill := Color("#302453") if owned or pinned or on_path else Color("#151c31")
		if on_path or rise > 0.0:
			UpgradeArt.halo(self, visual.get_center(), visual.size.x * 1.06, Color(edge, 0.13 + pulse * 0.24 + rise * 0.19))
		UpgradeArt.plate(self, visual, fill, edge, 13.0 if ultimate else 9.0, pinned or owned)
		UpgradeArt.corners(self, visual, Color(edge, 0.86 if owned or pinned else 0.55), 16.0 if ultimate else 11.0)
		if node.get("independent") == &"ricochet":
			UpgradeArt.ricochet_icon(self, visual.get_center(), visual.size.x * 0.33)
		elif node.get("independent") == &"slow":
			UpgradeArt.slow_icon(self, visual.get_center(), visual.size.x * 0.33)
		elif node.has("stat") or node.get("independent") == &"lightning_field":
			_draw_item_icon(node, visual.grow(-11.0), ink)
		elif _is_independent(node):
			UpgradeArt.tracking_icon(self, visual.get_center(), visual.size.x * 0.31)
		elif _is_shell(node):
			UpgradeArt.shell_icon(self, visual.get_center(), visual.size.x * 0.34, rank, not (owned or on_path))
		elif _is_beam(node):
			UpgradeArt.projectile_type_icon(self, visual.get_center(), visual.size.x * 0.94, rank, not (owned or on_path))
		else:
			UpgradeArt.tier_icon(self, visual.get_center(), visual.size.x * 0.79, rank, not (owned or on_path))
		if ultimate:
			UpgradeArt.gem(self, Vector2(visual.get_center().x, visual.position.y), 8.0, edge)
		if node.name == _burst_name:
			_draw_upgrade_burst(visual.get_center(), edge)
		var label: String = node.name
		var label_point := Vector2(frame.end.x + (12.0 if _is_independent(node) else 27.0), frame.get_center().y + 10.0)
		var font_size := 24 if _is_independent(node) else (30 if ultimate else 27)
		draw_string_outline(_font, label_point, label, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 5, Color("#090b18"))
		draw_string(_font, label_point, label, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, PAPER if owned or pinned else (Color("#e4caff") if available else Color("#8584aa")))
		return
	if node.get("planned", false):
		UpgradeArt.plate(self, visual, Color("#141a2a"), Color("#9694b4") if pinned else Color("#565877"), 9.0)
		UpgradeArt.projectile_type_icon(self, visual.get_center(), visual.size.x * 0.91, 0, true)
		var text := Vector2(frame.end.x + 18.0, frame.get_center().y)
		draw_string(_font, text, node.name, HORIZONTAL_ALIGNMENT_LEFT, -1, 25, PAPER if pinned else MUTED)
		draw_string(_font, text + Vector2(0.0, 27.0), node.hint, HORIZONTAL_ALIGNMENT_LEFT, -1, 19, MUTED)
		return
	var edge := Color("#a6d6ff") if pinned or rise > 0.32 else ink
	UpgradeArt.plate(self, visual, Color("#1a203d"), edge, 14.0, true)
	UpgradeArt.corners(self, visual, edge, 15.0)
	_draw_item_icon(node, visual.grow(-11.0), ink)
	var label_width := frame.size.x + 200.0
	draw_string(_font, frame.position + Vector2(-100.0, frame.size.y + 30.0), node.name, HORIZONTAL_ALIGNMENT_CENTER, label_width, 26, PAPER)
	draw_string(_font, frame.position + Vector2(0, frame.size.y + 49.0), "기본", HORIZONTAL_ALIGNMENT_CENTER, frame.size.x, 15, MUTED)

func _draw_upgrade_burst(center: Vector2, ink: Color) -> void:
	var age := (_elapsed - _burst_at) / 0.58
	if age >= 1.0:
		return
	var fade := (1.0 - age) * (1.0 - age)
	UpgradeArt.halo(self, center, 100.0, Color(ink, 0.67 * fade))
	draw_arc(center, lerpf(27.0, 84.0, age), 0.0, TAU, 48, Color(ink, fade * 0.84), 2.4, true)
	for i in 16:
		var axis := Vector2.from_angle(i * 2.3999)
		var distance := lerpf(34.0, 78.0 + float(i % 5) * 11.0, age)
		UpgradeArt.gem(self, center + axis * distance, (3.8 - age * 2.8), Color(ink, fade))

func _draw_detail(node: Dictionary, box: Rect2) -> void:
	var rank := _arcane_rank_for(node)
	var ink := _node_ink(node)
	var final_rank := rank == ArcaneVolley.CONSTELLATION
	var accent := GOLD if final_rank else ink
	UpgradeArt.plate(self, box, Color("#211929"), Color("#a58a64"), 15.0)
	UpgradeArt.corners(self, box, Color("#9f83cd88"), 19.0)
	var preview_width := clampf(box.size.x * 0.21, 235.0, 410.0)
	var preview := Rect2(box.position + Vector2(24, 19), Vector2(preview_width, box.size.y - 38.0))
	if _has_arcane_preview(node):
		UpgradeArt.plate(self, preview, Color("#080b1a"), Color(accent, 0.65 if final_rank else 0.55), 10.0)
		draw_texture_rect(_preview_view.get_texture(), preview.grow(-7.0), false)
		UpgradeArt.corners(self, preview, Color(accent, 0.65 if final_rank else 0.55))
	elif node.get("planned", false):
		UpgradeArt.plate(self, preview, Color("#080b1a"), Color("#535473"), 10.0)
		UpgradeArt.projectile_type_icon(self, preview.get_center(), 114.0, 0, true)
	elif node.has("stat") or node.get("independent") == &"lightning_field":
		UpgradeArt.preview_backdrop(self, preview, ink)
		var extent := Vector2.ONE * 118.0
		_draw_item_icon(node, Rect2(preview.get_center() - extent * 0.5, extent), ink)
	else:
		UpgradeArt.preview(self, preview, node.slot, ink)
	var info_x := preview.end.x + 32.0
	var has_action := rank > 0 or _can_equip(node)
	var stats := _comparison_rect(box, int(has_action))
	var label: String = node.name
	var title_y := box.position.y + 57.0 if node.has("detail") else box.get_center().y + 13.0
	draw_string(_font, Vector2(info_x, title_y), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 36, accent.lerp(PAPER, 0.28))
	if node.has("detail"):
		var paragraph := TextParagraph.new()
		var text_end := box.end.x - 24.0 if node.get("planned", false) else stats.position.x - 28.0
		paragraph.width = maxf(1.0, text_end - info_x)
		paragraph.add_string(node.detail, _font, 24)
		paragraph.draw(get_canvas_item(), Vector2(info_x, box.position.y + 74.0), Color("#d9e5f5"))
	if not node.get("planned", false):
		_draw_comparison(stats, node, ink)
	if has_action:
		_draw_unlock_action(_action_rect(box), node)

func _comparison_rect(box: Rect2, rank: int) -> Rect2:
	var right_edge := box.end.x - 24.0
	var width := clampf(box.size.x * 0.32, 307.0, 568.0)
	if rank > 0:
		right_edge = _action_rect(box).position.x - 22.0
		width = clampf(box.size.x * 0.25, 280.0, 430.0)
	return Rect2(Vector2(right_edge - width, box.position.y + 19.0), Vector2(width, box.size.y - 38.0))

func _action_rect(box: Rect2) -> Rect2:
	var width := clampf(box.size.x * 0.14, 176.0, 232.0)
	return Rect2(Vector2(box.end.x - width - 24.0, box.get_center().y - 43.0), Vector2(width, 64.0))

func _draw_comparison(box: Rect2, node: Dictionary, ink: Color) -> void:
	var slot: int = node.get("slot", -1)
	var rank := _arcane_rank_for(node)
	UpgradeArt.plate(self, box, Color("#181f35"), Color("#4e4974"), 10.0)
	if node.get("independent") == &"lightning_field":
		_draw_lightning_comparison(box, ink)
	elif node.get("independent") == &"responsive_flight":
		_draw_flight_comparison(box, ink)
	elif node.get("independent") == &"ricochet":
		var cadence := "연쇄  1회"
		if arcane_projectile == ArcaneVolley.Projectile.BEAM:
			cadence += "  ·  후속 빔 %d틱" % ArcaneBeam.TICK_COUNTS[arcane_beam_rank]
		draw_string(_font, box.position + Vector2(20.0, 55.0), cadence, HORIZONTAL_ALIGNMENT_LEFT, -1, 24, PAPER)
		draw_string(_font, box.position + Vector2(20.0, 98.0), "첫 피격점 기준 %dpx · 무작위" % BattleWeapons.ARCANE_CHAIN_REACH, HORIZONTAL_ALIGNMENT_LEFT, -1, 24, GOLD)
		draw_string(_font, box.position + Vector2(20.0, 143.0), "연쇄 공격  ·  고정 피해 %d" % int(BattleWeapons.CHAIN_DAMAGE), HORIZONTAL_ALIGNMENT_LEFT, -1, 20, MUTED)
	elif node.get("independent") == &"slow":
		draw_string(_font, box.position + Vector2(20.0, 62.0), "이동속도 −15%", HORIZONTAL_ALIGNMENT_LEFT, -1, 28, GOLD)
		draw_string(_font, box.position + Vector2(20.0, 115.0), "지속 0.35초", HORIZONTAL_ALIGNMENT_LEFT, -1, 24, PAPER)
	elif _is_independent(node):
		draw_string(_font, box.position + Vector2(20.0, 56.0), "표적 탐색 범위", HORIZONTAL_ALIGNMENT_LEFT, -1, 22, PAPER)
		draw_string(_font, box.position + Vector2(20.0, 99.0), "공격 사거리 안", HORIZONTAL_ALIGNMENT_LEFT, -1, 29, GOLD)
		draw_string(_font, box.position + Vector2(20.0, 143.0), "커서 가까운 적 우선", HORIZONTAL_ALIGNMENT_LEFT, -1, 20, MUTED)
	elif _is_shell(node):
		_draw_shell_comparison(box, rank)
	elif _is_beam(node):
		_draw_beam_comparison(box, rank, arcane_beam_rank)
	elif slot == BattleWeapons.Weapon.VOLLEY:
		_draw_arcane_rate(box, rank, arcane_rank)
		if node == NODES[&"arcane_volley"]:
			draw_string(_font, box.position + Vector2(20.0, 156.0), "공격 사거리: 스테이지 전역",
				HORIZONTAL_ALIGNMENT_LEFT, -1, 22, PAPER)
	else:
		draw_string(_font, box.position + Vector2(19.0, 32.0), "기본 정보", HORIZONTAL_ALIGNMENT_LEFT, -1, 19, MUTED)
		var data := _detail_values(node)
		for i in data.size():
			var row: Array = data[i]
			var y := box.position.y + 68.0 + i * 37.0
			draw_string(_font, Vector2(box.position.x + 19.0, y), row[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 21, PAPER)
			draw_string(_font, Vector2(box.position.x + 146.0, y), row[1], HORIZONTAL_ALIGNMENT_RIGHT, box.size.x - 168.0, 24, ink)
			if i == 0 and data.size() > 1:
				draw_line(Vector2(box.position.x + 16.0, y + 12.0), Vector2(box.end.x - 16.0, y + 12.0), Color("#302e49"), 1.0)

func _draw_lightning_comparison(box: Rect2, ink: Color) -> void:
	var rows := [
		["마비", "%.1f초 → %.1f초" % [BattleSpells.LIGHTNING_STUN, BattleSpells.FIELD_STUN]],
		["재사용 대기", "%.0f초 → %.0f초" % [BattleSpells.COOLDOWNS[1], BattleSpells.FIELD_COOLDOWN]],
		["효과 반경", "%.0f px" % BattleSpells.FIELD_RADIUS],
		["최대 지정 거리", "%.0f px" % BattleSpells.FIELD_REACH],
	]
	for i in rows.size():
		var y := box.position.y + 37.0 + i * 37.0
		draw_string(_font, Vector2(box.position.x + 18.0, y), rows[i][0], HORIZONTAL_ALIGNMENT_LEFT, -1, 21, PAPER)
		draw_string(_font, Vector2(box.position.x + 160.0, y), rows[i][1], HORIZONTAL_ALIGNMENT_RIGHT, box.size.x - 177.0, 22, ink)

func _draw_flight_comparison(box: Rect2, ink: Color) -> void:
	var labels := ["최고속도 도달", "완전 정지", "정지 전 밀림"]
	var before := ["%.0f ms" % flight_inertia.x, "%.0f ms" % flight_inertia.y, "%.1f px" % flight_inertia.z]
	var after := ["즉시", "즉시", "0 px"]
	for row in labels.size():
		var y := box.position.y + 45.0 + row * 45.0
		draw_string(_font, Vector2(box.position.x + 18.0, y), labels[row], HORIZONTAL_ALIGNMENT_LEFT, -1, 21, PAPER)
		var value_x := box.position.x + box.size.x * 0.49
		draw_string(_font, Vector2(value_x, y), "%s  →  %s" % [before[row], after[row]],
			HORIZONTAL_ALIGNMENT_RIGHT, box.end.x - value_x - 18.0, 22, ink)

func _draw_unlock_action(box: Rect2, node: Dictionary) -> void:
	var steps := _unlock_steps(node)
	if steps > 0 or _can_equip(node):
		var hovered := box.has_point(get_local_mouse_position())
		var fill := Color("#61449b") if hovered else Color("#4c337a")
		UpgradeArt.plate(self, box, fill, Color("#b498ff"), 10.0, true)
		var label := "장착하기" if steps == 0 else ("해금하기" if steps == 1 else "%d단계 일괄 해금" % steps)
		draw_string(_font, box.position + Vector2(0.0, 42.0), label, HORIZONTAL_ALIGNMENT_CENTER, box.size.x, 27, PAPER)
		draw_string(_font, Vector2(box.position.x, box.end.y + 25.0), "무료", HORIZONTAL_ALIGNMENT_CENTER, box.size.x, 18, MUTED)
		return
	var cancel_steps := _applied_rank(node) - _arcane_rank_for(node) + 1
	var hint := "노드 우클릭으로 취소" if cancel_steps == 1 else "노드 우클릭 · %d단계 취소" % cancel_steps
	var type := _projectile_for(node)
	var status := "해금됨" if type != ArcaneVolley.Projectile.BOLT and type != arcane_projectile else "적용됨"
	draw_string(_font, box.position + Vector2(0.0, 42.0), status, HORIZONTAL_ALIGNMENT_CENTER, box.size.x, 24, PAPER)
	draw_string(_font, Vector2(box.position.x, box.end.y + 25.0), hint, HORIZONTAL_ALIGNMENT_CENTER, box.size.x, 18, MUTED)

func _draw_shell_comparison(box: Rect2, rank: int) -> void:
	var rows := [["직격 피해", ArcaneShell.DIRECT], ["첫 폭발 피해", ArcaneShell.SPLASH], ["폭발 반경", ArcaneShell.RADII]]
	if rank == ArcaneShell.FINAL:
		rows.append(["두 번째 폭발", [0.0, 0.0, 0.0, 0.0, ArcaneShell.ECHO_DAMAGE]])
	for i in rows.size():
		var values: Array = rows[i][1]
		var y := box.position.y + (40.0 + 34.0 * i if rows.size() == 4 else 50.0 + 48.0 * i)
		var current: float = values[arcane_shell_rank]
		var suffix := "px" if i == 2 else ""
		var value := CombatHealthView.format_amount(values[rank]) + suffix
		if arcane_shell_rank > 0 and rank > arcane_shell_rank and current != values[rank]:
			value = "%s → %s" % [CombatHealthView.format_amount(current) + suffix, value]
		elif i == 0 and arcane_shell_rank == 0 and arcane_projectile == ArcaneVolley.Projectile.BOLT:
			value = "%s → %s" % [CombatHealthView.format_amount(BattleWeapons.VOLLEY_BOLT_DAMAGE), value]
		draw_string(_font, Vector2(box.position.x + 18.0, y), rows[i][0], HORIZONTAL_ALIGNMENT_LEFT, -1, 21, PAPER)
		draw_string(_font, Vector2(box.position.x, y), value, HORIZONTAL_ALIGNMENT_RIGHT, box.size.x - 22.0, 25, GOLD)

func _draw_beam_comparison(box: Rect2, rank: int, current_rank: int) -> void:
	var current_damage: float = ArcaneBeam.DAMAGE_PER_TICK[current_rank] if current_rank > 0 else BattleWeapons.VOLLEY_BOLT_DAMAGE
	var current_ticks: int = ArcaneBeam.TICK_COUNTS[current_rank] if current_rank > 0 else 1
	var data := [
		["틱당 피해", CombatHealthView.format_amount(current_damage), CombatHealthView.format_amount(ArcaneBeam.DAMAGE_PER_TICK[rank])],
		["최대 적중", "%d회" % current_ticks, "%d회" % ArcaneBeam.TICK_COUNTS[rank]],
	]
	for i in data.size():
		var row: Array = data[i]
		var y := box.position.y + 68.0 + i * 58.0
		draw_string(_font, Vector2(box.position.x + 22.0, y), row[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 22, PAPER)
		if rank > current_rank:
			draw_string(_font, Vector2(box.position.x + box.size.x * 0.44, y), row[1], HORIZONTAL_ALIGNMENT_CENTER, box.size.x * 0.16, 26, MUTED)
			draw_string(_font, Vector2(box.position.x + box.size.x * 0.64, y), "→", HORIZONTAL_ALIGNMENT_CENTER, box.size.x * 0.10, 23, GOLD)
		draw_string(_font, Vector2(box.position.x + box.size.x * 0.78, y), row[2], HORIZONTAL_ALIGNMENT_CENTER, box.size.x * 0.17, 27, GOLD)
		if i == 0:
			draw_line(Vector2(box.position.x + 16.0, y + 20.0), Vector2(box.end.x - 16.0, y + 20.0), Color("#302e49"), 1.0)


func _draw_arcane_rate(box: Rect2, rank: int, current_rank: int) -> void:
	draw_string(_font, box.position + Vector2(20.0, 35.0), "초당 마법진 발사량", HORIZONTAL_ALIGNMENT_LEFT, -1, 22, MUTED)
	var value := _arcane_rate_text(rank) + "회/초"
	if rank <= current_rank:
		draw_string(_font, box.position + Vector2(19.0, 115.0), value, HORIZONTAL_ALIGNMENT_CENTER, box.size.x - 38.0, 42, GOLD)
		return
	var y := box.position.y + 115.0
	var width := box.size.x * 0.39
	draw_string(_font, Vector2(box.position.x + box.size.x * 0.07, y), _arcane_rate_text(current_rank), HORIZONTAL_ALIGNMENT_CENTER, width, 34, MUTED)
	draw_string(_font, Vector2(box.get_center().x - 17.0, y), "→", HORIZONTAL_ALIGNMENT_CENTER, 34.0, 27, GOLD)
	draw_string(_font, Vector2(box.position.x + box.size.x * 0.53, y), value, HORIZONTAL_ALIGNMENT_CENTER, box.size.x * 0.44, 33 if rank == ArcaneVolley.CONSTELLATION else 39, GOLD)

func _arcane_rate_text(rank: int) -> String:
	if rank == ArcaneVolley.CONSTELLATION:
		var average_gap := (ArcaneVolley.CONSTELLATION_MIN_GAP + ArcaneVolley.CONSTELLATION_MAX_GAP) * 0.5
		return "약 %d" % roundi(1.0 / average_gap)
	if rank == ArcaneVolley.SURROUNDING:
		return "%.1f" % (1.0 / ArcaneVolley.SURROUNDING_INTERVAL)
	return "%.1f" % (ArcaneVolley.front_bolt_count(rank) / ArcaneVolley.FRONT_INTERVAL)

func _detail_values(node: Dictionary) -> Array:
	if node.has("stat"):
		var value := "%.0f%s" % [player_base_values.get(node.stat, 0.0), node.get("unit", "")]
		return [[node.stat_name, value]]
	var slot: int = node.slot
	match slot:
		BattleWeapons.Weapon.LASER: return [["기본 사거리", "%dpx" % BattleWeapons.LASER_REACH], ["마나", "%d / 발" % BattleWeapons.COSTS[slot]]]
		BattleWeapons.Weapon.FLAME: return [["기본 사거리", "%dpx" % BattleWeapons.FLAME_REACH], ["마나", "%d / 발" % BattleWeapons.COSTS[slot]]]
		BattleSkillBar.WALL: return [["방패 반경", "%dpx" % PlayerShield.RADIUS], ["유지 마나", "초당 %d" % PlayerShield.DRAIN_PER_SECOND]]
		BattleSkillBar.RESURRECTION_SLOT: return [["효과 범위", "반경 360"], ["부활 개수", "제한 없음"], ["부활 체력", "100%"], ["재사용 대기시간", "%.0f초" % BattleSpells.COOLDOWNS[2]]]
	return [["재사용 대기시간", "%.0f초" % BattleSpells.COOLDOWNS[slot - BattleSkillBar.WALL]]]

func _draw_footer(panel: Rect2) -> void:
	var y := panel.end.y - FOOTER_HEIGHT
	draw_rect(Rect2(0.0, y, panel.size.x, FOOTER_HEIGHT), Color("#120e19"))
	draw_line(Vector2(0.0, y), Vector2(panel.end.x, y), Color("#806b51"), 1.5, true)
	if active_tab not in [Tab.ARMY]:
		var player_root_only := active_tab == Tab.PLAYER and _root_id(NODES[selected[active_tab]]) != &"utility"
		var controls := "좌클릭  선택" if player_root_only else "좌클릭  선택 · 적용     우클릭  취소"
		draw_string(_font, Vector2(25.0, y + 33.0), controls, HORIZONTAL_ALIGNMENT_LEFT, -1, 19, MUTED)
		draw_string(_font, Vector2(panel.get_center().x - 100.0, y + 33.0), "런 XP  %d" % run_xp,
			HORIZONTAL_ALIGNMENT_CENTER, 200.0, 19, GOLD)
	if active_tab == Tab.ARMY:
		draw_string(_font,Vector2(25,y+33),"군단 편입 및 배치는 자동으로 진행됩니다.",HORIZONTAL_ALIGNMENT_LEFT,-1,18,MUTED)
	var return_hint := "TAB / ESC   전장으로 돌아가기"
	draw_string(_font, Vector2(panel.end.x - 259.0, y + 33.0), return_hint, HORIZONTAL_ALIGNMENT_RIGHT, 232.0, 17, PAPER)

func _draw_tooltip(node: Dictionary, panel: Rect2) -> void:
	var hint: String = node.get("hint", "")
	if _is_shell(node):
		var rank := _arcane_rank_for(node)
		hint = "직격 %s · 주변 %s · 반경 %dpx" % [CombatHealthView.format_amount(ArcaneShell.DIRECT[rank]), CombatHealthView.format_amount(ArcaneShell.SPLASH[rank]), ArcaneShell.RADII[rank]]
	elif _is_beam(node):
		var rank := _arcane_rank_for(node)
		hint = "틱당 %d 피해 · 최대 %d회" % [ArcaneBeam.DAMAGE_PER_TICK[rank], ArcaneBeam.TICK_COUNTS[rank]]
	elif _has_arcane_preview(node) and not _is_independent(node):
		var rank := _arcane_rank_for(node)
		hint = _arcane_rate_text(rank) + "회/초"
		if rank > arcane_rank:
			hint = "%s → %s" % [_arcane_rate_text(arcane_rank), hint]
	var width := clampf(_font.get_string_size(hint,HORIZONTAL_ALIGNMENT_LEFT,-1,20).x+44.0,240.0,460.0)
	var paragraph:=TextParagraph.new()
	paragraph.width=width-36.0
	paragraph.add_string(hint,_font,20)
	var height:=maxf(82.0,paragraph.get_size().y+59.0)
	var box:=tooltip_rect(_node_rect(node,panel),panel,width,height)
	UpgradeArt.plate(self,box,Color("#241b30"),Color(_node_ink(node),0.87),9.0,true)
	draw_string(_font,box.position+Vector2(18,33),node.name,HORIZONTAL_ALIGNMENT_LEFT,width-36,23,PAPER)
	paragraph.draw(get_canvas_item(),box.position+Vector2(18,44),Color("#dae6f5"))

func tooltip_rect(frame: Rect2,panel: Rect2,width: float,height: float) -> Rect2:
	var tree:=_tree_rect(panel)
	var x:=frame.position.x-width-24.0
	if x<tree.position.x+12.0:
		x=frame.end.x+24.0
	x=clampf(x,tree.position.x+12.0,maxf(tree.position.x+12.0,tree.end.x-width-12.0))
	var y:=clampf(frame.position.y+4.0,tree.position.y+12.0,maxf(tree.position.y+12.0,tree.end.y-height-12.0))
	return Rect2(Vector2(x,y),Vector2(width,height))

func _draw_status() -> void:
	dashboard.draw(self,_font,_panel_rect())

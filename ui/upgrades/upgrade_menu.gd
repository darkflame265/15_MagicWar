class_name UpgradeMenu
extends Control

signal close_requested
signal arcane_rank_changed(rank: int)
signal arcane_beam_rank_changed(rank: int)
signal arcane_tracking_changed(enabled: bool)
signal arcane_ricochet_changed(enabled: bool)

const TABS := ["무기", "스킬"]
const BACKGROUND := preload("res://ui/upgrades/upgrade_background.gdshader")
const ROOTS: Array[StringName] = [&"laser", &"arcane_volley", &"flame_fan", &"aegis", &"lightning", &"golem", &"blink"]
const HEADER_HEIGHT := 100.0
const FOOTER_HEIGHT := 52.0
const DETAIL_HEIGHT := 218.0
const PAPER := Color("#edf3ff")
const MUTED := Color("#9dacc5")
const STROKE := Color("#43516a")
const GOLD := Color("#edc58b")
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
	&"arcane_over_beam": {"slot": 1, "row": 4, "beam": true, "parent": &"arcane_sweep_beam", "name": "초과 빔", "detail": "백색 광주가 최대 다섯 번 타격하고, 마지막 타격 순간 강한 섬광이 터진다."},
	&"arcane_tracking": {"slot": 1, "row": 1, "independent": &"tracking", "name": "자동 추적", "hint": "커서에 가장 가까운 적을 찾는다.", "detail": "커서와 가장 가까운 적을 겨눈다. 빔은 사거리 안의 적을 우선한다."},
	&"arcane_ricochet": {"slot": 1, "row": 2, "independent": &"ricochet", "name": "튕기기", "hint": "사선이 열린 다른 적에게 무작위로 이어진다.", "detail": "피격 적을 중심으로 비전 연사의 사거리 안에서 사선이 열린 다른 적에게 한 번 이어진다."},
	&"arcane_homing": {"slot": 1, "row": 1, "planned": true, "parent": &"arcane_volley", "name": "유도 포탄", "hint": "개발 예정", "detail": "적을 추적하는 포탄. 개발 예정."},
	&"flame_fan": {"slot": 2, "name": "부채꼴 화염", "hint": "가까운 범위의 적 여럿을 태운다.", "detail": "커서 방향으로 부채꼴 화염을 뿜어 가까이 모인 적을 공격한다. 방벽에 가려진 적은 피해를 피할 수 있다."},
	&"aegis": {"slot": 3, "name": "원형 방패", "hint": "버튼을 누르는 동안 자신과 주변 아군을 보호한다.", "detail": "플레이어를 따라다니는 원형 방패를 펼친다. 바깥에서 들어오는 적 탄을 막으며, 유지와 차단에 마나를 쓴다."},
	&"lightning": {"slot": 4, "name": "번개", "hint": "적을 마비시키고 준비 중인 공격을 끊는다.", "detail": "커서 방향으로 빠른 번개를 발사한다. 적에게 명중하면 잠시 마비시키고 진행 중인 공격을 취소한다."},
	&"golem": {"slot": 5, "name": "골렘 소환", "hint": "골렘을 소환해 적의 공격을 끌어낸다.", "detail": "커서 위치에 골렘을 소환한다. 골렘은 가까운 적에게 접근해 공격하고, 주변 적의 주의를 끈다."},
	&"blink": {"slot": 6, "name": "순간이동", "hint": "자신과 주변 아군을 목표 지점으로 옮긴다.", "detail": "F를 눌러 도착 지점을 조준하고, 떼면 자신과 가까운 아군이 함께 이동한다. 착지 가능한 위치를 골라야 한다."},
}

var active_tab := 0
var arcane_rank := 0
var arcane_beam_rank := 0
var arcane_tracking := false
var arcane_ricochet := false
var selected: Array[StringName] = [&"arcane_volley", &"aegis"]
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

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var korean := SystemFont.new()
	korean.font_names = PackedStringArray(["Malgun Gothic", "Noto Sans CJK KR", "Apple SD Gothic Neo"])
	_font = korean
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
	set_process(visible)
	if not visible:
		_preview_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
		return
	_elapsed = 0.0
	_draw_debt = 0.0
	_last_tick = Time.get_ticks_usec()
	_hover_strength.clear()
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
	if not _has_arcane_preview(NODES[selected[active_tab]]):
		return
	_preview_debt += step
	var interval := UPDATE_STEP * 0.5 if _preview.beam_rank > 0 else UPDATE_STEP
	if _preview_debt >= interval:
		_preview.advance(_preview_debt)
		_preview_debt = 0.0
		_preview_view.render_target_update_mode = SubViewport.UPDATE_ONCE

func _sync_preview() -> void:
	_preview_debt = 0.0
	if not visible:
		return
	var node: Dictionary = NODES[selected[active_tab]]
	if _has_arcane_preview(node):
		var beam := _is_beam(node)
		var formation := arcane_rank if beam or _is_independent(node) else _arcane_rank_for(node)
		var beam_rank := _arcane_rank_for(node) if beam else arcane_beam_rank
		_preview.set_configuration(formation, beam_rank, arcane_tracking or node.get("independent") == &"tracking",
			arcane_ricochet or node.get("independent") == &"ricochet")
		_preview_view.render_target_update_mode = SubViewport.UPDATE_ONCE
	else:
		_preview_view.render_target_update_mode = SubViewport.UPDATE_DISABLED

func _has_arcane_preview(node: Dictionary) -> bool:
	return node.slot == BattleWeapons.Weapon.VOLLEY and not node.get("planned", false)

func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode == KEY_TAB or event.physical_keycode == KEY_ESCAPE:
			get_viewport().set_input_as_handled()
			close_requested.emit()
			return
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_LEFT:
			_select_at(event.position)
		elif event.button_index == MOUSE_BUTTON_RIGHT:
			_cancel_at(event.position)
		_sync_preview()
	if event is InputEventMouse:
		queue_redraw()
	get_viewport().set_input_as_handled()

func _select_at(point: Vector2) -> void:
	var panel := _panel_rect()
	for tab in TABS.size():
		if _tab_rect(panel, tab).has_point(point):
			active_tab = tab
			return
	var focused: Dictionary = NODES[selected[active_tab]]
	var rank := _arcane_rank_for(focused)
	if _unlock_steps(focused) > 0 and _action_rect(_detail_rect(panel)).has_point(point):
		_update_rank(focused, rank)
		return
	var root_id := _sidebar_at(point, panel)
	if root_id != &"":
		selected[active_tab] = root_id
		return
	var id := _node_at(point, panel)
	if id != &"":
		var node: Dictionary = NODES[id]
		var clicked_rank := _arcane_rank_for(node)
		if selected[active_tab] == id and _unlock_steps(node) > 0:
			_update_rank(node, clicked_rank)
		selected[active_tab] = id

func _cancel_at(point: Vector2) -> void:
	var id := _node_at(point, _panel_rect())
	if id == &"":
		return
	var node: Dictionary = NODES[id]
	var rank := _arcane_rank_for(node)
	if rank >= 1 and rank <= _applied_rank(node):
		selected[active_tab] = id
		_update_rank(node, rank - 1)

func _update_rank(node: Dictionary, rank: int) -> void:
	var beam := _is_beam(node)
	if rank > _applied_rank(node):
		_burst_name = node.name
		_burst_at = _elapsed
	if node.get("independent") == &"ricochet":
		arcane_ricochet = rank > 0
		arcane_ricochet_changed.emit(arcane_ricochet)
	elif _is_independent(node):
		arcane_tracking = rank > 0
		arcane_tracking_changed.emit(arcane_tracking)
	elif beam:
		arcane_beam_rank = rank
		arcane_beam_rank_changed.emit(rank)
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
	return _has_arcane_preview(focused) and _is_beam(node) == _is_beam(focused) and (
		_arcane_rank_for(node) <= _arcane_rank_for(focused))

func _is_beam(node: Dictionary) -> bool:
	return node.get("beam", false)

func _is_independent(node: Dictionary) -> bool:
	return node.has("independent")

func _applied_rank(node: Dictionary) -> int:
	if node.get("independent") == &"ricochet":
		return int(arcane_ricochet)
	if _is_independent(node):
		return int(arcane_tracking)
	return arcane_beam_rank if _is_beam(node) else arcane_rank

func _arcane_rank_for(node: Dictionary) -> int:
	if _is_independent(node):
		return 1
	return int(node.get("row", 0)) if _has_arcane_preview(node) else 0

func _panel_rect() -> Rect2:
	return get_viewport_rect()

func _tab_rect(panel: Rect2, tab: int) -> Rect2:
	var width := clampf(panel.size.x * 0.135, 180.0, 260.0)
	return Rect2(Vector2(panel.get_center().x - width - 5.0 + tab * (width + 10.0), 29.0), Vector2(width, 62.0))

func _detail_rect(panel: Rect2) -> Rect2:
	return Rect2(Vector2(24.0, panel.end.y - FOOTER_HEIGHT - DETAIL_HEIGHT - 18.0), Vector2(panel.size.x - 48.0, DETAIL_HEIGHT))

func _sidebar_width(panel: Rect2) -> float:
	return clampf(panel.size.x * 0.155, 270.0, 335.0)

func _sidebar_rect(panel: Rect2, slot: int) -> Rect2:
	var row := slot if active_tab == 0 else slot - BattleSkillBar.WALL
	return Rect2(Vector2(23.0, HEADER_HEIGHT + 47.0 + row * 98.0), Vector2(_sidebar_width(panel) - 46.0, 81.0))

func _sidebar_at(point: Vector2, panel: Rect2) -> StringName:
	for id in ROOTS:
		var node: Dictionary = NODES[id]
		if _is_active_tab(node) and _sidebar_rect(panel, node.slot).has_point(point):
			return id
	return &""

func _tree_rect(panel: Rect2) -> Rect2:
	var sidebar := _sidebar_width(panel)
	return Rect2(Vector2(sidebar, HEADER_HEIGHT), Vector2(panel.size.x - sidebar, _detail_rect(panel).position.y - HEADER_HEIGHT))

func _node_rect(node: Dictionary, panel: Rect2) -> Rect2:
	var tree := _tree_rect(panel)
	var row := int(node.get("row", 0))
	var column := 0.50
	if row > 0:
		column = 0.78 if node.get("planned", false) else (0.55 if _is_beam(node) else 0.23)
	if _is_independent(node):
		column = 0.085
	var center_x := tree.position.x + tree.size.x * column
	var width := 106.0 if row == 0 or row == ArcaneVolley.CONSTELLATION else 82.0
	var start_y := tree.position.y + 43.0
	var y := start_y if row == 0 else lerpf(start_y + 187.0, tree.end.y - 125.0, (row - 1) / 3.0)
	return Rect2(Vector2(center_x - width * 0.5, y), Vector2.ONE * width)

func _node_at(point: Vector2, panel: Rect2) -> StringName:
	for id: StringName in NODES:
		var node: Dictionary = NODES[id]
		if _is_visible_node(node) and _node_rect(node, panel).has_point(point):
			return id
	return &""

func _is_active_tab(node: Dictionary) -> bool:
	return (int(node.slot) < BattleSkillBar.WALL) == (active_tab == 0)

func _is_visible_node(node: Dictionary) -> bool:
	return node.slot == NODES[selected[active_tab]].slot

func _draw() -> void:
	var panel := _panel_rect()
	var cursor := get_local_mouse_position()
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
	if focused.slot == BattleWeapons.Weapon.VOLLEY:
		_draw_arcane_branches(panel, tree)
	for id: StringName in NODES:
		var node: Dictionary = NODES[id]
		if _is_visible_node(node):
			_draw_node(node, _node_rect(node, panel), id == selected[active_tab], _hover_strength.get(id, 0.0))
	_draw_detail(focused, _detail_rect(panel))
	_draw_footer(panel)
	if hovered != &"":
		_draw_tooltip(NODES[hovered], panel)

func _draw_arcane_branches(panel: Rect2, tree: Rect2) -> void:
	var root := _node_rect(NODES[&"arcane_volley"], panel)
	var formation := _node_rect(NODES[&"arcane_double"], panel)
	var beam := _node_rect(NODES[&"arcane_flash_beam"], panel)
	var homing := _node_rect(NODES[&"arcane_homing"], panel)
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
	_draw_link_path(right_stem, beam_node)
	_draw_heading_link(formation_heading, formation, formation_node)
	_draw_heading_link(type_heading, homing, NODES[&"arcane_homing"])
	_draw_heading_link(type_heading, beam, beam_node)
	var independent := _node_rect(NODES[&"arcane_tracking"], panel)
	var independent_heading := Vector2(independent.get_center().x, y)
	_draw_heading_link(independent_heading, independent, NODES[&"arcane_tracking"])
	var ricochet := _node_rect(NODES[&"arcane_ricochet"], panel)
	var rail_x := independent.position.x - 15.0
	_draw_link_path(PackedVector2Array([Vector2(rail_x, y), Vector2(rail_x, ricochet.get_center().y),
		Vector2(ricochet.position.x, ricochet.get_center().y)]), NODES[&"arcane_ricochet"])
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
	UpgradeArt.plate(self, header, Color("#111629"), Color("#453963"), 3.0)
	UpgradeArt.halo(self, Vector2(64.0, 49.0), 60.0, Color("#7547f295"))
	UpgradeArt.header_icon(self, Vector2(64.0, 50.0))
	draw_string(_font, Vector2(110.0, 64.0), "업그레이드", HORIZONTAL_ALIGNMENT_LEFT, -1, 43, PAPER)
	draw_line(Vector2(0.0, HEADER_HEIGHT), Vector2(panel.end.x, HEADER_HEIGHT), Color("#624e97"), 1.7, true)
	for tab in TABS.size():
		var frame := _tab_rect(panel, tab)
		var current := tab == active_tab
		var edge := Color("#ac97ff") if current else Color("#414365")
		var fill := Color("#30245d") if current else (Color("#1b2240") if frame.has_point(cursor) else Color("#111728"))
		UpgradeArt.plate(self, frame, fill, edge, 14.0, current)
		var text_ink := PAPER if current else MUTED
		var label_width := _font.get_string_size(TABS[tab], HORIZONTAL_ALIGNMENT_LEFT, -1, 30).x
		var group_x := frame.get_center().x - (label_width + 48.0) * 0.5
		var icon_center := Vector2(group_x + 17.0, frame.get_center().y)
		UpgradeArt.tab_icon(self, icon_center, tab, current)
		draw_string(_font, Vector2(group_x + 48.0, frame.position.y + 41.0), TABS[tab], HORIZONTAL_ALIGNMENT_LEFT, -1, 30, text_ink)
	_draw_points(panel)

func _draw_points(panel: Rect2) -> void:
	var label := "업그레이드 포인트"
	var width := _font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 22).x + 123.0
	var box := Rect2(Vector2(panel.end.x - width - 24.0, 28.0), Vector2(width, 56.0))
	UpgradeArt.plate(self, box, Color("#17172e"), Color("#554280"), 13.0)
	UpgradeArt.points_crystal(self, box.position + Vector2(36.0, box.size.y * 0.5))
	draw_string(_font, box.position + Vector2(65.0, 36.0), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, PAPER)
	draw_string(_font, Vector2(box.end.x - 79.0, box.position.y + 38.0), str(UPGRADE_POINTS), HORIZONTAL_ALIGNMENT_RIGHT, 55.0, 29, Color("#f5eaff"))

func _draw_sidebar(panel: Rect2, cursor: Vector2, focused: Dictionary) -> void:
	var width := _sidebar_width(panel)
	var bottom := _detail_rect(panel).position.y
	draw_rect(Rect2(0.0, HEADER_HEIGHT, width, bottom - HEADER_HEIGHT), Color("#090e1cde"))
	draw_line(Vector2(width, HEADER_HEIGHT), Vector2(width, bottom - 8.0), Color("#4b386a"), 1.2, true)
	for id in ROOTS:
		var node: Dictionary = NODES[id]
		if not _is_active_tab(node):
			continue
		var slot: int = node.slot
		var frame := _sidebar_rect(panel, slot)
		var current: bool = focused.slot == slot
		var ink: Color = BattleSkillBar.COLORS[slot]
		var edge := ink if current else (Color("#8580ad") if frame.has_point(cursor) else Color("#3e4165"))
		UpgradeArt.plate(self, frame, Color("#272044") if current else Color("#12192c"), edge, 14.0, current)
		if current:
			UpgradeArt.corners(self, frame, Color(ink, 0.48), 12.0)
		UpgradeArt.ability_icon(self, Rect2(frame.position + Vector2(14.0, 9.0), Vector2(63, 63)), slot, ink)
		draw_string(_font, frame.position + Vector2(82.0, 49.0), BattleSkillBar.KEY_LABELS[slot], HORIZONTAL_ALIGNMENT_LEFT, -1, 17, MUTED)
		var label_x := 127.0 if slot == BattleSkillBar.WALL else 103.0
		draw_string(_font, frame.position + Vector2(label_x, 50.0), node.name, HORIZONTAL_ALIGNMENT_LEFT, frame.size.x - label_x - 8.0, 22, PAPER)

func _draw_tree_title(tree: Rect2, focused: Dictionary) -> void:
	var slot: int = focused.slot
	var root: Dictionary = NODES[ROOTS[slot]]
	var ink: Color = BattleSkillBar.COLORS[slot]
	var icon := Rect2(tree.position + Vector2(37.0, 31.0), Vector2(83.0, 83.0))
	UpgradeArt.ability_icon(self, icon, slot, ink)
	var title := icon.position + Vector2(105.0, 34.0)
	draw_string_outline(_font, title, root.name, HORIZONTAL_ALIGNMENT_LEFT, -1, 39, 4, Color("#080b16"))
	draw_string(_font, title, root.name, HORIZONTAL_ALIGNMENT_LEFT, -1, 39, PAPER)
	if root.has("hint"):
		draw_string(_font, title + Vector2(0.0, 38.0), root.hint, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, MUTED)

func _draw_node(node: Dictionary, frame: Rect2, pinned: bool, hover: float) -> void:
	var slot: int = node.slot
	var ink: Color = BattleSkillBar.COLORS[slot]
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
		elif _is_independent(node):
			UpgradeArt.tracking_icon(self, visual.get_center(), visual.size.x * 0.31)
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
	UpgradeArt.ability_icon(self, visual.grow(-11.0), slot, ink)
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
	var slot: int = node.slot
	var rank := _arcane_rank_for(node)
	var ink: Color = BattleSkillBar.COLORS[slot]
	var final_rank := rank == ArcaneVolley.CONSTELLATION
	var accent := GOLD if final_rank else ink
	UpgradeArt.plate(self, box, Color("#151c34"), Color("#79669b"), 15.0)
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
	else:
		UpgradeArt.preview(self, preview, slot, ink)
	var info_x := preview.end.x + 32.0
	var stats := _comparison_rect(box, rank)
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
	if rank > 0:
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
	var slot: int = node.slot
	var rank := _arcane_rank_for(node)
	UpgradeArt.plate(self, box, Color("#181f35"), Color("#4e4974"), 10.0)
	if node.get("independent") == &"ricochet":
		var cadence := "연쇄  1회"
		if arcane_beam_rank > 0:
			cadence += "  ·  후속 빔 %d틱" % ArcaneBeam.TICK_COUNTS[arcane_beam_rank]
		draw_string(_font, box.position + Vector2(20.0, 55.0), cadence, HORIZONTAL_ALIGNMENT_LEFT, -1, 24, PAPER)
		draw_string(_font, box.position + Vector2(20.0, 98.0), "피격 적 주변 %dpx · 무작위" % BattleWeapons.VOLLEY_REACH, HORIZONTAL_ALIGNMENT_LEFT, -1, 24, GOLD)
		draw_string(_font, box.position + Vector2(20.0, 143.0), "총 추가 피해  ·  발동한 1발 또는 1틱의 %d%%" % roundi(BattleWeapons.CHAIN_DAMAGE_FACTOR * 100.0), HORIZONTAL_ALIGNMENT_LEFT, -1, 20, MUTED)
	elif _is_independent(node):
		draw_string(_font, box.position + Vector2(20.0, 56.0), "표적 탐색 범위", HORIZONTAL_ALIGNMENT_LEFT, -1, 22, PAPER)
		draw_string(_font, box.position + Vector2(20.0, 99.0), "현재 전장 전체", HORIZONTAL_ALIGNMENT_LEFT, -1, 29, GOLD)
		draw_string(_font, box.position + Vector2(20.0, 143.0), "빔 사거리 %dpx" % BattleWeapons.VOLLEY_REACH, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, MUTED)
	elif _is_beam(node):
		_draw_beam_comparison(box, rank, arcane_beam_rank)
	elif slot == BattleWeapons.Weapon.VOLLEY:
		_draw_arcane_rate(box, rank, arcane_rank)
	else:
		draw_string(_font, box.position + Vector2(19.0, 32.0), "기본 정보", HORIZONTAL_ALIGNMENT_LEFT, -1, 19, MUTED)
		var data := _detail_values(slot)
		for i in data.size():
			var row: Array = data[i]
			var y := box.position.y + 68.0 + i * 37.0
			draw_string(_font, Vector2(box.position.x + 19.0, y), row[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 21, PAPER)
			draw_string(_font, Vector2(box.position.x + 146.0, y), row[1], HORIZONTAL_ALIGNMENT_RIGHT, box.size.x - 168.0, 24, ink)
			if i == 0 and data.size() > 1:
				draw_line(Vector2(box.position.x + 16.0, y + 12.0), Vector2(box.end.x - 16.0, y + 12.0), Color("#302e49"), 1.0)

func _draw_unlock_action(box: Rect2, node: Dictionary) -> void:
	var steps := _unlock_steps(node)
	if steps > 0:
		var hovered := box.has_point(get_local_mouse_position())
		var fill := Color("#61449b") if hovered else Color("#4c337a")
		UpgradeArt.plate(self, box, fill, Color("#b498ff"), 10.0, true)
		var label := "해금하기" if steps == 1 else "%d단계 일괄 해금" % steps
		draw_string(_font, box.position + Vector2(0.0, 42.0), label, HORIZONTAL_ALIGNMENT_CENTER, box.size.x, 27, PAPER)
		draw_string(_font, Vector2(box.position.x, box.end.y + 25.0), "무료", HORIZONTAL_ALIGNMENT_CENTER, box.size.x, 18, MUTED)
		return
	var cancel_steps := _applied_rank(node) - _arcane_rank_for(node) + 1
	var hint := "노드 우클릭으로 취소" if cancel_steps == 1 else "노드 우클릭 · %d단계 취소" % cancel_steps
	draw_string(_font, box.position + Vector2(0.0, 42.0), "적용됨", HORIZONTAL_ALIGNMENT_CENTER, box.size.x, 24, PAPER)
	draw_string(_font, Vector2(box.position.x, box.end.y + 25.0), hint, HORIZONTAL_ALIGNMENT_CENTER, box.size.x, 18, MUTED)

func _draw_beam_comparison(box: Rect2, rank: int, current_rank: int) -> void:
	var current_damage := int(ArcaneBeam.DAMAGE_PER_TICK[current_rank]) if current_rank > 0 else BattleWeapons.VOLLEY_BOLT_DAMAGE
	var current_ticks: int = ArcaneBeam.TICK_COUNTS[current_rank] if current_rank > 0 else 1
	var data := [
		["틱당 피해", str(current_damage), str(int(ArcaneBeam.DAMAGE_PER_TICK[rank]))],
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

func _detail_values(slot: int) -> Array:
	match slot:
		BattleWeapons.Weapon.LASER: return [["기본 사거리", "%dpx" % BattleWeapons.LASER_REACH], ["마나", "%d / 발" % BattleWeapons.COSTS[slot]]]
		BattleWeapons.Weapon.FLAME: return [["기본 사거리", "%dpx" % BattleWeapons.FLAME_REACH], ["마나", "%d / 발" % BattleWeapons.COSTS[slot]]]
		BattleSkillBar.WALL: return [["방패 반경", "%dpx" % PlayerShield.RADIUS], ["유지 마나", "초당 %d" % PlayerShield.DRAIN_PER_SECOND]]
	return [["재사용 대기시간", "%.0f초" % BattleSpells.COOLDOWNS[slot - BattleSkillBar.WALL]]]

func _draw_footer(panel: Rect2) -> void:
	var y := panel.end.y - FOOTER_HEIGHT
	draw_rect(Rect2(0.0, y, panel.size.x, FOOTER_HEIGHT), Color("#090e1c"))
	draw_line(Vector2(0.0, y), Vector2(panel.end.x, y), Color("#4c3b6e"), 1.5, true)
	draw_string(_font, Vector2(25.0, y + 33.0), "좌클릭  선택 · 적용     우클릭  취소", HORIZONTAL_ALIGNMENT_LEFT, -1, 19, MUTED)
	draw_string(_font, Vector2(panel.end.x - 259.0, y + 33.0), "TAB / ESC   전장으로 돌아가기", HORIZONTAL_ALIGNMENT_RIGHT, 232.0, 17, PAPER)

func _draw_tooltip(node: Dictionary, panel: Rect2) -> void:
	var hint: String = node.get("hint", "")
	if _is_beam(node):
		var rank := _arcane_rank_for(node)
		hint = "틱당 %d 피해 · 최대 %d회" % [ArcaneBeam.DAMAGE_PER_TICK[rank], ArcaneBeam.TICK_COUNTS[rank]]
	elif _has_arcane_preview(node) and not _is_independent(node):
		var rank := _arcane_rank_for(node)
		hint = _arcane_rate_text(rank) + "회/초"
		if rank > arcane_rank:
			hint = "%s → %s" % [_arcane_rate_text(arcane_rank), hint]
	var width := maxf(240.0, _font.get_string_size(hint, HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x + 44.0)
	var frame := _node_rect(node, panel)
	var tree := _tree_rect(panel)
	var origin := Vector2(frame.position.x - width - 24.0, minf(frame.position.y + 4.0, tree.end.y - 94.0))
	var box := Rect2(origin, Vector2(width, 82.0))
	UpgradeArt.plate(self, box, Color("#161e34"), Color(BattleSkillBar.COLORS[node.slot], 0.87), 9.0, true)
	draw_string(_font, box.position + Vector2(18, 33), node.name, HORIZONTAL_ALIGNMENT_LEFT, -1, 23, PAPER)
	draw_string(_font, box.position + Vector2(18, 61), hint, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color("#dae6f5"))

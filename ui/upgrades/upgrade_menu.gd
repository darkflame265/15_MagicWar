class_name UpgradeMenu
extends Control

signal close_requested
signal arcane_rank_changed(rank: int)
signal arcane_beam_rank_changed(rank: int)
signal arcane_projectile_changed(type: int, rank: int)
signal arcane_slow_changed(enabled: bool)
signal arcane_tracking_changed(enabled: bool)
signal arcane_ricochet_changed(enabled: bool)
signal responsive_flight_changed(enabled: bool)
signal lightning_field_changed(enabled: bool)
signal army_upgrade_requested(role: int)
signal army_count_requested(role: int, count: int)
signal dominion_upgrade_requested
signal artifact_chosen(id: int)

enum Tab { WEAPONS, SPELLS, PLAYER, ARMY, ARTIFACTS }

const TABS := ["무기", "스킬", "플레이어", "병력", "유물"]
const TAB_ORDER := [Tab.ARMY, Tab.WEAPONS, Tab.SPELLS, Tab.PLAYER, Tab.ARTIFACTS]
const ARMY_OVERVIEW := -1
const ARMY_PAGES := ["군단 편성"] + ArmyFormation.SHORT_NAMES
const ARMY_DESCRIPTIONS := [
	"맨손으로 적에게 달라붙는 근접 병사. 물러나는 적을 여러 방향에서 쫓는다.",
	"거대한 몸으로 적에게 달려들고, 큰 손을 휘둘러 전방의 적을 쓸어낸다.",
	"뒤에서 화살로 적을 압박한다. 가까이 접근한 적을 피해 이동하며 사격할 수 있다.",
	"원거리 마법으로 적을 공격하고, 아군에게 향하는 탄막을 감지하면 보호 방벽을 펼친다.",
	"적을 향해 방패를 들고, 정면 사격을 받아내며 뒤에 있는 아군을 지킨다.",
]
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
	&"resurrection": {"slot": BattleSkillBar.RESURRECTION_SLOT, "name": "사자 소생", "hint": "현재 맵 전체에서 전사한 아군 언데드를 되살린다.", "detail": "E를 누르면 맵 전체의 아군 무덤을 개수 제한 없이 최대 체력으로 소생시킨다. 소생 가능한 무덤이 없으면 재사용 대기시간이 소모되지 않는다."},
	&"blink": {"slot": 6, "name": "순간이동", "hint": "현재 맵에서 커서 위치로 순간이동한다.", "detail": "F를 누르면 플레이어가 즉시 이동한다. 커서 위치가 막혀 있으면 주변의 빈 공간에 착지한다. 재사용 대기시간 10초."},
	&"health": {"stat": &"health", "name": "체력", "hint": "플레이어가 버틸 수 있는 최대 체력.", "detail": "피격으로 체력이 줄어든다. 체력이 0이 되면 전투가 끝난다.", "stat_name": "최대 체력", "ink": Color("#ef849e")},
	&"mana": {"stat": &"mana", "name": "마나", "hint": "마법에 사용하는 최대 마나.", "detail": "무기 공격과 원형 방패에 마나를 쓴다. 소모한 마나는 전투 중에 회복된다.", "stat_name": "최대 마나", "ink": Color("#88c8ff")},
	&"utility": {"stat": &"utility", "name": "유틸", "hint": "플레이어의 기본 이동 속도.", "detail": "기본 이동 속도는 평상시에 이동할 때 적용되는 최대 속도다.", "stat_name": "기본 이동 속도", "ink": Color("#87dec1"), "unit": " px/s"},
	&"responsive_flight": {"stat": &"utility", "row": 1, "independent": &"responsive_flight", "name": "즉응 이동", "hint": "이동 입력에 맞춰 즉시 가속·정지·반전한다.", "detail": "이동 입력을 누르면 즉시 최고속도에 도달하고, 떼면 바로 멈춘다. 반대 방향 입력도 즉시 반영한다.", "ink": Color("#a5ecd9")},
	&"lightning_field": {"slot": BattleSkillBar.LIGHTNING_SLOT, "row": 1, "independent": &"lightning_field", "name": "뇌전 결계", "hint": "Q로 조준하고 떼면 원 안의 적을 마비시킨다.", "detail": "Q를 누른 채 지면을 조준하고 떼면 범위 안의 적을 동시에 마비시킨다. 피해 없이 준비 중인 공격을 끊는다."},
}

var active_tab: int = Tab.WEAPONS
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
var army_page := ARMY_OVERVIEW
var army_location := ""
var army_live_by_role := PackedInt32Array([0, 0, 0, 0, 0])
var army_capacity_by_role := PackedInt32Array(ArmyFormation.SIZES)
var army_profile: BattleUnlocks
var legion: LegionRoster
var souls: SoulEconomy
var artifacts: ArtifactInventory
var dominion_flash_at := -INF
var army_editable := false
var _army_hold_role := -1
var _army_hold_delta := 0
var _army_hold_at := 0.0
var _army_hold_rect := Rect2()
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
		_army_hold_role = -1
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
	if _army_hold_role >= 0:
		if active_tab != Tab.ARMY or army_page != ARMY_OVERVIEW or not army_editable or not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) or not _army_hold_rect.has_point(get_local_mouse_position()):
			_army_hold_role = -1
		elif _elapsed >= _army_hold_at:
			_request_army_delta(_army_hold_role, _army_hold_delta)
			_army_hold_at = _elapsed + 0.095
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
	if active_tab in [Tab.ARMY, Tab.ARTIFACTS] or not _has_arcane_preview(NODES[selected[active_tab]]):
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
	if active_tab in [Tab.ARMY, Tab.ARTIFACTS]:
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
	if event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode == KEY_ESCAPE or event.physical_keycode == KEY_TAB:
			get_viewport().set_input_as_handled()
			close_requested.emit()
			return
	if event is InputEventMouseButton and not event.pressed:
		_army_hold_role = -1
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
	if artifacts != null and not artifacts.pending.is_empty():
		for i in artifacts.pending.size():
			if _artifact_card(panel,i,artifacts.pending.size()).has_point(point):
				artifact_chosen.emit(artifacts.pending[i])
				return
		return
	if active_tab == Tab.ARTIFACTS:
		for tab in TABS.size():
			if _tab_rect(panel,tab).has_point(point):
				active_tab = tab
				return
		return
	for tab in TABS.size():
		if _tab_rect(panel, tab).has_point(point):
			active_tab = tab
			return
	if active_tab == Tab.ARMY:
		_select_army(point, panel)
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
	return _unlock_steps(node) > 0 or _can_equip(node)

func _can_equip(node: Dictionary) -> bool:
	if node == NODES[&"arcane_volley"]:
		return arcane_projectile != ArcaneVolley.Projectile.BOLT
	var type := _projectile_for(node)
	return type != ArcaneVolley.Projectile.BOLT and type != arcane_projectile and _arcane_rank_for(node) == _applied_rank(node)

func _apply_node(node: Dictionary) -> void:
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

func _panel_rect() -> Rect2:
	return get_viewport_rect()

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
	if active_tab in [Tab.ARMY, Tab.ARTIFACTS]:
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
	return active_tab not in [Tab.ARMY, Tab.ARTIFACTS] and _root_id(node) == _root_id(NODES[selected[active_tab]])

func _draw() -> void:
	var panel := _panel_rect()
	if active_tab == Tab.ARTIFACTS:
		_draw_artifacts(panel)
		_draw_header(panel,get_local_mouse_position())
		_draw_footer(panel)
		return
	var cursor := get_local_mouse_position()
	if active_tab == Tab.ARMY:
		var roster := _army_roster_rect(panel)
		var preview := Rect2(Vector2(_sidebar_width(panel) + 23.0, roster.position.y),
			Vector2(roster.position.x - _sidebar_width(panel) - 45.0, roster.size.y))
		var tree := preview
		if army_page != ARMY_OVERVIEW:
			preview.size.x *= 0.48
			tree.position.x = preview.end.x + 14.0
			tree.size.x = roster.position.x - tree.position.x - 14.0
			_draw_army_tree(panel, tree, army_page)
		_draw_army_formation(preview)
		_draw_army_roster(roster)
		_draw_army_sidebar(panel, cursor)
		_draw_header(panel, cursor)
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
	var bottom := panel.end.y - FOOTER_HEIGHT - 32.0 if army_page == ARMY_OVERVIEW else _detail_rect(panel).position.y - 26.0
	var width := clampf(panel.size.x * 0.285, 420.0, 600.0) if army_page == ARMY_OVERVIEW else clampf(panel.size.x * 0.23, 330.0, 460.0)
	return Rect2(Vector2(panel.end.x - width - 26.0, top), Vector2(width, bottom - top))

func _can_upgrade_army_role(role: int) -> bool:
	return army_profile != null and army_profile.army_points(role) > 0

func _army_rank(role: int) -> int:
	return army_profile.army_ranks[role] if army_profile != null else 0

func _select_army(point: Vector2, panel: Rect2) -> void:
	_army_hold_role = -1
	if army_page == ARMY_OVERVIEW:
		var roster := _army_roster_rect(panel)
		if legion != null and _dominion_button_rect(roster).has_point(point):
			if army_editable and legion.can_upgrade(souls):
				dominion_upgrade_requested.emit()
			return
		for role in ArmyFormation.SIZES.size():
			var row := _army_card_rect(roster, role)
			if not row.has_point(point):
				continue
			for action: int in [0,1,3,4]:
				var button := _army_control_rect(row, action)
				if not button.has_point(point):
					continue
				if not _army_action_enabled(role, action):
					return
				match action:
					0: army_count_requested.emit(role, 0)
					4: army_count_requested.emit(role, legion.maximum(role))
					1, 3:
						var delta := (-1 if action == 1 else 1) * (5 if Input.is_physical_key_pressed(KEY_SHIFT) else 1)
						_request_army_delta(role, delta)
						_army_hold_role = role
						_army_hold_delta = delta
						_army_hold_at = _elapsed + 0.35
						_army_hold_rect = button
				return
			if point.y < _army_control_rect(row, 0).position.y:
				army_page = role
			return
	for row in ARMY_PAGES.size():
		if _sidebar_rect(panel, row).has_point(point):
			army_page = row - 1
			return
	if army_page != ARMY_OVERVIEW and _can_upgrade_army_role(army_page) and _action_rect(_detail_rect(panel)).has_point(point):
		army_upgrade_requested.emit(army_page)

func _draw_army_formation(box: Rect2) -> void:
	UpgradeArt.plate(self, box, Color("#151b30"), Color("#645187"), 16.0, true)
	draw_string(_font, box.position + Vector2(24, 46), "출전 진형", HORIZONTAL_ALIGNMENT_LEFT, -1, 29, PAPER)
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
			count += army_capacity_by_role[role]
		if count == 0:
			continue
		var columns := mini(count, maxi(1, floori((area.size.x - 40.0) / 58.0)))
		var rows := ceili(float(count) / float(columns))
		var spacing := minf(58.0, minf((area.size.x - 36.0) / columns, (area.size.y - 30.0) / rows))
		var index := 0
		for role: int in bands[band]:
			for i in army_capacity_by_role[role]:
				var row := floori(float(index) / columns)
				var row_count := mini(columns, count - row * columns)
				var point := area.get_center() + Vector2((index % columns - (row_count - 1)*0.5)*spacing, (row-(rows-1)*0.5)*spacing + 9.0)
				var radius := spacing * (0.49 if role == ArmyFormation.GIANT else 0.40)
				var ink := Color.WHITE if army_page == ARMY_OVERVIEW or army_page == role else Color("#8b86a3")
				TroopPose.draw_team_ring(self, point + Vector2(0,radius*0.44), radius*0.82, true)
				_draw_army_portrait(Rect2(point-Vector2.ONE*radius,Vector2.ONE*radius*2.0),role,ink)
				index += 1
	var total := 0
	for count in army_capacity_by_role:
		total += count
	_draw_army_center("출전 %d기 · 자동 진형" % total, Vector2(box.get_center().x,box.end.y-18.0), 20, MUTED)

func _army_card_rect(box: Rect2, role: int) -> Rect2:
	var top := 222.0 if legion != null else 168.0
	var height := minf(132.0, (box.size.y - top - 22.0) / ArmyFormation.SIZES.size())
	return Rect2(box.position + Vector2(16.0, top + height*role), Vector2(box.size.x-32.0,height-7.0))

func _dominion_button_rect(box: Rect2) -> Rect2:
	return Rect2(box.position+Vector2(16,166),Vector2(box.size.x-32,46))

func _draw_dominion_button(box: Rect2) -> void:
	var frame := _dominion_button_rect(box)
	var enabled := army_editable and legion.can_upgrade(souls)
	var hover := frame.has_point(get_local_mouse_position())
	var flash := 1.0-clampf((_elapsed-dominion_flash_at)/0.45,0.0,1.0)
	var edge := Color("#b79be7") if enabled else STROKE
	UpgradeArt.plate(self,frame,Color("#42315e") if enabled and hover else Color("#29243e"),edge.lerp(Color("#e7caff"),flash),8.0,flash>0.0)
	var label := "지배력 강화 +3 (%d/5)" % legion.upgrade_rank
	var cost := "%d 영혼" % legion.next_cost()
	if legion.next_cost() == 0:
		label = "지배력 최대 강화"
		cost = "완료"
	elif not army_editable:
		cost = "편성 가능 시 강화"
	elif souls == null or souls.balance < legion.next_cost():
		cost = "%d 영혼 필요" % legion.next_cost()
	draw_string(_font,frame.position+Vector2(13,29),label,HORIZONTAL_ALIGNMENT_LEFT,-1,20,PAPER if enabled else MUTED)
	draw_string(_font,frame.position+Vector2(0,29),cost,HORIZONTAL_ALIGNMENT_RIGHT,frame.size.x-13,19,GOLD if enabled else MUTED)


func _army_control_rect(row: Rect2, action: int) -> Rect2:
	var gap := 5.0
	var width := (row.size.x - 24.0 - gap*4.0) / 5.0
	var height := minf(40.0, row.size.y*0.38)
	return Rect2(row.position + Vector2(12.0+action*(width+gap),row.size.y-height-7.0), Vector2(width,height))

func _army_action_enabled(role: int, action: int) -> bool:
	if legion == null or not army_editable:
		return false
	return legion.assigned[role] > 0 if action < 2 else legion.assigned[role] < legion.maximum(role)

func _request_army_delta(role: int, delta: int) -> void:
	if legion != null and army_editable:
		army_count_requested.emit(role, legion.assigned[role]+delta)

func _draw_army_roster(box: Rect2) -> void:
	UpgradeArt.plate(self, box, Color("#151b30"), Color("#645187"), 16.0, true)
	draw_string(_font, box.position + Vector2(24, 42), "군단 편성" if army_page == ARMY_OVERVIEW else "병력 현황", HORIZONTAL_ALIGNMENT_LEFT, -1, 29, PAPER)
	draw_string(_font, box.position + Vector2(24, 70), army_location, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, MUTED)
	var total := 0
	for count in army_capacity_by_role:
		total += count
	if legion != null:
		var used := legion.used()
		draw_string(_font, box.position + Vector2(24,105), "지배력  %d / %d" % [used,legion.capacity], HORIZONTAL_ALIGNMENT_LEFT,-1,28,GOLD)
		var bar := Rect2(box.position+Vector2(24,116),Vector2(box.size.x-48,9))
		draw_rect(bar,Color("#302b43"))
		draw_rect(Rect2(bar.position,Vector2(bar.size.x*float(used)/maxi(1,legion.capacity),bar.size.y)),Color("#a78ada"))
		var status := "잔여 %d · 출전 %d기" % [legion.capacity-used,total]
		draw_string(_font,box.position+Vector2(24,149),status,HORIZONTAL_ALIGNMENT_LEFT,-1,19,MUTED)
	else:
		draw_string(_font,box.position+Vector2(24,120),"출전 %d기" % total,HORIZONTAL_ALIGNMENT_LEFT,-1,25,GOLD)
	if army_page != ARMY_OVERVIEW:
		var height := minf(88.0,(box.size.y-174.0)/ArmyFormation.SIZES.size())
		for role in ArmyFormation.SIZES.size():
			var row := Rect2(box.position+Vector2(16,166+height*role),Vector2(box.size.x-32,height-6))
			UpgradeArt.plate(self,row,Color("#292347") if army_page==role else Color("#202640"),STROKE,9.0)
			var icon_size := minf(46.0,row.size.y-6)
			_draw_army_portrait(Rect2(row.position+Vector2(7,3),Vector2.ONE*icon_size),role)
			draw_string(_font,row.position+Vector2(icon_size+13,row.size.y*0.5+6),ArmyFormation.SHORT_NAMES[role],HORIZONTAL_ALIGNMENT_LEFT,-1,20,PAPER)
			draw_string(_font,row.position+Vector2(0,row.size.y*0.5+6),"%d / %d" % [army_live_by_role[role],army_capacity_by_role[role]],HORIZONTAL_ALIGNMENT_RIGHT,row.size.x-12,20,GOLD)
		return
	if legion != null:
		_draw_dominion_button(box)
	var cursor := get_local_mouse_position()
	for role in ArmyFormation.SIZES.size():
		var row := _army_card_rect(box,role)
		UpgradeArt.plate(self,row,Color("#202640"),Color("#8b75b6") if row.has_point(cursor) else STROKE,9.0)
		var controls_y := _army_control_rect(row,0).position.y
		var icon_size := minf(46.0,controls_y-row.position.y-5.0)
		_draw_army_portrait(Rect2(row.position+Vector2(8,3),Vector2.ONE*icon_size),role)
		var name_x := row.position.x+icon_size+13.0
		var cost: int = LegionRoster.COSTS[role]
		var owned: int = legion.owned[role] if legion != null else army_live_by_role[role]
		draw_string(_font,Vector2(name_x,row.position.y+22),ArmyFormation.ROLE_NAMES[role],HORIZONTAL_ALIGNMENT_LEFT,-1,21,PAPER if owned>0 else MUTED)
		draw_string(_font,Vector2(name_x,row.position.y+43),"보유 %d · 생존 %d · 지배력 %d/기" % [owned,army_live_by_role[role],cost],HORIZONTAL_ALIGNMENT_LEFT,-1,17,MUTED)
		var titles: Array[String] = ["MIN","−",str(army_capacity_by_role[role]),"+","MAX"]
		for action in 5:
			var button := _army_control_rect(row,action)
			if action == 2:
				UpgradeArt.plate(self,button,Color("#382c53"),Color("#9278c3"),5.0)
				_draw_army_center(titles[action],button.get_center()+Vector2(0,8),25,GOLD)
			else:
				_draw_army_button(button,titles[action],_army_action_enabled(role,action))
	var hint := "변경 즉시 미리보기 · 닫으면 출전 반영" if army_editable else "전투 준비 또는 소생 완료 후 편성 가능"
	if army_editable and legion != null:
		for role in ArmyFormation.SIZES.size():
			var row := _army_card_rect(box,role)
			if (_army_control_rect(row,3).has_point(cursor) or _army_control_rect(row,4).has_point(cursor)) and not _army_action_enabled(role,3):
				hint = "보유 병력 한도 도달" if legion.assigned[role] >= legion.owned[role] else "지배력 부족 · %d 필요" % int(LegionRoster.COSTS[role])
	_draw_army_center(hint,Vector2(box.get_center().x,box.end.y-12),17,Color("#a8d9bd") if army_editable else MUTED)

func _draw_army_center(label: String, origin: Vector2, size: int, ink: Color) -> void:
	draw_string(_font, origin - Vector2(220.0, 0), label, HORIZONTAL_ALIGNMENT_CENTER, 440.0, size, ink)

func _draw_army_button(box: Rect2, title: String, enabled: bool) -> void:
	var hover := enabled and box.has_point(get_local_mouse_position())
	UpgradeArt.plate(self, box, Color("#4c3970") if hover else Color("#252942"), Color("#a189ce") if enabled else STROKE, 6.0)
	_draw_army_center(title, box.get_center() + Vector2(0, 7.0), 20, PAPER if enabled else MUTED)

func _draw_army_sidebar(panel: Rect2, cursor: Vector2) -> void:
	var bottom := panel.end.y - FOOTER_HEIGHT if army_page == ARMY_OVERVIEW else _detail_rect(panel).position.y
	_draw_sidebar_backdrop(panel, bottom)
	for row in ARMY_PAGES.size():
		var role := row - 1
		var frame := _sidebar_rect(panel, row)
		var current := army_page == role
		var edge := Color("#b8a1f5") if current else (Color("#8580ad") if frame.has_point(cursor) else Color("#3e4165"))
		UpgradeArt.plate(self, frame, Color("#272044") if current else Color("#12192c"), edge, 14.0, current)
		var icon := Rect2(frame.position + Vector2(14.0, 9.0), Vector2.ONE * 63.0)
		if role == ARMY_OVERVIEW:
			UpgradeArt.tab_icon(self, icon.get_center(), Tab.ARMY, current)
		else:
			_draw_army_portrait(icon, role)
		draw_string(_font, frame.position + Vector2(87.0, 50.0), ARMY_PAGES[row], HORIZONTAL_ALIGNMENT_LEFT, -1, 24, PAPER)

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

func _draw_army_tree(panel: Rect2, tree: Rect2, role: int) -> void:
	var center := Vector2(tree.get_center().x, tree.position.y + tree.size.y * 0.53)
	var radius := minf(tree.size.x * 0.36, tree.size.y * 0.55)
	UpgradeArt.halo(self, center, radius, Color("#7446d62b"))
	UpgradeArt.sigil(self, center, radius, Color("#7954d22b"))
	var root := Rect2(Vector2(center.x - 62.0, tree.position.y + tree.size.y * 0.12), Vector2.ONE * 124.0)
	var edge := Color("#a99ded")
	UpgradeArt.plate(self, root, Color("#282b49"), edge, 13.0, true)
	UpgradeArt.corners(self, root, Color(edge, 0.75), 14.0)
	_draw_army_portrait(root.grow(-8.0), role)
	_draw_army_center(ArmyFormation.ROLE_NAMES[role], Vector2(center.x, root.end.y + 39.0), 30, PAPER)
	var rank := _army_rank(role)
	var levels_y := tree.position.y + tree.size.y * 0.73
	var branch_y := lerpf(root.end.y + 54.0, levels_y, 0.52)
	var step := minf(142.0, tree.size.x * 0.27)
	var first_x := center.x - step
	draw_polyline(PackedVector2Array([
		Vector2(center.x, root.end.y + 54.0), Vector2(center.x, branch_y),
		Vector2(first_x, branch_y), Vector2(first_x, levels_y),
	]), GOLD if rank > 0 else STROKE, 2.0, true)
	for level in range(1, BattleUnlocks.ARMY_MAX_RANK):
		var x := first_x + (level - 1) * step
		draw_line(Vector2(x, levels_y), Vector2(x + step, levels_y), GOLD if rank > level else STROKE, 2.0, true)
	for level in range(1, BattleUnlocks.ARMY_MAX_RANK + 1):
		var position := Vector2(center.x + (level - 2) * step, levels_y)
		var applied := level <= rank
		var ready := level == rank + 1 and _can_upgrade_army_role(role)
		UpgradeArt.plate(self, Rect2(position - Vector2(step * 0.38, 25), Vector2(step * 0.76, 50)), Color("#343054") if applied or ready else Color("#171c30"), GOLD if applied else (Color("#a99ded") if ready else STROKE), 8.0, ready)
		_draw_army_center("Lv.%d" % level, position + Vector2(0, 8), 22, GOLD if applied else (PAPER if ready else MUTED))
	var hint := "%s 후 맵 클리어 시 숙련도 +%d" % [
		["근접 적중", "휩쓸기 적중", "화살 적중", "주문 적중 또는 방벽 방어", "방패 방어"][role], BattleUnlocks.ARMY_CLEAR_XP]
	_draw_army_center(hint, Vector2(center.x, levels_y + 68.0), 21, MUTED)
	_draw_army_detail(_detail_rect(panel), role)

func _army_stats(role: int, rank := -1) -> Array:
	var battle_role: BattalionBattle.Role = ArmyFormation.BATTLE_ROLES[role]
	if rank < 0:
		rank = _army_rank(role)
	var bonus := rank * float(ArmyFormation.UPGRADE_STEP[role])
	var rows := [["최대 체력", CombatHealthView.format_amount(BattalionBattle.role_health(battle_role, rank))]]
	match battle_role:
		BattalionBattle.Role.SKELETON:
			rows.append(["근접 피해", CombatHealthView.format_amount(SkeletonInfantry.POWER + bonus)])
		BattalionBattle.Role.SHIELD:
			rows.append(["공격력", "0"])
			rows.append(["정면 피해 감소", "%d%%" % roundi(BattalionBattle.SHIELD_REDUCTION * 100.0)])
		BattalionBattle.Role.GIANT_SKELETON:
			rows.append(["휩쓸기 피해", CombatHealthView.format_amount(GiantSkeleton.SWEEP_DAMAGE)])
		BattalionBattle.Role.RANGED:
			rows.append(["화살 피해", CombatHealthView.format_amount(SoldierFire.base_power(false) + bonus)])
		BattalionBattle.Role.MAGE:
			rows.append(["주문 피해", CombatHealthView.format_amount(SoldierFire.base_power(true) + bonus)])
			rows.append(["보호 방벽 내구도", CombatHealthView.format_amount(BarrierSystem.CURVED_WARD_HP)])
	return rows

func _draw_army_detail(box: Rect2, role: int) -> void:
	UpgradeArt.plate(self, box, Color("#151c34"), Color("#79669b"), 15.0)
	UpgradeArt.corners(self, box, Color("#9f83cd88"), 19.0)
	var preview := Rect2(box.position + Vector2(24.0, 19.0), Vector2(180.0, box.size.y - 38.0))
	UpgradeArt.preview_backdrop(self, preview, Color("#a995e6"))
	_draw_army_portrait(preview.grow(-12.0), role)
	var info_x := preview.end.x + 28.0
	var rank := _army_rank(role)
	var show_upgrade := rank < BattleUnlocks.ARMY_MAX_RANK
	var stats := _comparison_rect(box, int(show_upgrade))
	draw_string(_font, Vector2(info_x, box.position.y + 54.0), ArmyFormation.ROLE_NAMES[role], HORIZONTAL_ALIGNMENT_LEFT, -1, 34, PAPER)
	var description := TextParagraph.new()
	description.width = maxf(1.0, stats.position.x - info_x - 26.0)
	description.add_string(ARMY_DESCRIPTIONS[role], _font, 23)
	description.draw(get_canvas_item(), Vector2(info_x, box.position.y + 76.0), Color("#d9e5f5"))
	var status := "숙련도 %d / %d  ·  강화 Lv.%d / %d" % [
		army_profile.army_xp[role] if army_profile != null else 0, BattleUnlocks.ARMY_MAX_RANK * BattleUnlocks.ARMY_XP_PER_POINT, rank, BattleUnlocks.ARMY_MAX_RANK]
	draw_string(_font, Vector2(info_x, box.end.y - 30.0), status, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, GOLD)
	UpgradeArt.plate(self, stats, Color("#181f35"), Color("#4e4974"), 10.0)
	var rows := _army_stats(role)
	var next := _army_stats(role, rank + 1) if show_upgrade else rows
	for row in rows.size():
		var offset := Vector2(18.0, 38.0 + row * 39.0)
		draw_string(_font, stats.position + offset, rows[row][0], HORIZONTAL_ALIGNMENT_LEFT, -1, 21, PAPER)
		var value: String = rows[row][1]
		if value != next[row][1]:
			value += " → %s" % next[row][1]
		draw_string(_font, stats.position + offset, value, HORIZONTAL_ALIGNMENT_RIGHT, stats.size.x - 36.0, 24, GOLD)
	if show_upgrade:
		_draw_army_button(_action_rect(box), "Lv.%d 강화  ·  1 포인트" % (rank + 1), _can_upgrade_army_role(role))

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
		if tab == Tab.ARTIFACTS:
			UpgradeArt.points_crystal(self,icon_center)
		else:
			UpgradeArt.tab_icon(self, icon_center, tab, current)
		draw_string(_font, Vector2(group_x + 48.0, frame.position.y + 41.0), TABS[tab], HORIZONTAL_ALIGNMENT_LEFT, -1, 30, text_ink)
	_draw_points(panel)

func _draw_points(panel: Rect2) -> void:
	var overview := active_tab == Tab.ARTIFACTS or (active_tab == Tab.ARMY and army_page == ARMY_OVERVIEW)
	if overview and souls == null:
		return
	var label := "업그레이드 포인트"
	var amount := UPGRADE_POINTS
	if active_tab == Tab.ARMY and not overview:
		label = "병과 강화 포인트"
		amount = army_profile.army_points(army_page) if army_profile != null else 0
	var last_tab := _tab_rect(panel, Tab.ARTIFACTS)
	var available: float = panel.end.x-last_tab.end.x-38.0
	var width := minf(300.0,available)
	if width < 100.0:
		return
	var box := Rect2(Vector2(panel.end.x-width-24.0,20.0),Vector2(width,64.0))
	UpgradeArt.plate(self,box,Color("#17172e"),Color("#554280"),10.0)
	if souls != null:
		UpgradeArt.points_crystal(self,box.position+Vector2(24.0,32.0))
		var y := 41.0 if overview else 27.0
		draw_string(_font,box.position+Vector2(45,y),"영혼",HORIZONTAL_ALIGNMENT_LEFT,-1,23,Color("#c5a7f4"))
		draw_string(_font,box.position+Vector2(0,y),str(souls.balance),HORIZONTAL_ALIGNMENT_RIGHT,box.size.x-13,26,Color("#e3ceff"))
		if overview:
			return
		draw_string(_font,box.position+Vector2(45,50),"병과 포인트" if active_tab==Tab.ARMY else "강화 포인트",HORIZONTAL_ALIGNMENT_LEFT,-1,15,MUTED)
		draw_string(_font,box.position+Vector2(0,50),str(amount),HORIZONTAL_ALIGNMENT_RIGHT,box.size.x-13,17,PAPER)
	else:
		draw_string(_font,box.position+Vector2(12,40),label,HORIZONTAL_ALIGNMENT_LEFT,-1,18,PAPER)
		draw_string(_font,box.position+Vector2(0,40),str(amount),HORIZONTAL_ALIGNMENT_RIGHT,box.size.x-12,23,GOLD)

func _draw_sidebar_backdrop(panel: Rect2, bottom: float) -> void:
	var width := _sidebar_width(panel)
	draw_rect(Rect2(0.0, HEADER_HEIGHT, width, bottom - HEADER_HEIGHT), Color("#090e1cde"))
	draw_line(Vector2(width, HEADER_HEIGHT), Vector2(width, bottom - 8.0), Color("#4b386a"), 1.2, true)

func _draw_sidebar(panel: Rect2, cursor: Vector2, focused: Dictionary) -> void:
	_draw_sidebar_backdrop(panel, _detail_rect(panel).position.y)
	var roots: Array = ROOTS_BY_TAB[active_tab]
	for row in roots.size():
		var id: StringName = roots[row]
		var node: Dictionary = NODES[id]
		var frame := _sidebar_rect(panel, row)
		var current := _root_id(focused) == id
		var ink := _node_ink(node)
		var edge := ink if current else (Color("#8580ad") if frame.has_point(cursor) else Color("#3e4165"))
		UpgradeArt.plate(self, frame, Color("#272044") if current else Color("#12192c"), edge, 14.0, current)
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
		BattleSkillBar.RESURRECTION_SLOT: return [["효과 범위", "현재 맵 전체"], ["부활 개수", "제한 없음"], ["부활 체력", "100%"], ["재사용 대기시간", "%.0f초" % BattleSpells.COOLDOWNS[2]]]
	return [["재사용 대기시간", "%.0f초" % BattleSpells.COOLDOWNS[slot - BattleSkillBar.WALL]]]

func _draw_footer(panel: Rect2) -> void:
	var y := panel.end.y - FOOTER_HEIGHT
	draw_rect(Rect2(0.0, y, panel.size.x, FOOTER_HEIGHT), Color("#090e1c"))
	draw_line(Vector2(0.0, y), Vector2(panel.end.x, y), Color("#4c3b6e"), 1.5, true)
	if active_tab not in [Tab.ARMY, Tab.ARTIFACTS]:
		var player_root_only := active_tab == Tab.PLAYER and _root_id(NODES[selected[active_tab]]) != &"utility"
		var controls := "좌클릭  선택" if player_root_only else "좌클릭  선택 · 적용     우클릭  취소"
		draw_string(_font, Vector2(25.0, y + 33.0), controls, HORIZONTAL_ALIGNMENT_LEFT, -1, 19, MUTED)
		draw_string(_font, Vector2(panel.get_center().x - 100.0, y + 33.0), "런 XP  %d" % run_xp,
			HORIZONTAL_ALIGNMENT_CENTER, 200.0, 19, GOLD)
	if active_tab == Tab.ARMY and army_page == ARMY_OVERVIEW:
		draw_string(_font,Vector2(25,y+33),"Shift + 클릭  5기 조절   ·   길게 누르기  연속 조절",HORIZONTAL_ALIGNMENT_LEFT,-1,18,MUTED)
	var return_hint := "유물을 선택하세요" if artifacts != null and not artifacts.pending.is_empty() else "TAB / ESC   전장으로 돌아가기"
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
	var width := maxf(240.0, _font.get_string_size(hint, HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x + 44.0)
	var frame := _node_rect(node, panel)
	var tree := _tree_rect(panel)
	var origin := Vector2(frame.position.x - width - 24.0, minf(frame.position.y + 4.0, tree.end.y - 94.0))
	var box := Rect2(origin, Vector2(width, 82.0))
	UpgradeArt.plate(self, box, Color("#161e34"), Color(_node_ink(node), 0.87), 9.0, true)
	draw_string(_font, box.position + Vector2(18, 33), node.name, HORIZONTAL_ALIGNMENT_LEFT, -1, 23, PAPER)
	draw_string(_font, box.position + Vector2(18, 61), hint, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color("#dae6f5"))


func _artifact_card(panel: Rect2, index: int, count: int) -> Rect2:
	var width := minf(360.0,(panel.size.x-100.0)/maxi(1,count)-24.0)
	var height := minf(420.0,panel.size.y-260.0)
	return Rect2(Vector2(panel.get_center().x-(width*count+24.0*(count-1))*0.5+index*(width+24.0),220.0),Vector2(width,height))

func _draw_artifacts(panel: Rect2) -> void:
	var choosing := artifacts != null and not artifacts.pending.is_empty()
	_draw_army_center("정복자의 유산" if choosing else "보유 유물",Vector2(panel.get_center().x,155),36,GOLD)
	_draw_army_center("유물 하나를 선택하십시오" if choosing else "획득한 유물은 자동으로 적용됩니다",Vector2(panel.get_center().x,190),22,MUTED)
	var ids: Array[int] = []
	if artifacts != null:
		ids = artifacts.pending if choosing else artifacts.owned
	if ids.is_empty():
		_draw_army_center("아직 획득한 유물이 없습니다",panel.get_center(),26,MUTED)
	for i in ids.size():
		var id := ids[i]
		var frame := _artifact_card(panel,i,ids.size())
		var ink: Color = ArtifactInventory.COLORS[id]
		UpgradeArt.plate(self,frame,Color("#29223d") if choosing and frame.has_point(get_local_mouse_position()) else Color("#171b30"),ink,14.0)
		var center := frame.get_center().x
		var texture := ArtifactInventory.icon(id)
		if texture != null:
			draw_texture_rect(texture,Rect2(Vector2(center-82,frame.position.y+12),Vector2(164,164)),false)
		_draw_army_center(ArtifactInventory.NAMES[id],Vector2(center,frame.position.y+195),25,ink)
		var lines: PackedStringArray = ArtifactInventory.DETAILS[id].split(" ",false)
		var line := ""
		var y := frame.position.y+235.0
		for word in lines:
			var candidate := line+" "+word if not line.is_empty() else word
			if _font.get_string_size(candidate,HORIZONTAL_ALIGNMENT_LEFT,-1,19).x > frame.size.x-32:
				_draw_army_center(line,Vector2(center,y),19,PAPER)
				y += 27.0
				line = word
			else:
				line = candidate
		if not line.is_empty():
			_draw_army_center(line,Vector2(center,y),19,PAPER)
		_draw_army_center("클릭하여 획득" if choosing else "활성화",Vector2(center,frame.end.y-24),19,ink)

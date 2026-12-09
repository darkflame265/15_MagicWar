extends Control

signal chosen(id: int)
signal dismissed
var options: Array[int] = []
var items: ItemInventory
var replace_slot := -1
var _instant_loot := false
var _candidate := -1
var _error := ""
var _age := 0.0
var _selected := -1
var _selected_at := 0.0
var _font: Font

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_WHEN_PAUSED
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_font = ThemeDB.fallback_font
	hide()

func open(ids: Array[int], inventory: ItemInventory = null, instant_loot := false) -> void:
	items = inventory
	_instant_loot = instant_loot
	replace_slot = -1
	_candidate = -1
	_error = ""
	options = ids.duplicate()
	_age = 0.0
	_selected = -1
	show()
	queue_redraw()

func _process(delta: float) -> void:
	if not visible:
		return
	_age += delta
	if _selected >= 0 and _age-_selected_at >= 0.4:
		var id := _selected
		_selected = -1
		chosen.emit(id)
	queue_redraw()

func _select(index: int) -> void:
	if _age < 0.25 or _selected >= 0 or index < 0 or index >= options.size():
		return
	if items != null and items.owned.size() >= ItemInventory.CAPACITY:
		_candidate = options[index]
		_error = ""
		return
	_selected = options[index]
	_selected_at = _age

func reject(message: String) -> void:
	_selected = -1
	_candidate = -1
	replace_slot = -1
	_error = message

func _replace_rect(index: int) -> Rect2:
	var panel := _panel()
	var w := (panel.size.x-60.0)/3.0
	var h := panel.size.y*0.275
	return Rect2(panel.position+Vector2(30+(index%3)*w,panel.size.y*0.26+floori(index/3.0)*(h+12)),Vector2(w-10,h))

func _replace(index: int) -> void:
	if items == null or index < 0 or index >= items.owned.size():
		return
	replace_slot = index
	_selected = _candidate
	_selected_at = _age

func _input(event: InputEvent) -> void:
	if not visible:
		return
	if _candidate >= 0 and _selected < 0:
		if event is InputEventKey and event.pressed and not event.echo:
			if event.physical_keycode == KEY_ESCAPE:
				_candidate = -1
			elif event.physical_keycode >= KEY_1 and event.physical_keycode <= KEY_6:
				_replace(event.physical_keycode-KEY_1)
		elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			if _close_rect().has_point(get_local_mouse_position()):
				_candidate = -1
			else:
				for i in items.owned.size():
					if _replace_rect(i).has_point(get_local_mouse_position()):
						_replace(i)
						break
		get_viewport().set_input_as_handled()
		return
	if _selected < 0:
		if event is InputEventKey and event.pressed and not event.echo:
			match event.physical_keycode:
				KEY_ESCAPE: dismissed.emit()
				KEY_1: _select(0)
				KEY_2: _select(1)
				KEY_3: _select(2)
		elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			if _close_rect().has_point(get_local_mouse_position()):
				dismissed.emit()
			else:
				for i in options.size():
					if _card(i).has_point(get_local_mouse_position()):
						_select(i)
						break
	get_viewport().set_input_as_handled()

func _panel() -> Rect2:
	var extent := Vector2(minf(size.x*0.80,1500.0),minf(size.y*0.80,800.0))
	return Rect2((size-extent)*0.5,extent)

func _close_rect() -> Rect2:
	var panel := _panel()
	return Rect2(panel.end-Vector2(58,panel.size.y-14),Vector2(42,42))

func _card(index: int) -> Rect2:
	var panel := _panel()
	var count := maxi(1,options.size())
	var gap := panel.size.x*0.022
	var w := minf(420.0,(panel.size.x-gap*(count+1))/count)
	var h := panel.size.y*0.69
	var x := panel.get_center().x-(w*count+gap*(count-1))*0.5+index*(w+gap)
	return Rect2(Vector2(x,panel.position.y+panel.size.y*0.205),Vector2(w,h))

func _text(label: String, center: Vector2, font_size: int, ink: Color) -> void:
	var width := _font.get_string_size(label,HORIZONTAL_ALIGNMENT_LEFT,-1,font_size).x
	draw_string(_font,center-Vector2(width*0.5,0),label,HORIZONTAL_ALIGNMENT_LEFT,-1,font_size,ink)

func _description(label: String, box: Rect2, font_size: int) -> void:
	var line := ""
	var y := box.position.y
	for word in label.split(" ",false):
		var candidate := word if line.is_empty() else line+" "+word
		if not line.is_empty() and _font.get_string_size(candidate,HORIZONTAL_ALIGNMENT_LEFT,-1,font_size).x > box.size.x:
			_text(line,Vector2(box.get_center().x,y),font_size,Color("#e0d9ed"))
			line = word
			y += font_size*1.38
		else:
			line = candidate
	if not line.is_empty():
		_text(line,Vector2(box.get_center().x,y),font_size,Color("#e0d9ed"))

func _draw() -> void:
	if _font == null or options.is_empty():
		return
	var panel := _panel()
	var fade := smoothstep(0.0,0.25,_age)
	draw_rect(Rect2(Vector2.ZERO,size),Color(0.025,0.015,0.05,0.65*fade))
	draw_set_transform(-panel.get_center()*lerpf(0.96,1.0,fade)+panel.get_center(),0.0,Vector2.ONE*lerpf(0.96,1.0,fade))
	UpgradeArt.plate(self,panel,Color("#171321f5"),Color("#c4a46e"),22.0,true)
	var scale_factor := minf(1.0,minf(panel.size.y/740.0,panel.size.x/1250.0))
	var center := panel.get_center().x
	_text("◆   RARE LOOT   ◆" if _instant_loot else ("◆   STAGE CLEARED   ◆" if items != null else "◆   BOSS DEFEATED   ◆"),Vector2(center,panel.position.y+panel.size.y*0.065),roundi(22*scale_factor),Color("#c8a873"))
	_text("희귀한 보물을 발견했습니다" if _instant_loot else ("전리품 선택" if items != null else "정복자의 유산"),Vector2(center,panel.position.y+panel.size.y*0.125),roundi(48*scale_factor),Color("#f4dfb6"))
	_text(("보유 %d / 6 · 하나 선택 · Esc 포기" if _instant_loot else "보유 %d / 6 · 아이템 하나를 선택하십시오.") % items.owned.size() if items != null else "쓰러진 자의 권능을 계승하십시오.",Vector2(center,panel.position.y+panel.size.y*0.17),roundi(23*scale_factor),Color("#c4b9d6"))
	var close := _close_rect()
	UpgradeArt.plate(self,close,Color("#292335"),Color("#8c7899"),6.0)
	_text("×",close.get_center()+Vector2(0,10),30,Color("#eee4f7"))
	if _candidate >= 0:
		var candidate_texture := ItemCatalog.icon(_candidate)
		var icon_side := panel.size.y*0.075
		var candidate_y := panel.position.y+panel.size.y*0.215
		if candidate_texture != null:
			draw_texture_rect(candidate_texture,Rect2(Vector2(panel.position.x+35,candidate_y-icon_side*0.65),Vector2.ONE*icon_side),false)
		_text("획득: "+ItemCatalog.NAMES[_candidate]+" · "+ItemCatalog.DETAILS[_candidate],Vector2(center+15,candidate_y+7),maxi(12,roundi(21*scale_factor)),Color("#e4c8ff"))
		for i in items.owned.size():
			var id := items.owned[i]
			var rect := _replace_rect(i)
			var hovered := rect.has_point(get_local_mouse_position())
			var ink: Color = ItemCatalog.COLORS[ItemCatalog.RARITY[id]]
			UpgradeArt.plate(self,rect,Color("#30253f") if hovered else Color("#242235"),ink,10.0,hovered)
			var old_texture := ItemCatalog.icon(id)
			var side := minf(rect.size.y*0.35,rect.size.x*0.30)
			if old_texture != null:
				draw_texture_rect(old_texture,Rect2(Vector2(rect.get_center().x-side*0.5,rect.position.y+5),Vector2.ONE*side),false)
			_text("[%d] %s" % [i+1,ItemCatalog.NAMES[id]],Vector2(rect.get_center().x,rect.position.y+rect.size.y*0.49),maxi(11,roundi(20*scale_factor)),ink)
			_text("제거: "+ItemCatalog.DETAILS[id],Vector2(rect.get_center().x,rect.position.y+rect.size.y*0.66),maxi(10,roundi(17*scale_factor)),Color("#e0d9ed"))
			var changes := items.power_changes(items.preview(_candidate,i))
			if changes.is_empty():
				_text("권능 변화 없음",Vector2(rect.get_center().x,rect.position.y+rect.size.y*0.85),maxi(10,roundi(17*scale_factor)),Color("#b9abc9"))
			elif hovered:
				_description(" / ".join(changes),Rect2(Vector2(panel.position.x+30,panel.end.y-panel.size.y*0.12),Vector2(panel.size.x-60,panel.size.y*0.07)),maxi(12,roundi(19*scale_factor)))
			else:
				_text("권능 변화 %d종 · 마우스로 확인" % changes.size(),Vector2(rect.get_center().x,rect.position.y+rect.size.y*0.85),maxi(10,roundi(16*scale_factor)),Color("#c7b5e9"))
		_text("교체한 아이템은 소멸합니다. ESC: 후보로 돌아가기",Vector2(center,panel.end.y-18),maxi(11,roundi(20*scale_factor)),Color("#d5b6e9"))
		draw_set_transform(Vector2.ZERO)
		return
	for i in options.size():
		var id := options[i]
		var box := _card(i)
		var hover := box.has_point(get_local_mouse_position()) and _selected < 0
		var active := _selected == id
		var ink: Color = ItemCatalog.COLORS[ItemCatalog.RARITY[id]] if items != null else ArtifactInventory.COLORS[id]
		if hover or active:
			box = box.grow(box.size.x*0.02)
		var edge := ink.lerp(Color("#ffe6b0"),0.5) if hover or active else ink.darkened(0.35)
		UpgradeArt.plate(self,box,Color("#30253f") if hover or active else Color("#201c30"),edge,14.0,hover or active)
		var icon_size := minf(256.0,minf(box.size.x*0.8,box.size.y*0.48))
		var icon_center := Vector2(box.get_center().x,box.position.y+box.size.y*0.26)
		UpgradeArt.halo(self,icon_center,icon_size*0.53,Color(ink,0.24))
		var texture := ItemCatalog.icon(id) if items != null else ArtifactInventory.icon(id)
		if texture != null:
			draw_texture_rect(texture,Rect2(icon_center-Vector2.ONE*icon_size*0.5,Vector2.ONE*icon_size),false)
		elif items != null:
			_text(ItemCatalog.RARITY_NAMES[ItemCatalog.RARITY[id]],icon_center,27,ink)
			_text(" / ".join(ItemCatalog.TAGS[id]),icon_center+Vector2(0,35),20,ink)
		_text(ItemCatalog.NAMES[id] if items != null else ArtifactInventory.NAMES[id],Vector2(box.get_center().x,box.position.y+box.size.y*0.57),roundi(31*scale_factor),ink)
		_description(ItemCatalog.DETAILS[id] if items != null else ArtifactInventory.DETAILS[id],Rect2(box.position+Vector2(18,box.size.y*0.65),Vector2(box.size.x-36,box.size.y*0.20)),roundi(22*scale_factor))
		if items != null:
			var tags := items.power_changes(items.preview(id))
			if items.owned.size() >= ItemInventory.CAPACITY:
				tags = PackedStringArray([" / ".join(ItemCatalog.TAGS[id]),"교체 대상에 따라 권능 변화"])
			_text(" · ".join(tags),Vector2(box.get_center().x,box.end.y-60*scale_factor),maxi(10,roundi(17*scale_factor)),ink)
			_text(ItemCatalog.RARITY_NAMES[ItemCatalog.RARITY[id]],Vector2(box.get_center().x,box.position.y+24*scale_factor),maxi(12,roundi(19*scale_factor)),ink)
		_text("획득 완료" if active else ("[%d]  아이템 선택" if items != null else "[%d]  유물 선택") % (i+1),Vector2(box.get_center().x,box.end.y-24*scale_factor),roundi(23*scale_factor),Color("#ffe1a6") if active or hover else ink)
	_text(_error if not _error.is_empty() else ("하나만 획득 가능   ·   ESC 보상 포기" if _instant_loot else "하나만 획득 가능   ·   ESC 닫기 / 다시 G로 열기"),Vector2(center,panel.end.y-panel.size.y*0.035),roundi(20*scale_factor),Color("#b9abc9"))
	draw_set_transform(Vector2.ZERO)

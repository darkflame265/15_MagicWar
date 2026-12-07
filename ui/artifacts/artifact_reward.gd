extends Control

signal chosen(id: int)
signal dismissed
var options: Array[int] = []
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

func open(ids: Array[int]) -> void:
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
	_selected = options[index]
	_selected_at = _age

func _input(event: InputEvent) -> void:
	if not visible:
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
	_text("◆   BOSS DEFEATED   ◆",Vector2(center,panel.position.y+panel.size.y*0.065),roundi(22*scale_factor),Color("#c8a873"))
	_text("정복자의 유산",Vector2(center,panel.position.y+panel.size.y*0.125),roundi(48*scale_factor),Color("#f4dfb6"))
	_text("쓰러진 자의 권능을 계승하십시오.",Vector2(center,panel.position.y+panel.size.y*0.17),roundi(23*scale_factor),Color("#c4b9d6"))
	var close := _close_rect()
	UpgradeArt.plate(self,close,Color("#292335"),Color("#8c7899"),6.0)
	_text("×",close.get_center()+Vector2(0,10),30,Color("#eee4f7"))
	for i in options.size():
		var id := options[i]
		var box := _card(i)
		var hover := box.has_point(get_local_mouse_position()) and _selected < 0
		var active := _selected == id
		var ink: Color = ArtifactInventory.COLORS[id]
		if hover or active:
			box = box.grow(box.size.x*0.02)
		var edge := ink.lerp(Color("#ffe6b0"),0.5) if hover or active else ink.darkened(0.35)
		UpgradeArt.plate(self,box,Color("#30253f") if hover or active else Color("#201c30"),edge,14.0,hover or active)
		var icon_size := minf(256.0,minf(box.size.x*0.8,box.size.y*0.48))
		var icon_center := Vector2(box.get_center().x,box.position.y+box.size.y*0.26)
		UpgradeArt.halo(self,icon_center,icon_size*0.53,Color(ink,0.24))
		draw_texture_rect(ArtifactInventory.icon(id),Rect2(icon_center-Vector2.ONE*icon_size*0.5,Vector2.ONE*icon_size),false)
		_text(ArtifactInventory.NAMES[id],Vector2(box.get_center().x,box.position.y+box.size.y*0.57),roundi(31*scale_factor),ink)
		_description(ArtifactInventory.DETAILS[id],Rect2(box.position+Vector2(18,box.size.y*0.65),Vector2(box.size.x-36,box.size.y*0.20)),roundi(22*scale_factor))
		_text("획득 완료" if active else "[%d]  유물 선택" % (i+1),Vector2(box.get_center().x,box.end.y-24*scale_factor),roundi(23*scale_factor),Color("#ffe1a6") if active or hover else ink)
	_text("하나만 획득 가능   ·   ESC 닫기 / 다시 G로 열기",Vector2(center,panel.end.y-panel.size.y*0.035),roundi(20*scale_factor),Color("#b9abc9"))
	draw_set_transform(Vector2.ZERO)

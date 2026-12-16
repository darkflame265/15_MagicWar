extends RefCounted
const Icons=preload("res://ui/upgrades/run_item_icons.gd")

static func style(fill: Color,border: Color,radius:=8,width:=1)->StyleBoxFlat:
	var s:=StyleBoxFlat.new()
	s.bg_color=fill
	s.border_color=border
	s.set_border_width_all(width)
	s.set_corner_radius_all(radius)
	return s

static func passive(control: Control)->void:
	control.mouse_filter=Control.MOUSE_FILTER_IGNORE

static func icon(key: String,ink: Color,side:=32.0)->TextureRect:
	var t:=TextureRect.new()
	t.texture=Icons.texture(key)
	t.custom_minimum_size=Vector2.ONE*side
	t.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.modulate=ink
	passive(t)
	return t

static func keycap(key: String)->PanelContainer:
	var panel:=PanelContainer.new()
	var frame:=style(Color("#303747"),Color("#626b80"),5)
	frame.content_margin_left=8
	frame.content_margin_right=8
	frame.content_margin_top=3
	frame.content_margin_bottom=3
	panel.add_theme_stylebox_override("panel",frame)
	passive(panel)
	var label:=Label.new()
	label.text=key
	label.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size",15)
	label.add_theme_color_override("font_color",Color("#e6edf6"))
	passive(label)
	panel.add_child(label)
	return panel

static func button_style(button: Button,ink: Color)->void:
	button.add_theme_stylebox_override("normal",style(Color("#1b2333"),Color(ink,.48)))
	button.add_theme_stylebox_override("hover",style(Color("#29354a"),ink))
	button.add_theme_stylebox_override("pressed",style(Color("#35405a"),ink))
	button.add_theme_stylebox_override("focus",style(Color(0,0,0,0),ink,8,2))
	button.add_theme_color_override("font_color",ink)

static func action_button(button: Button,title: String,detail: String,key: String,shortcut: String="")->void:
	var ink:=Icons.functional_accent(key)
	button.text=""
	button.tooltip_text=title
	button.custom_minimum_size.y=58
	button_style(button,ink)
	var margin:=MarginContainer.new()
	passive(margin)
	button.add_child(margin)
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left","right"]:margin.add_theme_constant_override("margin_"+side,14)
	var row:=HBoxContainer.new()
	passive(row)
	row.add_theme_constant_override("separation",12)
	margin.add_child(row)
	var badge:=PanelContainer.new()
	passive(badge)
	badge.add_theme_stylebox_override("panel",style(Color(ink,.12),Color(ink,.30),6))
	badge.custom_minimum_size=Vector2(38,38)
	badge.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	row.add_child(badge)
	badge.add_child(icon(key,ink,29))
	var labels:=VBoxContainer.new()
	passive(labels)
	labels.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	labels.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	labels.add_theme_constant_override("separation",0)
	row.add_child(labels)
	var name_label:=Label.new()
	name_label.text=title
	name_label.add_theme_font_size_override("font_size",20)
	name_label.add_theme_color_override("font_color",ink)
	passive(name_label)
	labels.add_child(name_label)
	var hint:=Label.new()
	hint.text=detail
	hint.add_theme_font_size_override("font_size",14)
	hint.add_theme_color_override("font_color",Color("#aeb8ce"))
	passive(hint)
	labels.add_child(hint)
	if not shortcut.is_empty():
		var cap:=keycap(shortcut)
		cap.size_flags_vertical=Control.SIZE_SHRINK_CENTER
		row.add_child(cap)

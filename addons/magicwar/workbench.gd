@tool
extends Control
const Document=preload("res://addons/magicwar/document.gd")
const Board=preload("res://addons/magicwar/board.gd")
const Castle=preload("res://battlefield/content/castle.gd")
const Layout=preload("res://battlefield/content/layout.gd")
const MODES=["guild","road","bridge","camp","plain","approach","courtyard","hall","forest","entrance","village","duel","reaper","balance","units","assets"]
const TITLES=["맵  ·  모험가 길드","맵  ·  제국 가도","맵  ·  제국 대교","맵  ·  토벌군 주둔지","맵  ·  결전의 평원","맵  ·  성문 앞","맵  ·  안뜰","맵  ·  알현실","맵  ·  숲길","맵  ·  마을 입구","맵  ·  마을 A","맵  ·  영주 결투장","맵  ·  사신 회랑","밸런스","유닛","에셋 등록"]
const Contact=preload("res://addons/magicwar/contact.gd")
var stage:Dictionary
const LABELS={"gate_seconds":"성문 개방 시간 (초)","first_wave":"첫 증원 지연 (초)","wave_interval":"증원 간격 (초)","hp_scale":"성 수비대 체력 배율"}
const REGISTER="res://art/registered/"
var doc:=Document.new()
var board:=Board.new()
var mode:=""
var chooser:OptionButton
var side:VBoxContainer
var status:Label
var caption:Label
var controls:HFlowContainer
var dialog:FileDialog
var confirm:ConfirmationDialog
var list:ItemList
var picker:Callable
var sprite:AnimatedSprite2D
var sample:TextureRect
var sheet:=""
var columns:=1
var rows:=1
var fps:=8.0
var asset_name:=""
var selected_unit:=""
var asset_list:OptionButton
var wide:HBoxContainer
var summary:RichTextLabel
var scroll:ScrollContainer

func _ready():
	if Engine.is_editor_hint() and get_tree().edited_scene_root==self:return
	var bg:=ColorRect.new()
	bg.color=Color("#121a22")
	add_child(bg)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var root:=VBoxContainer.new()
	add_child(root)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.offset_left=14
	root.offset_right=-14
	root.offset_top=10
	root.offset_bottom=-10
	var bar:=line(root)
	var logo:=label(bar,"  MAGICWAR  ·  제작실  ")
	logo.autowrap_mode=TextServer.AUTOWRAP_OFF
	logo.size_flags_horizontal=SIZE_SHRINK_BEGIN
	logo.modulate=Color("#f3cc8c")
	chooser=options(bar,TITLES,0,switch)
	button(bar,"저장",save)
	button(bar,"다시 읽기",reload_request)
	button(bar,"↶ 실행 취소",history.bind(true))
	button(bar,"↷ 다시 실행",history.bind(false))
	caption=label(root,"")
	caption.modulate=Color("#a9bfcf")
	controls=HFlowContainer.new()
	root.add_child(controls)
	wide=line(root)
	wide.size_flags_vertical=SIZE_EXPAND_FILL
	board.size_flags_horizontal=SIZE_EXPAND_FILL
	board.clip_contents=true
	board.mouse_filter=MOUSE_FILTER_STOP
	wide.add_child(board)
	board.selected.connect(select)
	board.began.connect(doc.remember)
	board.changed.connect(refresh)
	board.resized.connect(board.queue_redraw)
	sample=TextureRect.new()
	sample.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	sample.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	sample.size_flags_horizontal=SIZE_EXPAND_FILL
	wide.add_child(sample)
	sprite=AnimatedSprite2D.new()
	sample.add_child(sprite)
	sample.resized.connect(fit_sample)
	summary=RichTextLabel.new()
	summary.bbcode_enabled=true
	summary.size_flags_horizontal=SIZE_EXPAND_FILL
	wide.add_child(summary)
	scroll=ScrollContainer.new()
	scroll.custom_minimum_size.x=315
	scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	wide.add_child(scroll)
	side=VBoxContainer.new()
	side.size_flags_horizontal=SIZE_EXPAND_FILL
	scroll.add_child(side)
	status=label(root,"")
	status.modulate=Color("#ffdb96")
	dialog=FileDialog.new()
	dialog.access=FileDialog.ACCESS_RESOURCES
	dialog.file_mode=FileDialog.FILE_MODE_OPEN_FILE
	dialog.filters=PackedStringArray(["*.webp,*.png,*.jpg,*.jpeg ; 이미지"])
	add_child(dialog)
	dialog.file_selected.connect(func(path):picker.call(path))
	confirm=ConfirmationDialog.new()
	confirm.dialog_text="저장하지 않은 편집을 버리고 원본을 다시 읽을까요?"
	add_child(confirm)
	confirm.confirmed.connect(reopen)
	switch(0)

func line(parent)->HBoxContainer:
	var h:=HBoxContainer.new()
	parent.add_child(h)
	return h

func label(parent,title:String)->Label:
	var l:=Label.new()
	l.text=title
	l.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal=SIZE_EXPAND_FILL
	parent.add_child(l)
	return l

func button(parent,title:String,fn:Callable)->Button:
	var b:=Button.new()
	b.text=title
	b.pressed.connect(fn)
	parent.add_child(b)
	return b

func options(parent,names:Array,index:int,fn:Callable)->OptionButton:
	var o:=OptionButton.new()
	for title in names:o.add_item(str(title))
	o.select(index)
	o.item_selected.connect(fn)
	o.size_flags_horizontal=SIZE_EXPAND_FILL
	o.fit_to_longest_item=false
	o.custom_minimum_size.x=135
	parent.add_child(o)
	return o

func number(parent,title:String,val:float,low:float,high:float,step:float,fn:Callable):
	var row:=line(parent)
	label(row,title)
	var spin:=SpinBox.new()
	spin.min_value=low
	spin.max_value=high
	spin.step=step
	spin.value=val
	spin.custom_minimum_size.x=134
	spin.value_changed.connect(fn)
	row.add_child(spin)

func entry(title:String,value:String)->LineEdit:
	label(side,title)
	var input:=LineEdit.new()
	input.text=value
	side.add_child(input)
	return input

func clear_group(box):
	for node in box.get_children():
		box.remove_child(node)
		node.queue_free()

func notice(msg:String):
	status.text=msg

func pick(fn:Callable):
	picker=fn
	dialog.current_dir="res://art"
	dialog.popup_centered_ratio(0.76)

func switch(index:int):
	var next:String=MODES[index]
	var id:String=next if Layout.MAPS.has(next) and not Castle.BOUNDS.has(next) else "castle"
	if mode!="" and doc.dirty() and (doc.key!=id or next=="assets"):
		chooser.select(MODES.find(mode))
		notice("저장하거나 다시 읽은 후 다른 파일로 이동하세요.")
		return
	if doc.key!=id:
		var error:=doc.open(id)
		if error!="":
			notice(error)
			chooser.select(MODES.find(mode))
			return
	mode=next
	chooser.select(index)
	board.chosen=-1
	board.cache.clear()
	board.formation=false
	board.show_parts=true
	board.show_squads=true
	board.prepare(mode)
	board.reset()
	notice("드래그로 이동  ·  휠 확대  ·  가운데 버튼으로 화면 이동" if Layout.MAPS.has(mode) else "저장 후 게임을 다시 실행하면 적용됩니다.")
	refresh()

func reload_request():
	if doc.dirty():confirm.popup_centered()
	else:reopen()

func reopen():
	var err:=doc.open(doc.key)
	if err!="":
		notice(err)
		return
	board.chosen=-1
	board.cache.clear()
	board.prepare(mode)
	refresh()
	notice("원본을 다시 읽었습니다.")

func save():
	if mode=="assets":
		register()
		return
	if doc.path.is_empty():return
	notice(doc.save())
	update_title()

func history(back:bool):
	if mode=="assets":return
	doc.travel(back)
	board.chosen=-1
	refresh()

func update_title():
	caption.text=("●  변경 있음     " if doc.dirty() else "")+(REGISTER if mode=="assets" else doc.path)
	if mode not in ["units","balance"]:return
	var data:=doc.data
	var info:="\n  [color=#efca83][font_size=24]영주성 수비대[/font_size][/color]\n\n"
	for stage in Castle.BOUNDS:
		var n:=0
		var hp:=0
		var lines:=""
		for g in data.formations[stage]:
			var unit:Dictionary=data.units[g.unit]
			var count:=int(g.count)
			var health:=maxi(1,roundi(unit.hp*data.balance.hp_scale))
			n+=count
			hp+=health*count
			lines+="      %s × %d     ·     HP %d     ·     %s\n"%[str(unit.name).replace("[","[lb]"),count,health,unit.role]
		info+="  [color=#8ae0d2]%s     %d명    /    총 HP %d[/color]\n%s\n"%[TITLES[MODES.find(stage)],n,hp,lines]
	summary.text=info

func edit(obj:Variant,key:Variant,value:Variant):
	if obj[key]==value:return
	doc.remember()
	obj[key]=value
	update_title()
	board.queue_redraw()

func select(index:int):
	board.chosen=index
	board.queue_redraw()
	rebuild_side()

func refresh():
	update_title()
	clear_group(controls)
	board.visible= Layout.MAPS.has(mode)
	sample.visible=mode=="assets"
	summary.visible=mode in ["units","balance"]
	scroll.custom_minimum_size.x=380 if summary.visible else 315
	sprite.stop()
	if board.visible:
		var castle:=Castle.BOUNDS.has(mode)
		var files:Array=Layout.MAPS[mode]
		stage=doc.data.layouts[mode] if castle else doc.data
		board.field=Layout.size_for(mode)
		board.parts=stage.parts
		board.units=doc.data.units if castle else JSON.parse_string(FileAccess.get_file_as_string(Castle.PATH)).units
		board.squads=doc.data.formations[mode] if castle else stage.get("squads",[])
		board.ground=Layout.art(stage.get("floor",files[1]),board.cache)
		if mode=="duel" and not stage.has("floor"):board.ground=Layout.art("res://art/environment/lord_duel/duel_landscape.webp",board.cache)
		board.atlas=files[2]
		button(controls,"지면 선택",pick.bind(set_floor))
		button(controls,"＋ 구조물",pick.bind(add_texture))
		button(controls,"＋ 소품",pick.bind(add_texture.bind(false)))
		var add:=button(controls,"＋ 부대",add_squad)
		add.disabled=not castle and not stage.has("squads")
		if add.disabled:add.tooltip_text="이 맵은 주민·보스·이벤트 전용 편성을 사용합니다."
		if stage.has("combat"):flag(controls,"전투",stage,"combat",true)
		toggle("충돌","collision")
		toggle("가림","ghost")
		toggle("구조물","show_parts")
		if not add.disabled:toggle("병력","show_squads")
		if board.field==Layout.SIZE:toggle("시작 시야","camera_guide")
		button(controls,"복제",duplicate_item)
		button(controls,"삭제",remove_item)
		button(controls,"화면 맞춤",board.reset)
		toggle("10 단위 맞춤","grid")
		if Engine.is_editor_hint():button(controls,"게임 실행",play)
		board.queue_redraw()
	rebuild_side()

func play():
	if doc.dirty():
		notice("저장 후 실행하세요. 게임에서 5를 눌러 맵을 선택합니다.")
		return
	EditorInterface.play_main_scene()

func flag(parent,title:String,obj:Dictionary,key:String,default_value:bool):
	var box:=CheckBox.new()
	box.text=title
	box.button_pressed=obj.get(key,default_value)
	box.toggled.connect(func(on):
		doc.remember()
		obj[key]=on
		refresh())
	parent.add_child(box)

func layer(army:bool):
	board.formation=army
	if army:board.show_squads=true
	else:board.show_parts=true
	board.chosen=-1
	refresh()


func toggle(title:String,prop:String):
	var t:=CheckButton.new()
	t.text=title
	t.button_pressed=board.get(prop)
	t.toggled.connect(func(on):
		board.set(prop,on)
		if not on and ((prop=="show_parts" and not board.formation) or (prop=="show_squads" and board.formation)):select(-1)
		board.queue_redraw())
	controls.add_child(t)

func items()->Array:return board.squads if board.formation else board.parts

func add_squad():
	layer(true)
	doc.remember()
	items().append({"unit":board.units.keys()[0],"x":board.field.x*0.6,"y":board.field.y*0.5,"count":1})
	select(items().size()-1)
	update_title()

func set_floor(path:String):
	if not Layout.art(path,board.cache):
		notice("art/ 아래에서 임포트된 이미지를 선택하세요.")
		return
	doc.remember()
	stage.floor=path
	refresh()

func add_texture(path:String,solid:=true):
	var tex:=Layout.art(path,board.cache)
	if not tex:
		notice("art/ 아래에서 임포트된 이미지를 선택하세요.")
		return
	add_part(path,[0,0,tex.get_width(),tex.get_height()],solid)

func add_part(path:String,src:Array,solid:=true):
	var h:=clampf(roundf(180.0*src[3]/src[2]),1,board.field.y*0.8)
	var w:=minf(180,maxf(1,h*src[2]/src[3]))
	var frame:=[(board.field.x-w)/2,(board.field.y-h)/2,w,h]
	layer(false)
	var part:={"foundation_index":board.parts.size(),"name":path.get_file().get_basename(),"texture":path,"source":src,"world":frame,"footprint":frame.duplicate(),"solid":solid,"fade":solid}
	if solid and not estimate(part):return
	doc.remember()
	board.parts.append(part)
	select(board.parts.size()-1)
	update_title()

func estimate(part:Dictionary,band:=0.22,mask:=true)->bool:
	var result:=Contact.estimate(part.get("texture",board.atlas),part.source,band,mask)
	if result.is_empty() or not Layout.valid_shape(result.shape):
		notice("접지점을 찾지 못했습니다. 원본 영역과 투명도를 확인하세요.")
		return false
	part.footprint=part.world.duplicate()
	part.merge(result,true)
	return true

func regenerate(part:Dictionary,band:=0.22,mask:=true):
	var next:=part.duplicate(true)
	if not estimate(next,band,mask):return
	doc.remember()
	part.merge(next,true)
	part.solid=true
	board.collision=true
	refresh()

func protected_item()->bool:
	if board.chosen<0:return true
	var item:Dictionary=items()[board.chosen]
	if item.has("anchor") or item.has("terrain"):
		notice("기존 맵과 연결된 요소는 삭제·복제할 수 없습니다.")
		return true
	return false

func duplicate_item():
	if protected_item():return
	doc.remember()
	var copy:Dictionary=items()[board.chosen].duplicate(true)
	if board.formation:copy.x=minf(copy.x+45,board.field.x)
	else:
		copy.foundation_index=items().size()
		var dx:=45 if copy.footprint[0]+copy.footprint[2]+45<=board.field.x else -45
		copy.world[0]+=dx
		copy.footprint[0]+=dx
	items().append(copy)
	select(items().size()-1)
	update_title()

func remove_item():
	if protected_item():return
	doc.remember()
	items().remove_at(board.chosen)
	if not board.formation:
		for i in items().size():items()[i].foundation_index=i
	select(-1)
	update_title()

func rebuild_side():
	clear_group(side)
	match mode:
		"balance":
			label(side,"성 수비대와 아군 증원")
			for k in Castle.LIMITS:
				number(side,LABELS[k],doc.data.balance[k],Castle.LIMITS[k][0],Castle.LIMITS[k][1],0.01,set_balance.bind(k))
			label(side,"체력 배율은 성문·안뜰·알현실의 적에게만 적용됩니다. 증원 시간은 캠페인 공통입니다.")
		"units":unit_panel()
		"assets":asset_panel()
		_:placement_panel()

func set_balance(value:float,key:String):edit(doc.data.balance,key,value)

func placement_panel():
	var tabs:=line(side)
	button(tabs,"구조물 %d"%board.parts.size(),layer.bind(false)).disabled=not board.formation
	if Castle.BOUNDS.has(mode) or stage.has("squads"):
		button(tabs,"병력 %d부대"%board.squads.size(),layer.bind(true)).disabled=board.formation
	else:label(side,"전용 편성 고정")
	if stage.has("combat"):
		label(side,"전투 켜짐 · 병력 배치 시 전투 시작" if stage.combat else "전투 꺼짐 · 배치만 저장")
	list=ItemList.new()
	list.custom_minimum_size.y=140
	for i in items().size():
		var p:Dictionary=items()[i]
		var fallback:="임시 구조물" if p.has("block") else "구조물"
		var title:String=board.units[p.unit].name+" ×"+str(int(p.count)) if board.formation else ("[고정] " if p.get("locked",false) else "")+str(p.get("name",fallback))
		list.add_item("%02d   %s"%[i+1,title])
	side.add_child(list)
	list.item_selected.connect(select)
	if not board.formation:
		var assets:=DirAccess.get_files_at(REGISTER) if DirAccess.dir_exists_absolute(REGISTER) else PackedStringArray()
		var names:Array=[]
		for file in assets:
			if file.ends_with(".tres"):names.append(file)
		if not names.is_empty():
			var row:=line(side)
			asset_list=options(row,names,0,func(_i):pass)
			button(row,"첫 프레임 추가",add_registered)
		if not stage.has("floor") and Layout.MAPS[mode][1]=="":
			label(side,"임시 도형은 개별 이동·삭제할 수 있습니다.")
	if board.chosen<0:return
	list.select(board.chosen)
	list.ensure_current_is_visible.call_deferred()
	var obj:Dictionary=items()[board.chosen]
	if board.formation:
		var keys:Array=board.units.keys()
		options(side,keys.map(func(k):return board.units[k].name+"  /  "+k),keys.find(obj.unit),func(i):edit(obj,"unit",keys[i]);rebuild_side())
		for k in ["x","y","count"]:
			number(side,{"x":"중심 X","y":"중심 Y","count":"수량"}[k],obj[k],1 if k=="count" else 0,30 if k=="count" else board.field[k],1,set_field.bind(obj,k))
		label(side,"사제는 3명, 기사는 1명까지입니다. 실제 대형과 성벽 간격은 연습에서 확인하세요.")
	else:
		if obj.get("locked",false):
			label(side,"NPC·이벤트 연결 보호 중입니다.")
			return
		if obj.has("terrain"):
			label(side,"고정 배경입니다. 주황색 꼭짓점을 드래그해 충돌 경계를 조정하세요.")
			return
		if obj.has("anchor"):
			label(side,"위치와 크기를 조정하면 기존 충돌 마스크가 따라갑니다.")
		elif not obj.has("block"):
			var row:=line(side)
			flag(row,"충돌",obj,"solid",true)
			flag(row,"가림",obj,"fade",true)
			button(side,"그림 교체 · 배치와 충돌 유지",pick.bind(replace_texture))
			var regen:=line(side)
			button(regen,"자동 충돌",regenerate.bind(obj))
			button(regen,"하단 15%",regenerate.bind(obj,0.15,false))
			button(regen,"하단 30%",regenerate.bind(obj,0.30,false))
			label(side,"접지 · "+str({"mask":"마스크","estimate":"자동 추정","manual":"수동","base":"접지선","profile":"종류별 윤곽"}.get(obj.get("contact",""),"기본")))

		var name_box:=entry("이름",obj.get("name",""))
		name_box.text_changed.connect(func(v):
			if not obj.has("name"):
				doc.remember()
				obj.name=v
				update_title()
			else:edit(obj,"name",v)
			list.set_item_text(board.chosen,str(board.chosen+1)+"  "+v))
		label(side,"청록색 모서리는 그림 크기, 주황색 점은 충돌 꼭짓점입니다.")
		for group in ["world","footprint","source"]:
			if not obj.has(group) or (obj.has("anchor") and group!="world"):continue
			label(side,{"world":"표시 영역","footprint":"충돌 영역","source":"원본 이미지 영역"}[group])
			for k in 4:
				number(side,["X","Y","너비","높이"][k],obj[group][k],1 if k>=2 else -16384,16384,1,set_rect.bind(obj,group,k))

func set_rect(value:float,obj:Dictionary,group:String,key:int):
	if group!="world":
		edit(obj[group],key,value)
		return
	if obj.world[key]==value:return
	doc.remember()
	var frame:Array=obj.world.duplicate()
	frame[key]=value
	Layout.resize(obj,frame)
	update_title()
	board.queue_redraw()

func replace_texture(path:String):
	var tex:=Layout.art(path,board.cache)
	if not tex:
		notice("art/ 아래에서 임포트된 이미지를 선택하세요.")
		return
	if protected_item():return
	doc.remember()
	var part:Dictionary=items()[board.chosen]
	part.texture=path
	part.source=[0,0,tex.get_width(),tex.get_height()]
	refresh()

func set_field(value:float,obj:Variant,key:Variant):
	edit(obj,key,int(value))
	if key is String and key=="count":
		list.set_item_text(board.chosen,str(board.chosen+1)+"  "+board.units[obj.unit].name+" ×"+str(int(value)))

func unit_panel():
	var units:Dictionary=doc.data.units
	var keys:=units.keys()
	if not units.has(selected_unit):selected_unit=keys[0]
	label(side,"성·원정 공용 유닛 · 기존 AI와 외형 사용")
	options(side,keys,keys.find(selected_unit),func(i):selected_unit=keys[i];rebuild_side())
	var u:Dictionary=units[selected_unit]
	entry("편집용 이름",u.name).text_changed.connect(func(s):edit(u,"name",s))
	label(side,"기본 역할")
	options(side,Castle.ROLES,Castle.ROLES.find(u.role),func(i):edit(u,"role",Castle.ROLES[i]))
	number(side,"기본 체력",u.hp,1,9999,1,set_field.bind(u,"hp"))
	var id:=entry("복제할 새 ID (영문·숫자·_)","")
	button(side,"새 유닛으로 복제",func():
		var key:=id.text.strip_edges()
		if not key.is_valid_ascii_identifier() or units.has(key):
			notice("중복되지 않는 영문 ID가 필요합니다.")
			return
		doc.remember()
		units[key]=u.duplicate(true)
		units[key].name=key
		selected_unit=key
		refresh())
	button(side,"사용하지 않는 유닛 삭제",func():
		for groups in doc.data.formations.values():
			for g in groups:
				if g.unit==selected_unit:
					notice("배치 중인 유닛입니다. 부대의 유닛을 먼저 변경하세요.")
					return
		var candidate:=doc.data.duplicate(true)
		candidate.units.erase(selected_unit)
		var problem:=doc.validate("castle",candidate)
		if problem!="":
			notice(problem)
			return
		doc.remember()
		units.erase(selected_unit)
		refresh())
	label(side,"새 유닛을 병력 화면에서 선택해 배치하세요. 부활 후에는 원래 역할의 언데드 규칙을 따릅니다.")

func asset_panel():
	label(side,"이미지와 애니메이션 등록")
	button(side,"art/ 이미지 선택",pick.bind(open_sheet))
	label(side,sheet if sheet!="" else "Godot에 임포트된 이미지를 선택하세요.")
	entry("리소스 ID",asset_name).text_changed.connect(func(v):asset_name=v)
	number(side,"가로 칸",columns,1,128,1,func(v):columns=int(v);preview())
	number(side,"세로 칸",rows,1,128,1,func(v):rows=int(v);preview())
	number(side,"초당 프레임",fps,1,60,1,func(v):fps=v;preview())
	button(side,"SpriteFrames 등록",register)
	label(side,"왼쪽 위부터 행 순서로 재생합니다. 단일 그림은 1 × 1로 두세요. 같은 ID는 덮어쓰지 않습니다.")
	preview()

func open_sheet(path:String):
	if not Layout.art(path,board.cache):
		notice("art/ 아래의 임포트된 이미지를 선택하세요.")
		return
	sheet=path
	asset_name=sheet.get_file().get_basename()
	rows=1
	columns=1
	rebuild_side()

func preview():
	sprite.sprite_frames=null
	if sheet=="":return
	var image:=Layout.art(sheet,board.cache)
	if not image or image.get_width()%columns or image.get_height()%rows or rows*columns>512:
		notice("이미지 크기를 나누어 떨어지는 칸 수로 지정하세요. 최대 512칸입니다.")
		return
	var frames:=SpriteFrames.new()
	var cell:=image.get_size()/Vector2(columns,rows)
	frames.set_animation_speed("default",fps)
	for y in rows:
		for x in columns:
			var tex:=AtlasTexture.new()
			tex.atlas=image
			tex.region=Rect2(Vector2(x,y)*cell,cell)
			tex.filter_clip=true
			frames.add_frame("default",tex)
	sprite.sprite_frames=frames
	sprite.play("default")
	fit_sample()
	notice("%d 프레임 · %d × %d"%[rows*columns,cell.x,cell.y])

func fit_sample():
	sprite.position=sample.size/2
	if sprite.sprite_frames:
		var cell:=sprite.sprite_frames.get_frame_texture("default",0).get_size()
		sprite.scale=Vector2.ONE*minf(sample.size.x/cell.x,sample.size.y/cell.y)*0.8

func register():
	if not asset_name.is_valid_ascii_identifier() or not sprite.sprite_frames:
		notice("이미지와 유효한 영문 ID가 필요합니다.")
		return
	var out:=REGISTER+asset_name+".tres"
	if FileAccess.file_exists(out):
		notice("이미 등록된 ID입니다.")
		return
	if DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(REGISTER))!=OK or ResourceSaver.save(sprite.sprite_frames,out)!=OK:
		notice("등록 실패 · "+out)
		return
	notice("등록 완료 · "+out)
	if Engine.is_editor_hint():EditorInterface.get_resource_filesystem().scan()

func add_registered():
	var frames:=load(REGISTER+asset_list.get_item_text(asset_list.selected)) as SpriteFrames
	if not frames or not frames.has_animation("default") or not frames.get_frame_count("default"):return
	var tex:=frames.get_frame_texture("default",0) as AtlasTexture
	if not tex or not tex.atlas:return
	var r:=tex.region
	add_part(tex.atlas.resource_path,[r.position.x,r.position.y,r.size.x,r.size.y])

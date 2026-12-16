extends Control
const Icons=preload("res://ui/upgrades/run_item_icons.gd")
var _hover := -1
signal option_requested(id: String)
signal refresh_requested
signal close_requested
var mode := ""
var ids: Array[String]=[]
var sold: Array=[]
var items
var wallet: SoulEconomy
var _font: Font
var _cards: Array[Rect2]=[]
var _close:=Rect2()
var _refresh:=Rect2()
var _message:=""
func _ready() -> void:
	process_mode=Node.PROCESS_MODE_ALWAYS
	mouse_filter=Control.MOUSE_FILTER_STOP
	var font:=SystemFont.new()
	font.font_names=PackedStringArray(["Malgun Gothic","Noto Sans CJK KR","Apple SD Gothic Neo"])
	_font=font
	get_viewport().size_changed.connect(_layout)
	_layout()
	hide()
func _layout() -> void:
	var viewport:=get_viewport_rect().size
	var factor:=maxf(.1,minf(1.0,minf(viewport.x/1280.0,viewport.y/720.0)))
	scale=Vector2.ONE*factor
	size=viewport/factor
	position=Vector2.ZERO
	queue_redraw()
func display(kind: String, ids_in: Array, sold_in: Array, run_items, souls: SoulEconomy) -> void:
	mode=kind
	_cards.clear()
	_close=Rect2()
	_refresh=Rect2()
	ids.assign(ids_in)
	sold=sold_in.duplicate()
	items=run_items
	wallet=souls
	_message=""
	_hover=-1
	show()
	queue_redraw()
func feedback(message: String) -> void:
	_message=message
	queue_redraw()
func _enabled(id: String) -> bool:
	return items!=null and items.eligible(id) and not sold.has(id) and (mode=="reward" or (wallet!=null and wallet.balance>=int(items.definition(id).price)))
# A recommendation is a factual continuation of the current build, not
# a guessed optimum. Never alter stock, prices, eligibility or reward RNG.
func _recommended(id: String) -> bool:
	if not _enabled(id):return false
	var d:Dictionary=items.definition(id)
	return int(d.rank)>1 and items.rank_of(d.series)==int(d.rank)-1

func _growth_states(d: Dictionary,enabled: bool) -> PackedInt32Array:
	return Icons.growth_states(d.series,items.rank_of(d.series),int(d.rank),enabled)

# Keep the compact shop/library gauge above the purchase button and the
# larger reward gauge in the existing reserved details area.
static func growth_rect(card: Rect2,reward: bool) -> Rect2:
	var x:=18.0 if reward else 122.0
	return Rect2(card.position+Vector2(x,258.0 if reward else 109.0),Vector2(minf(216.0,card.size.x-x-112.0),20.0 if reward else 16.0))

func _draw_growth(card: Rect2,d: Dictionary,enabled: bool) -> void:
	var states:=_growth_states(d,enabled)
	if states.is_empty():return
	var gauge:=growth_rect(card,mode=="reward")
	Icons.draw_growth(self,gauge,d.series,states,_font)
	var owned:=clampi(items.rank_of(d.series),0,states.size())
	var label: String="%d / %d"%[owned,states.size()]
	var ink:=Icons.functional_accent(d.series)
	if states.has(Icons.GROWTH_NEXT):
		label="%d → %d / %d"%[owned,owned+1,states.size()]
		ink=Icons.GROWTH_AMBER
	_line(Vector2(gauge.end.x+8.0,gauge.end.y-2.0),label,16,ink,maxf(1.0,card.end.x-gauge.end.x-24.0))

func _line(at: Vector2,value: String,px:=22,ink:=Color.WHITE,width:=-1.0) -> void:
	draw_string(_font,at,value,HORIZONTAL_ALIGNMENT_LEFT,width,px,ink)
func _button(r: Rect2,label: String,enabled:=true) -> void:
	Icons.plate(self,r,Color("#3c506b") if enabled else Color("#242b34"),Color("#657b96") if enabled else Color("#3a4555"),7)
	_line(r.position+Vector2(15,31),label,20,Color.WHITE if enabled else Color("#87919c"),r.size.x-24)
func _draw() -> void:
	if items==null or _font==null:return
	draw_rect(Rect2(Vector2.ZERO,size),Color("#10141d"))
	var frame:=Rect2((size-Vector2(1160,650))*.5,Vector2(1160,650))
	Icons.plate(self,frame,Color("#1b2230"),Color("#39475c"),16)
	var left:=frame.position.x+30
	var top:=frame.position.y
	var ink:=Color("#91b9fa") if mode=="reward" else Color("#e7be75")
	Icons.draw(self,Rect2(Vector2(left,top+22),Vector2(60,60)),"book" if mode=="reward" else "soul",ink)
	_line(Vector2(left+78,top+48),"전장의 전리품" if mode=="reward" else ("금서의 사서" if mode=="library" else "차원의 교역소"),32,Color("#edf1f6"))
	_line(Vector2(left+78,top+77),"보상 하나를 선택하세요." if mode=="reward" else ("보유 마법의 다음 단계 / 한 번 구매" if mode=="library" else "영혼 수집가  /  차원에서 가져온 물건"),20,Color("#aab4c2"))
	Icons.plate(self,Rect2(Vector2(left+850,top+26),Vector2(250,58)),Color("#162e30"),Color("#3d7773"),10)
	Icons.draw(self,Rect2(Vector2(left+860,top+34),Vector2(42,42)),"soul",Color("#91dfcf"))
	_line(Vector2(left+916,top+64),"영혼 %d" % (wallet.balance if wallet!=null else 0),25,Color("#91dfcf"),174)
	draw_line(Vector2(left,top+98),Vector2(left+1100,top+98),Color("#3c495c"))
	_cards.clear()
	var columns:=3 if mode=="reward" else 2
	var cw: float=(1100.0-(columns-1)*16.0)/columns
	var ch:=376.0 if mode=="reward" else 190.0
	for i in ids.size():
		var id:=ids[i]
		var d: Dictionary=items.definition(id)
		var r:=Rect2(Vector2(left+(i%columns)*(cw+16),top+114+floori(float(i)/columns)*(ch+12)),Vector2(cw,ch))
		_cards.append(r)
		var enabled:=_enabled(id)
		var accent:=Icons.functional_accent(d.series)
		var recommended:=_recommended(id)
		var recommend_ink:=Icons.GROWTH_AMBER
		if not enabled:accent=accent.lerp(Color("#728096"),.65)
		var hovered:=i==_hover and enabled
		Icons.plate(self,r,Color("#344359") if hovered else (Color("#273344") if enabled else Color("#202735")),recommend_ink if recommended else accent if hovered else Color("#47566e"),12)
		draw_rect(Rect2(r.position+Vector2(12,1),Vector2(r.size.x-24,3)),recommend_ink if recommended else accent)
		if mode=="reward":
			Icons.draw(self,Rect2(r.position+Vector2((cw-104)*.5,40),Vector2(104,104)),d.series,accent)
			_line(r.position+Vector2(18,29),"[%d]  %s" % [i+1,d.kind],19,accent,cw-36)
			_line(r.position+Vector2(18,190),d.name,24,Color("#f0e7d7"),cw-36)
			_line(r.position+Vector2(18,227),d.effect,20,Color("#c9d2df"),cw-36)
		else:
			Icons.draw(self,Rect2(r.position+Vector2(16,25),Vector2(90,90)),d.series,accent)
			_line(r.position+Vector2(122,30),"[%d]  %s" % [i+1,d.kind],18,accent,cw-140)
			_line(r.position+Vector2(122,66),d.name,24,Color("#f0e7d7"),cw-140)
			_line(r.position+Vector2(122,100),d.effect,20,Color("#c9d2df"),cw-140)
		_draw_growth(r,d,enabled)
		var label: String="선택하기" if mode=="reward" else ("품절" if sold.has(id) else ("%d 영혼  /  구매" % d.price if enabled else "%d 영혼  /  구매 불가" % d.price))
		_button(Rect2(r.position+Vector2(16,r.size.y-57),Vector2(r.size.x-32,44)),label,enabled)
	if ids.is_empty():_line(Vector2(left,top+180),"구매할 수 있는 아이템이 없습니다.",26)
	_close=Rect2(Vector2(left+810,top+568),Vector2(290,48))
	_button(_close,"건너뛰기" if mode=="reward" else "대화 닫기")
	_refresh=Rect2(Vector2(left,top+568),Vector2(300,48))
	if mode=="shop":_button(_refresh,"상품 새로고침 / 10 영혼",wallet!=null and wallet.balance>=10 and not items.candidates().is_empty())
	_line(Vector2(left,top+545),_message if not _message.is_empty() else "숫자키 또는 카드 클릭" if mode=="reward" else "품절된 상품은 다시 구매할 수 없습니다.",20,Color("#b8c8dd"))
func _input(event: InputEvent) -> void:
	if not visible:return
	if event is InputEventMouseMotion:
		var pos: Vector2=get_global_transform_with_canvas().affine_inverse()*event.position
		var index: int=-1
		for i in _cards.size():
			if _cards[i].has_point(pos):index=i;break
		if _hover!=index:
			_hover=index
			queue_redraw()
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode==KEY_ESCAPE:
			if mode!="reward":close_requested.emit()
			get_viewport().set_input_as_handled()
			return
		var i:=int(event.physical_keycode)-KEY_1
		if i>=0 and i<ids.size():
			option_requested.emit(ids[i])
			get_viewport().set_input_as_handled()
			return
	if event is InputEventMouseButton and event.pressed and event.button_index==MOUSE_BUTTON_LEFT:
		var point: Vector2=get_global_transform_with_canvas().affine_inverse()*event.position
		for i in _cards.size():
			if _cards[i].has_point(point):
				option_requested.emit(ids[i])
				get_viewport().set_input_as_handled()
				return
		if _close.has_point(point):close_requested.emit()
		elif mode=="shop" and _refresh.has_point(point):refresh_requested.emit()
		get_viewport().set_input_as_handled()

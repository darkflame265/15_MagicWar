extends Control
# Small reusable peaceful room. The source battlefield remains suspended;
# no combat actor, army, projectiles or native host are created here.
const Icons=preload("res://ui/upgrades/run_item_icons.gd")
const SIZE:=Vector2(1000,600)
const WALK:=300.0
const REACH:=85.0
const START:=Vector2(500,410)
const POINTS:={"merchant":Vector2(500,180),"librarian":Vector2(235,300),"gambler":Vector2(765,300),"exit":Vector2(500,530)}
const NAMES:={"merchant":"영혼 수집가","librarian":"금서의 사서","gambler":"운명의 도박사","exit":"다음 전투맵"}
const SYMBOLS:={"merchant":"soul","librarian":"book","gambler":"crown","exit":"beam"}
const INKS:={"merchant":Color("#e7be75"),"librarian":Color("#91b9fa"),"gambler":Color("#bd9be6"),"exit":Color("#78d4b9")}
signal interaction(id: String)
signal status_requested
var point:=START
var guests:Array[String]=[]
var blocked:=false
var confirm_gamble:=false
var message:=""
var wallet:SoulEconomy
var _font:Font
func _ready():
	process_mode=Node.PROCESS_MODE_ALWAYS
	mouse_filter=Control.MOUSE_FILTER_STOP
	var f:=SystemFont.new()
	f.font_names=PackedStringArray(["Malgun Gothic","Noto Sans CJK KR","Apple SD Gothic Neo"])
	_font=f
	get_viewport().size_changed.connect(_layout)
	_layout()
	hide()
func _layout():
	var viewport:=get_viewport_rect().size
	var factor:=maxf(.1,minf(viewport.x/SIZE.x,viewport.y/SIZE.y))
	scale=Vector2.ONE*factor
	size=SIZE
	position=(viewport-SIZE*factor)*.5
	queue_redraw()
func enter(npcs:Array, souls:SoulEconomy):
	point=START
	guests.assign(npcs)
	wallet=souls
	blocked=false
	confirm_gamble=false
	message="상인에게 다가가 G키로 대화하세요."
	show()
	queue_redraw()
func leave():
	hide()
	blocked=false
	confirm_gamble=false
	wallet=null
	guests.clear()
func feedback(value:String):
	message=value
	queue_redraw()
func nearby()->String:
	var best:=""
	var distance:=REACH*REACH
	var ids:Array[String]=["merchant","exit"]
	ids.append_array(guests)
	for id in ids:
		var p:Vector2=POINTS[id]
		var d:=point.distance_squared_to(p)
		if d<=distance:
			best=id
			distance=d
	return best
func move_in_room(direction:Vector2,delta:float):
	if blocked or not visible:return
	var before:=point
	point=(point+direction.limit_length(1.0)*WALK*delta).clamp(Vector2(55,130),Vector2(945,550))
	if before!=point:
		if nearby()!="gambler":confirm_gamble=false
		queue_redraw()
func _physics_process(delta:float):
	if not visible or blocked or not get_window().has_focus():return
	var dx:=int(Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT))-int(Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT))
	var dy:=int(Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN))-int(Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP))
	move_in_room(Vector2(dx,dy),delta)
func interact():
	if not visible or blocked:return
	var id:=nearby()
	if id.is_empty():feedback("NPC 또는 출구에 가까이 이동하세요.");return
	if id=="gambler":
		if confirm_gamble:
			interaction.emit("gamble_confirm")
		else:
			interaction.emit("gambler")
	else:interaction.emit(id)
func _input(event:InputEvent):
	if not visible or blocked:return
	if event is InputEventKey and event.pressed and not event.echo:
		match event.physical_keycode:
			KEY_G:interact()
			KEY_TAB:
				if not event.alt_pressed:status_requested.emit()
			KEY_ESCAPE:
				confirm_gamble=false
				feedback("다음 전투맵 출구에 접근해 G키를 누르세요.")
			_:return
		get_viewport().set_input_as_handled()
func _line(p:Vector2,s:String,px:int=22,color:Color=Color.WHITE,w:float=-1):
	draw_string(_font,p,s,HORIZONTAL_ALIGNMENT_LEFT,w,px,color)
func _draw():
	if _font==null:return
	# Cover full viewport including letterbox.
	var outer:=Rect2(-position/scale,get_viewport_rect().size/scale)
	draw_rect(outer,Color("#10141d"))
	Icons.plate(self,Rect2(16,16,968,568),Color("#1d2332"),Color("#5e557c"),16)
	_line(Vector2(38,60),"차원의 교역소",34,Color("#e7d7b7"))
	_line(Vector2(38,94),"전투 없음 · 군단은 다음 전장에 대기 중",20,Color("#aab4c2"))
	Icons.draw(self,Rect2(750,31,46,46),"soul",Color("#91dfcf"))
	_line(Vector2(807,63),"영혼 %d" % (wallet.balance if wallet!=null else 0),24,Color("#91dfcf"))
	draw_rect(Rect2(35,116,930,440),Color("#242b3c"))
	for x in range(50,960,64):draw_line(Vector2(x,116),Vector2(x,556),Color("#30384a"))
	for y in range(132,556,64):draw_line(Vector2(35,y),Vector2(965,y),Color("#30384a"))
	var ids:Array[String]=["merchant","exit"]
	ids.append_array(guests)
	for id in ids:
		var p:Vector2=POINTS[id]
		var ink:Color=INKS[id]
		var close:=nearby()==id
		draw_circle(p,REACH,Color(ink,.09 if close else .035))
		draw_arc(p,REACH,0,TAU,48,Color(ink,.85 if close else .25),2,true)
		Icons.draw(self,Rect2(p-Vector2(30,30),Vector2(60,60)),SYMBOLS[id],ink)
		var title:String=NAMES[id]
		var width:float=_font.get_string_size(title,HORIZONTAL_ALIGNMENT_LEFT,-1,22).x
		_line(p+Vector2(-width*.5,-43),title,22,ink)
		if close:_line(p+Vector2(-18,59),"[G]",20,ink)
	draw_circle(point,15,Color("#8ce3ce"))
	draw_arc(point,19,0,TAU,32,Color("#e4fff7"),2,true)
	_line(Vector2(40,579),message,19,Color("#e7d7b7"),920)

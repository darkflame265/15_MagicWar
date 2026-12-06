extends RefCounted
## Only authored book frames; no page tint or procedural spell overlay.
const PATH := "res://art/units/bosses/animation/lord_grimoire.webp"
const Library = preload("res://battlefield/encounters/lord_grimoire_library.gd")
const CELL := 256
var texture: Texture2D
var library := Library.new()
var selected: Texture2D
var selected_pattern := -1
var openness := 0.0
var last_draw_at := -INF
var page_clock := 0.0

func _init() -> void:
	if ResourceLoader.exists(PATH):
		var candidate := load(PATH) as Texture2D
		if candidate!=null and candidate.get_size()==Vector2(1024,1024):
			texture = candidate

func reset_visual() -> void:
	openness = 0.0
	page_clock = 0.0
	selected_pattern = -1
	selected = null
	last_draw_at = -INF

func advance_frame(now: float, active: bool, phase: int = 1, pattern: int = -1) -> int:
	var dt := clampf(now-last_draw_at,0.0,0.1) if is_finite(last_draw_at) else 0.0
	if now<last_draw_at:
		openness = 0.0
		page_clock = 0.0
		selected_pattern = -1
		selected = null
	last_draw_at = now
	# Preserve the outgoing book through closing. New spells select their own art.
	if active and (selected_pattern!=pattern or openness<=0.0):
		selected_pattern = pattern
		selected = library.get_book(pattern)
		page_clock = 0.0
	var previous := openness
	openness = move_toward(openness,1.0 if active else 0.0,dt/(0.32 if active else 0.40))
	if active:
		if openness<1.0:
			return mini(3,floori(openness*4.0))
		if previous>=1.0:
			page_clock += dt*(8.0 if phase==2 else 6.0)
		return 4+posmod(floori(page_clock),4 if selected!=null else 8)
	if openness>0.0001:
		return (8 if selected!=null else 12)+mini(3,floori((1.0-openness)*4.0))
	openness = 0.0
	selected_pattern = -1
	selected = null
	return 0

func draw(canvas: CanvasItem, center: Vector2, now: float, pattern: int, phase: int, aiming: bool, _progress: float, active: bool, release_age: float, _glow_texture: Texture2D) -> void:
	if texture==null:
		return
	var releasing := release_age>=0.0 and release_age<0.22
	var frame := advance_frame(now,aiming or active or releasing,phase,pattern)
	var art := selected if selected!=null else texture
	var p := center+Vector2(0,sin(now*(2.5 if phase==2 else 2.1))*3.0)
	# Larger cells reserve space for the authored aura, not a larger book.
	var cell := 384 if selected!=null else CELL
	var size := Vector2.ONE*(100.0 if selected!=null else 54.0)
	var source := Rect2(Vector2(frame%4,floori(frame/4.0))*cell,Vector2.ONE*cell)
	var dest := Rect2(p-size*0.5,size)
	canvas.draw_texture_rect_region(art,dest,source,Color.WHITE,false,true)

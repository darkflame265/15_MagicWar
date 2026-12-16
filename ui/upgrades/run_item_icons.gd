extends RefCounted
const Catalog=preload("res://player/run_items.gd")
const GROWTH_AMBER:=Color("#f2ba69")
const GROWTH_EMPTY:=0
const GROWTH_OWNED:=1
const GROWTH_NEXT:=2
# Hand-authored geometric placeholders. No generated art or external images.
const PATHS = {
	"play": '<path d="M21 10L52 32 21 54Z"/>',
	"settings": '<circle cx="32" cy="32" r="11"/><path d="M25 6h14l2 8 7 4 8-2 7 12-6 6v8l6 6-7 12-8-2-7 4-2 8H25l-2-8-7-4-8 2-7-12 6-6v-8l-6-6 7-12 8 2 7-4Z" transform="translate(4 1) scale(.87)"/>',
	"controls": '<path d="M18 18h28c9 0 14 10 15 24 1 9-5 12-11 7l-9-8H23l-9 8C8 54 2 51 3 42c1-14 6-24 15-24Z M18 25v14m-7-7h14m20-5h1m6 8h1"/>',
	"restart": '<path d="M12 24A22 22 0 1 1 12 42M12 9v15h15"/>',
	"quit": '<path d="M32 10H10v44h22M23 32h34m-12-12 12 12-12 12"/>',
	"monitor": '<path d="M5 9h54v36H5zM32 45v10M20 55h24"/>',
	"gauge": '<path d="M8 49a25 25 0 1 1 48 0H8zM32 32l15-13"/><circle cx="32" cy="32" r="3"/>',
	"move": '<path d="M32 5v54M5 32h54M24 13l8-8 8 8M13 24l-8 8 8 8M24 51l8 8 8-8M51 24l8 8-8 8"/>',
	"pause": '<path d="M19 10h8v44h-8zM37 10h8v44h-8z"/>',
	"mouse": '<rect x="17" y="6" width="30" height="52" rx="15"/><path d="M17 27h30M32 6v21"/>',
	"hp": '<path d="M32 54L9 31C-1 13 20 4 32 19C44 4 65 13 55 31Z"/>',
	"mana": '<path d="M32 6C25 19 12 30 12 41a20 20 0 0 0 40 0C52 30 39 19 32 6Z"/>',
	"sword": '<path d="M12 53l9-9M12 36l16 16M20 44L48 8l9-1-1 9-28 36"/>',
	"shield": '<path d="M10 12L32 5l22 7v20c0 12-12 22-22 27-10-5-22-15-22-27Z"/>',
	"gem": '<path d="M7 23L18 9h28l11 14-25 32Z M7 23h50M18 9l14 46L46 9"/>',
	"bolt": '<path d="M12 50L42 20M20 55L50 25M42 8l13 13-13 13-13-13Z"/>',
	"flame": '<path d="M32 5C46 24 55 31 53 44a21 21 0 0 1-42 0C9 31 22 27 22 15l10 12Z"/>',

	"beam": '<path d="M13 47 L49 11 M17 51 L53 15 M27 36 L44 19"/><path d="M12 15v12m-6-6h12M46 43v14m-7-7h14"/>',
	"shell": '<circle cx="32" cy="33" r="13"/><path d="M32 20l6-9 8 3 M20 46l-9 9 M44 46l9 9 M16 33H6 M48 33h10 M32 49v10"/><circle cx="29" cy="30" r="3" fill="currentColor"/>',
	"circles": '<circle cx="22" cy="32" r="15"/><circle cx="42" cy="32" r="15"/><path d="M32 8v48M8 32h48"/>',
	"speed": '<path d="M7 20h22M7 32h15M7 44h22M30 15l17 17-17 17M42 15l17 17-17 17"/>',
	"tracking": '<circle cx="32" cy="32" r="20"/><circle cx="32" cy="32" r="7"/><path d="M32 4v16m0 24v16M4 32h16m24 0h16"/>',
	"ricochet": '<path d="M9 49l16-31 14 24 16-29 M45 13h10v10"/><circle cx="9" cy="49" r="4"/><circle cx="25" cy="18" r="4"/><circle cx="39" cy="42" r="4"/>',
	"slow": '<path d="M32 5v54M8 18l48 28M8 46l48-28M23 12l9 8 9-8M23 52l9-8 9 8M11 28l12-1-4-11M45 48l-4-11 12-1M11 36l12 1-4 11M45 16l-4 11 12 1"/>',
	"health": '<circle cx="32" cy="38" r="18"/><path d="M21 21l11-14 11 14-11 11zM26 20l6-7 6 7"/>',
	"flight": '<path d="M11 54C13 24 29 9 56 8c-2 27-18 43-45 46zM11 54L45 19M22 40l-2-12m13 1 12 2"/>',
	"lightning": '<path d="M35 5L13 36h18l-2 23 23-34H34z"/>',
	"crown": '<path d="M8 19l13 14 11-22 11 22 13-14-6 34H14zM14 45h36"/><circle cx="8" cy="15" r="3"/><circle cx="32" cy="7" r="3"/><circle cx="56" cy="15" r="3"/>',
	"soul": '<path d="M32 5C39 19 50 25 50 40a18 18 0 0 1-36 0C14 28 23 24 22 15c6 2 10 8 10 12z"/><path d="M32 35c-8 8-5 16 0 16s8-8 0-16z"/>',
	"book": '<path d="M8 12h17l7 5 7-5h17v40H39l-7 4-7-4H8zM32 17v39M14 23h10m-10 10h10m16-10h10m-10 10h10"/>',
	"bow": '<path d="M14 6Q57 32 14 58L23 32Z M7 32h47m-9-7 9 7-9 7"/>',
	"heal": '<path d="M25 9h14v16h16v14H39v16H25V39H9V25h16z"/>',
	"raise": '<path d="M13 54h38M20 46V29a12 12 0 0 1 24 0v17M32 5v19m-8-8 8 8 8-8M26 35h12"/>',
	"charge": '<path d="M5 21h21M5 32h15M5 43h21M32 10l25 22-25 22 7-22z"/>',
	"giant": '<path d="M9 39V21l7-7 7 7v-9l7-5 7 5v9l7-7 10 8v18L40 56H24z"/>',
	"army": '<path d="M32 7c-14 0-23 10-23 23 0 9 5 15 12 17v10h22V47c7-2 12-8 12-17C55 17 46 7 32 7zM26 48v9m12-9v9M28 41l4-5 4 5z"/><circle cx="22" cy="29" r="6"/><circle cx="42" cy="29" r="6"/>',
}
static var _cache: Dictionary={}
static func accent(kind: String) -> Color:
	match kind:
		"마법서":return Color("#91b9fa")
		"보물":return Color("#78d4b9")
		"유물":return Color("#e7be75")
	return Color("#b9b6d3")
# Functional palette is separate from faction colors and item rarity.
static func functional_accent(series: String) -> Color:
	match series:
		"sword", "charge", "giant", "flame":return Color("#ec9b83")
		"shield", "auto_shield":return Color("#83b8f5")
		"hp", "heal", "health":return Color("#8bd7a4")
		"raise", "army", "crown", "soul":return Color("#77d6c2")
		"bow", "tracking":return Color("#e6c986")
		"speed", "flight", "move":return Color("#8bd5ef")
		"play", "gauge":return Color("#8bd7a4")
		"settings", "monitor":return Color("#91b9fa")
		"controls", "mouse":return Color("#e6c986")
		"restart":return Color("#e7b478")
		"quit":return Color("#e88b96")
		"book":return Color("#c5acf2")
		"beam", "shell", "circles", "bolt", "mana", "ricochet", "lightning", "slow":return Color("#c5acf2")
	return Color("#b9b6d3")

static func role_icon(role: int, undead: bool) -> String:
	match role:
		BattalionBattle.Role.SHIELD:return "shield"
		BattalionBattle.Role.RANGED:return "bow"
		BattalionBattle.Role.MAGE:return "bolt"
		BattalionBattle.Role.CLERIC:return "raise" if undead else "heal"
		BattalionBattle.Role.KNIGHT:return "charge"
		BattalionBattle.Role.GIANT_SKELETON:return "giant"
		BattalionBattle.Role.WARRIOR:return "sword"
		BattalionBattle.Role.SKELETON:return "army" if undead else "sword"
	return "book"

# The catalog determines whether a family actually has multiple ranks.
# Owned is authoritative; a preview never fills a slot before acquisition.
static func growth_states(series: String, owned: int, offered:=0, available:=false) -> PackedInt32Array:
	var states:=PackedInt32Array()
	if not Catalog.SERIES.has(series):return states
	var count: int=Catalog.SERIES[series].size()-1
	if count<=1:return states
	owned=clampi(owned,0,count)
	states.resize(count)
	for i in count:
		states[i]=GROWTH_OWNED if i<owned else GROWTH_NEXT if available and offered==owned+1 and i+1==offered else GROWTH_EMPTY
	return states

static func growth_cells(frame: Rect2,count: int) -> Array[Rect2]:
	var cells:Array[Rect2]=[]
	if count<=0 or not frame.has_area():return cells
	var gap:=minf(5.0,frame.size.x/(count*3.0))
	var width: float=(frame.size.x-gap*(count-1))/count
	for i in count:
		cells.append(Rect2(frame.position+Vector2(i*(width+gap),0),Vector2(width,frame.size.y)))
	return cells

static func draw_growth(canvas: CanvasItem,frame: Rect2,series: String,states: PackedInt32Array,font: Font=null) -> void:
	var cells:=growth_cells(frame,states.size())
	var ink:=functional_accent(series)
	var roman:=["I","II","III","IV"]
	for i in cells.size():
		var r:=cells[i]
		var state:=states[i]
		var fill:=ink if state==GROWTH_OWNED else Color("#403529") if state==GROWTH_NEXT else Color("#343d4e")
		var border:=ink if state==GROWTH_OWNED else GROWTH_AMBER if state==GROWTH_NEXT else Color("#566075")
		canvas.draw_rect(r,fill)
		canvas.draw_rect(r,border,false,2.0 if state==GROWTH_NEXT else 1.0)
		if font!=null and r.size.y>=14.0 and r.size.x>=18.0:
			var fs:=mini(12,floori(r.size.y-3.0))
			var label: String=roman[i] if i<roman.size() else str(i+1)
			var text_ink:=Color("#18202e") if state==GROWTH_OWNED else GROWTH_AMBER if state==GROWTH_NEXT else Color("#a6b1c5")
			canvas.draw_string(font,r.position+Vector2(0,(r.size.y+fs)*0.5-2.0),label,HORIZONTAL_ALIGNMENT_CENTER,r.size.x,fs,text_ink)

static func texture(series: String) -> Texture2D:
	var key:="shield" if series=="auto_shield" else series if PATHS.has(series) else "book"
	if not _cache.has(key):
		var path: String=PATHS[key].replace("currentColor","#ffffff")
		var svg: String='<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 64 64" width="96" height="96"><g fill="none" stroke="#ffffff" stroke-width="3.2" stroke-linecap="round" stroke-linejoin="round">'+path+'</g></svg>'
		var image:=Image.new()
		if image.load_svg_from_string(svg)==OK:
			_cache[key]=ImageTexture.create_from_image(image)
		else:return null
	return _cache[key]
static func draw(canvas: CanvasItem,frame: Rect2,series: String,ink: Color) -> void:
	canvas.draw_rect(frame,Color(ink.r*.13,ink.g*.13,ink.b*.13))
	canvas.draw_rect(frame,Color(ink,.55),false,1.5)
	var tex:=texture(series)
	if tex!=null:canvas.draw_texture_rect(tex,frame.grow(-frame.size.x*.17),false,ink)
static func plate(canvas: CanvasItem,frame: Rect2,fill: Color,border: Color,radius:=10) -> void:
	var style:=StyleBoxFlat.new()
	style.bg_color=fill
	style.border_color=border
	style.set_border_width_all(1)
	style.set_corner_radius_all(radius)
	canvas.draw_style_box(style,frame)

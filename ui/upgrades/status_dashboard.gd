extends RefCounted
# Read-only retained dashboard. No input, preview viewport or frame-time scans.
const Icons=preload("res://ui/upgrades/run_item_icons.gd")
const PAPER:=Color("#edf0f5")
const MUTED:=Color("#a6b1c5")
const BLUE:=Color("#91b9fa")
const MINT:=Color("#78d4b9")
const GOLD:=Color("#e7be75")
const ROLES=[BattalionBattle.Role.SKELETON,BattalionBattle.Role.RANGED,BattalionBattle.Role.SHIELD,BattalionBattle.Role.MAGE,BattalionBattle.Role.CLERIC,BattalionBattle.Role.KNIGHT,BattalionBattle.Role.GIANT_SKELETON,BattalionBattle.Role.WARRIOR]
const NAMES=["스켈레톤","궁수","방패병","마법병","사제","기사","거대 스켈레톤","스켈레톤 전사"]
const ATLAS=[SkeletonPose.ATLAS,TroopPose.SKELETON_ARCHER_ATLAS,TroopPose.SKELETON_SHIELD_ATLAS,TroopPose.SKELETON_MAGE_ATLAS,TroopPose.SKELETON_CLERIC_ATLAS,KnightPose.ATLAS,GiantSkeletonPose.ATLAS,SkeletonPose.WARRIOR_ATLAS]
const REGIONS=[Rect2(Vector2.ZERO,SkeletonPose.CELL),Rect2(Vector2(0,TroopPose.ARCHER_IDLE_ROW)*TroopPose.DIRECTIONAL_CELL,TroopPose.DIRECTIONAL_CELL),Rect2(Vector2.ZERO,TroopPose.DIRECTIONAL_CELL),Rect2(Vector2.ZERO,TroopPose.DIRECTIONAL_CELL),Rect2(Vector2.ZERO,TroopPose.DIRECTIONAL_CELL),Rect2(Vector2.ZERO,KnightPose.CELL),GiantSkeletonPose.PORTRAIT,Rect2(Vector2.ZERO,SkeletonPose.WARRIOR_CELL)]
var snapshot:Dictionary={}
var refresh_count:=0
var draw_count:=0
var _styles:Dictionary={}

static func cards(items)->Dictionary:
	var result:Dictionary={"books":[],"items":[],"relics":[]}
	if items==null:return result
	for family in ["beam","shell","circles","speed"]:
		var rank:int=items.rank_of(family)
		if rank>0:
			var d:Dictionary=items.definition("%s_%d"%[family,rank])
			if not d.is_empty():
				d.name=items.SERIES[family][0]+" "+["I","II","III","IV"][rank-1]
				result.books.append(d)
	for id in ["tracking","ricochet","slow","health","flight","lightning","crown"]:
		if not items.owned.has(id):continue
		var d:Dictionary=items.definition(id)
		var key:String="books" if d.kind=="마법서" else "relics" if d.kind=="유물" else "items"
		result[key].append(d)
	return result

static func weapon_info(w:BattleWeapons)->Dictionary:
	var v:=w.volley
	var result:Dictionary={"name":["관통 레이저","비전 연사","부채꼴 화염"][w.selected],"icon":"beam","detail":"","damage":"","rate":"","speed":(v.cast_speed-1.0)*100.0}
	if w.selected==BattleWeapons.Weapon.LASER:
		result.damage="%.0f / 타격"%BattleWeapons.LASER_DAMAGE[0]
		result.detail="직선 관통"
	elif w.selected==BattleWeapons.Weapon.FLAME:
		result.icon="flame"
		result.damage="%.0f / 타격"%(5.0 if w.growth.evolution==BattleGrowth.Card.FOCUSED_FLAME else BattleWeapons.FLAME_DAMAGE)
		result.detail="부채꼴 범위 공격"
	else:
		var b:=v.beam_rank
		var s:=v.shell_rank
		if b>0:
			result.detail=["","섬광 빔","맥동 빔","회전 빔","초과 빔"][b]
			result.damage="%.0f × 최대 %d회"%[ArcaneBeam.DAMAGE_PER_TICK[b],ArcaneBeam.TICK_COUNTS[b]]
		elif s>0:
			result.icon="shell"
			result.detail=["","응집 포탄","파열 포탄","성운 포탄","쌍성 파열"][s]
			result.damage="직격 %.0f / 폭발 %.0f"%[ArcaneShell.DIRECT[s],ArcaneShell.SPLASH[s]]
			result.detail+=" · 반경 %.0f"%ArcaneShell.RADII[s]
		else:
			result.icon="bolt"
			result.damage="%.0f / 마법탄"%BattleWeapons.VOLLEY_BOLT_DAMAGE
			result.detail="기본 마법탄"
		result.detail+=" · "+["단일","이중","사중","전방위","성좌 개방"][v.rank]
	if w.selected==BattleWeapons.Weapon.VOLLEY and v.rank==ArcaneVolley.CONSTELLATION:
		result.rate="약 %.1f회/초"%(v.cast_speed/((ArcaneVolley.CONSTELLATION_MIN_GAP+ArcaneVolley.CONSTELLATION_MAX_GAP)*.5))
	else:
		result.rate="%.1f회/초"%(1.0/maxf(.001,w.attack_interval()))
	return result

func capture(a,army_rows:Array)->void:
	var w:BattleWeapons=a.weapons
	var v:=w.volley
	var data:=cards(a.run_items)
	var live:=0
	var dead:=0
	var reserve:=0
	for row in army_rows:
		live+=int(row.live)
		dead+=int(row.dead)
		reserve+=int(row.reserve)
	snapshot={"location":a.upgrade_menu.army_location,"souls":a._souls.balance if a._souls!=null else 0,
		"hp":a.player_hp,"hp_max":a.player_target.max_hp,"mp":a.barriers.mana[0],"mp_max":BarrierSystem.MAX_MANA,
		"move":a.FLIGHT_SPEED,"flight":a.responsive_flight,"weapon":weapon_info(w),"slot":w.selected+1,
		"books":data.books,"items":data.items,"relics":data.relics,"owned":a.run_items.owned.size(),
		"army":army_rows.duplicate(true),"live":live,"dead":dead,"reserve":reserve,
		"chance":a.upgrade_menu.recruitment_probability_lines()[0],
		"tracking":v.auto_tracking,"ricochet":v.ricochet,"slow":v.slow_sigil,
		"skills":[["shield","원형 방패","유지 중 마나 소모"],["lightning","Q · "+("뇌전 결계" if a.lightning_field_enabled else "번개"),"%.0f초"% (BattleSpells.FIELD_COOLDOWN if a.lightning_field_enabled else BattleSpells.COOLDOWNS[1])],["army","E · 사자 소생","반경 %.0f / %.0f초"%[BattleSpells.RESURRECTION_RADIUS,BattleSpells.COOLDOWNS[2]]],["flight","F · 순간이동","%.0f초"%BattleSpells.COOLDOWNS[3]]]}
	refresh_count+=1

static func layout(panel:Rect2)->Dictionary:
	# The parent scales to a minimum 1920x1080 logical canvas. Extra
	# widescreen space is used symmetrically; no clipping or scrolling.
	var w:=minf(panel.size.x-80,2200)
	var x:=panel.get_center().x-w*.5
	var y:=maxf(20.0,(panel.size.y-1040)*.5)
	var left:=w*.285
	var mid:=w*.40
	var right:=w-left-mid-32
	return {"header":Rect2(x,y,w,84),"stats":Rect2(x,y+100,left,290),"weapon":Rect2(x,y+406,left,394),
		"books":Rect2(x+left+16,y+100,mid,700),"items":Rect2(x+left+mid+32,y+100,right,414),
		"relics":Rect2(x+left+mid+32,y+530,right,270),"army":Rect2(x,y+816,w,178),
		"footer":Rect2(x,y+1004,w,32)}

static func card_rects(frame:Rect2,count:int)->Array[Rect2]:
	var rows:Array[Rect2]=[]
	var h:=minf(100.0,(frame.size.y-72.0-maxi(0,count-1)*8.0)/maxi(1,count))
	for i in count:rows.append(Rect2(frame.position+Vector2(16,60+i*(h+8)),Vector2(frame.size.x-32,h)))
	return rows

func plate(c:CanvasItem,r:Rect2,fill:Color,border:Color,radius:=10)->void:
	var key: Array=[fill,border,radius]
	if not _styles.has(key):
		var s:=StyleBoxFlat.new()
		s.bg_color=fill
		s.border_color=border
		s.set_border_width_all(1)
		s.set_corner_radius_all(radius)
		_styles[key]=s
	c.draw_style_box(_styles[key],r)

func txt(c:CanvasItem,font:Font,p:Vector2,value:String,width:float,fs:int,ink:=PAPER,align:=HORIZONTAL_ALIGNMENT_LEFT)->void:
	# Measure once per retained draw, keep all labels visible.
	var actual:=fs
	while actual>16 and font.get_string_size(value,HORIZONTAL_ALIGNMENT_LEFT,-1,actual).x>width:actual-=1
	c.draw_string(font,p,value,align,width,actual,ink)

func section(c:CanvasItem,f:Font,r:Rect2,title:String,id:String,ink:Color)->void:
	plate(c,r,Color("#1a202d"),Color("#394355"))
	Icons.draw(c,Rect2(r.position+Vector2(16,12),Vector2(36,36)),id,ink)
	txt(c,f,r.position+Vector2(64,39),title,r.size.x-80,25,ink)
	c.draw_line(r.position+Vector2(16,53),Vector2(r.end.x-16,r.position.y+53),Color("#394355"))

func line(c:CanvasItem,f:Font,r:Rect2,id:String,label:String,value:String,ink:=PAPER)->void:
	Icons.draw(c,Rect2(r.position,Vector2(28,28)),id,ink)
	txt(c,f,r.position+Vector2(38,22),label,r.size.x*.40,19,MUTED)
	txt(c,f,r.position+Vector2(r.size.x*.48,22),value,r.size.x*.52,22,ink,HORIZONTAL_ALIGNMENT_RIGHT)

func meter(c:CanvasItem,f:Font,r:Rect2,id:String,label:String,value:float,maximum:float,ink:Color)->void:
	line(c,f,r,id,label,"%.0f / %.0f"%[value,maximum],ink)
	var track:=Rect2(r.position+Vector2(38,33),Vector2(r.size.x-38,7))
	c.draw_rect(track,Color("#30394a"))
	c.draw_rect(Rect2(track.position,Vector2(track.size.x*clampf(value/maxf(1,maximum),0,1),7)),ink)

func item_group(c:CanvasItem,f:Font,r:Rect2,entries:Array,heading:String,id:String,ink:Color)->void:
	section(c,f,r,heading+"  "+str(entries.size()),id,ink)
	if entries.is_empty():
		txt(c,f,r.position+Vector2(24,94),"아직 획득한 항목이 없습니다.",r.size.x-48,22,MUTED)
		return
	var rects:=card_rects(r,entries.size())
	for i in entries.size():
		var d:Dictionary=entries[i]
		var b:=rects[i]
		plate(c,b,Color("#242d3d"),Color(ink,.40),8)
		var side:=minf(60,b.size.y-20)
		Icons.draw(c,Rect2(b.position+Vector2(12,(b.size.y-side)*.5),Vector2.ONE*side),d.series,ink)
		var p:=b.position+Vector2(side+24,30)
		txt(c,f,p,d.name,b.size.x-side-38,23)
		txt(c,f,p+Vector2(0,28),d.effect,b.size.x-side-38,20,MUTED)
		if d.series in ["beam","shell","circles","speed"]:
			for j in 4:
				c.draw_rect(Rect2(p+Vector2(j*28,39),Vector2(23,5)),ink if j<int(d.rank) else Color("#3b4557"))

func draw(c:CanvasItem,f:Font,panel:Rect2)->void:
	draw_count+=1
	c.draw_rect(panel,Color("#10141e"))
	if snapshot.is_empty():return
	var s:=snapshot
	var g:=layout(panel)
	var h:Rect2=g.header
	plate(c,h,Color("#1e2636"),Color("#49556b"))
	Icons.draw(c,Rect2(h.position+Vector2(14,12),Vector2(60,60)),"army",Color("#b9b6d3"))
	txt(c,f,h.position+Vector2(90,35),"강령술사 상태창",h.size.x-400,32)
	txt(c,f,h.position+Vector2(92,64),s.location,h.size.x-400,20,MUTED)
	Icons.draw(c,Rect2(Vector2(h.end.x-250,h.position.y+16),Vector2(48,48)),"soul",MINT)
	txt(c,f,Vector2(h.end.x-186,h.position.y+51),"영혼 %d"%s.souls,168,27,MINT,HORIZONTAL_ALIGNMENT_RIGHT)
	var r:Rect2=g.stats
	section(c,f,r,"플레이어 능력치","hp",Color("#e8a1ac"))
	var inner:=r.size.x-36
	meter(c,f,Rect2(r.position+Vector2(18,64),Vector2(inner,42)),"hp","체력",s.hp,s.hp_max,Color("#e8a1ac"))
	meter(c,f,Rect2(r.position+Vector2(18,116),Vector2(inner,42)),"mana","마나",s.mp,s.mp_max,Color("#83c5ef"))
	line(c,f,Rect2(r.position+Vector2(18,172),Vector2(inner,32)),"sword","기본 피해",s.weapon.damage)
	line(c,f,Rect2(r.position+Vector2(18,210),Vector2(inner,32)),"speed","공격 빈도",s.weapon.rate)
	line(c,f,Rect2(r.position+Vector2(18,248),Vector2(inner,32)),"flight","이동 속도","%.0f px/s"%s.move)
	r=g.weapon
	section(c,f,r,"현재 무기 · 스킬","sword",BLUE)
	plate(c,Rect2(r.position+Vector2(16,63),Vector2(r.size.x-32,94)),Color("#29354d"),Color("#536f9b"))
	Icons.draw(c,Rect2(r.position+Vector2(26,76),Vector2(64,64)),s.weapon.icon,BLUE)
	txt(c,f,r.position+Vector2(104,98),"%d · %s"%[s.slot,s.weapon.name],r.size.x-126,25)
	txt(c,f,r.position+Vector2(104,129),s.weapon.detail,r.size.x-126,20,MUTED)
	var effects:="추적 %s  ·  반향 %s  ·  감속 %s"%["ON" if s.tracking else "OFF","ON" if s.ricochet else "OFF","ON" if s.slow else "OFF"]
	txt(c,f,r.position+Vector2(18,186),effects,r.size.x-36,19,BLUE)
	txt(c,f,r.position+Vector2(18,212),"영창 +%.0f%%  ·  이동 %s"%[s.weapon.speed,"즉응" if s.flight else "기본"],r.size.x-36,19,MUTED)
	for i in s.skills.size():
		var sk:Array=s.skills[i]
		line(c,f,Rect2(r.position+Vector2(18,231+i*36),Vector2(r.size.x-36,30)),sk[0],sk[1],sk[2],BLUE)
	item_group(c,f,g.books,s.books,"마법서","book",BLUE)
	item_group(c,f,g.items,s.items,"장착 아이템","gem",MINT)
	item_group(c,f,g.relics,s.relics,"장착 유물","crown",GOLD)
	r=g.army
	section(c,f,r,"군단 현황","army",MINT)
	txt(c,f,r.position+Vector2(240,39),"전체 %d   ·   전장 생존 %d   ·   전사 %d   ·   예비 %d"%[s.live+s.dead+s.reserve,s.live,s.dead,s.reserve],r.size.x-660,22)
	txt(c,f,Vector2(r.end.x-380,r.position.y+39),s.chance,350,22,MINT,HORIZONTAL_ALIGNMENT_RIGHT)
	var cw:=(r.size.x-32-(ROLES.size()-1)*8)/float(ROLES.size())
	for i in ROLES.size():
		var row:Dictionary=s.army[i]
		var b:=Rect2(r.position+Vector2(16+i*(cw+8),64),Vector2(cw,100))
		plate(c,b,Color("#24313d"),Color("#415a62"),8)
		c.draw_texture_rect_region(ATLAS[i],Rect2(b.position+Vector2(5,13),Vector2(72,72)),REGIONS[i],Color.WHITE if row.live+row.reserve>0 else Color(.7,.7,.7,.55))
		txt(c,f,b.position+Vector2(80,28),NAMES[i],cw-90,20)
		txt(c,f,b.position+Vector2(80,56),"%d / %d"%[row.live,row.live+row.dead+row.reserve],cw-90,24,MINT)
		txt(c,f,b.position+Vector2(80,81),"전사 %d · 예비 %d"%[row.dead,row.reserve],cw-90,17,MUTED)
	r=g.footer
	txt(c,f,r.position+Vector2(0,23),"TAB / ESC  전장으로 돌아가기",r.size.x,20,MUTED,HORIZONTAL_ALIGNMENT_CENTER)

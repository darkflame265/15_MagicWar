extends RefCounted
# Read-only retained dashboard. No input, preview viewport or frame-time scans.
const Icons=preload("res://ui/upgrades/run_item_icons.gd")
const Codex=preload("res://ui/upgrades/unit_codex.gd")
const InspectionView=preload("res://ui/combat/unit_inspection_view.gd")
const PAPER:=Color("#edf0f5")
const MUTED:=Color("#a6b1c5")
const BLUE:=Color("#91b9fa")
const MINT:=Color("#78d4b9")
const GOLD:=Color("#e7be75")
const ROLES=Codex.ORDER
const NAMES=Codex.NAMES
const PAGE_SIZE:=8
var snapshot:Dictionary={}
var refresh_count:=0
var draw_count:=0
var _styles:Dictionary={}
var army_page:=0
var selected_unit:=-1
var hover_unit:=-1
var hover_close:=false
var return_to_pause:=false

func reset_codex()->void:
	army_page=0
	selected_unit=-1
	hover_unit=-1
	hover_close=false

static func army_card_rect(panel:Rect2,index:int)->Rect2:
	var r:Rect2=layout(panel).army
	var slots:=mini(PAGE_SIZE,ROLES.size())
	var nav:=104 if ROLES.size()>PAGE_SIZE else 0
	var cw:=(r.size.x-32-nav-(slots-1)*8)/float(slots)
	return Rect2(r.position+Vector2(16+(index%PAGE_SIZE)*(cw+8),64),Vector2(cw,100))

static func army_page_count()->int:
	return maxi(1,ceili(float(ROLES.size())/PAGE_SIZE))

static func page_rect(panel:Rect2,direction:int)->Rect2:
	var r:Rect2=layout(panel).army
	return Rect2(r.end-Vector2(112.0 if direction<0 else 62.0,64.0),Vector2(42,42))

static func detail_rect(panel:Rect2)->Rect2:
	var extent:=Vector2(minf(panel.size.x-80,1420),minf(panel.size.y-80,800))
	return Rect2(panel.get_center()-extent*.5,extent)

static func close_rect(panel:Rect2)->Rect2:
	var d:=detail_rect(panel)
	return Rect2(d.end-Vector2(64,d.size.y-18),Vector2(46,46))

func unit_at(point:Vector2,panel:Rect2)->int:
	for i in range(army_page*PAGE_SIZE,mini(ROLES.size(),(army_page+1)*PAGE_SIZE)):
		if army_card_rect(panel,i).has_point(point):return i
	return -1

func select_at(point:Vector2,panel:Rect2)->bool:
	if selected_unit>=0:
		if close_rect(panel).has_point(point) or not detail_rect(panel).has_point(point):
			selected_unit=-1
			hover_close=false
			return true
		return false
	if army_page_count()>1:
		for direction in [-1,1]:
			if page_rect(panel,direction).has_point(point):
				army_page=clampi(army_page+direction,0,army_page_count()-1)
				hover_unit=-1
				return true
	var i:=unit_at(point,panel)
	if i<0 or snapshot.is_empty():return false
	selected_unit=i
	hover_unit=-1
	return true

func hover_at(point:Vector2,panel:Rect2)->bool:
	var next:=unit_at(point,panel) if selected_unit<0 else -1
	var close_hover:=selected_unit>=0 and close_rect(panel).has_point(point)
	if next==hover_unit and close_hover==hover_close:return false
	hover_unit=next
	hover_close=close_hover
	return true

func dismiss_detail()->bool:
	if selected_unit<0:return false
	selected_unit=-1
	hover_close=false
	return true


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

func capture(a,army_rows:Array,ranks:Dictionary={})->void:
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
		"army":Codex.capture(a.battle,army_rows,a._recruitment_history,ranks),"live":live,"dead":dead,"reserve":reserve,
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
		var feature_ink:=Icons.functional_accent(d.series)
		plate(c,b,Color("#242d3d"),Color(feature_ink,.40),8)
		var side:=minf(60,b.size.y-20)
		Icons.draw(c,Rect2(b.position+Vector2(12,(b.size.y-side)*.5),Vector2.ONE*side),d.series,feature_ink)
		var p:=b.position+Vector2(side+24,30)
		txt(c,f,p,d.name,b.size.x-side-38,23)
		txt(c,f,p+Vector2(0,28),d.effect,b.size.x-side-38,20,MUTED)
		var states:=Icons.growth_states(d.series,int(d.rank))
		if not states.is_empty():
			Icons.draw_growth(c,Rect2(p+Vector2(0,39),Vector2(minf(216.0,b.size.x-side-38),10)),d.series,states)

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
	txt(c,f,r.position+Vector2(240,39),"보유 %d   ·   전장 %d   ·   예비 %d   ·   전사 %d"%[s.live+s.reserve,s.live,s.reserve,s.dead],r.size.x-660,22)
	txt(c,f,Vector2(r.end.x-380,r.position.y+39),s.chance,350,22,MINT,HORIZONTAL_ALIGNMENT_RIGHT)
	for i in range(army_page*PAGE_SIZE,mini(ROLES.size(),(army_page+1)*PAGE_SIZE)):
		var row:Dictionary=s.army[i]
		var b:=army_card_rect(panel,i)
		var active:=hover_unit==i
		var icon_key:=Icons.role_icon(ROLES[i],true)
		var role_ink:=Icons.functional_accent(icon_key) if row.discovered else MUTED
		plate(c,b,Color("#304353") if active else Color("#24313d"),role_ink if active else Color(role_ink,.48),8)
		if row.discovered:c.draw_rect(Rect2(b.position+Vector2(6,1),Vector2(b.size.x-12,3)),role_ink)
		var sprite:Array=Codex.portrait(i,false)
		var tint:=Color.WHITE if row.owned>0 else Color(.7,.7,.7,.70) if row.discovered else Color(.13,.18,.23,.85)
		c.draw_texture_rect_region(sprite[0],Rect2(b.position+Vector2(5,13),Vector2(72,72)),sprite[1],tint)
		if row.discovered:Icons.draw(c,Rect2(b.position+Vector2(5,73),Vector2(21,21)),icon_key,role_ink)
		txt(c,f,b.position+Vector2(80,30),NAMES[i] if row.discovered else "미발견",b.size.x-90,20,role_ink)
		txt(c,f,b.position+Vector2(80,60),"%d기 보유"%row.owned if row.discovered else "???",b.size.x-90,25,MINT if row.owned>0 else MUTED)
		txt(c,f,b.position+Vector2(80,83),"상세 보기  ›" if row.discovered else "도감 잠금",b.size.x-90,16,MINT if active else MUTED)
	if army_page_count()>1:
		txt(c,f,Vector2(r.end.x-112,r.position.y+86),"%d / %d"%[army_page+1,army_page_count()],92,18,MUTED,HORIZONTAL_ALIGNMENT_CENTER)
		for direction in [-1,1]:
			var arrow:=page_rect(panel,direction)
			plate(c,arrow,Color("#293341"),Color("#61717e"),8)
			txt(c,f,arrow.position+Vector2(0,29),"‹" if direction<0 else "›",arrow.size.x,26,MINT,HORIZONTAL_ALIGNMENT_CENTER)
	r=g.footer
	txt(c,f,r.position+Vector2(0,23),"유닛 클릭: 군단 도감    ·    TAB / ESC: "+("일시정지 메뉴로 돌아가기" if return_to_pause else "전장으로 돌아가기"),r.size.x,20,MUTED,HORIZONTAL_ALIGNMENT_CENTER)
	if selected_unit>=0:
		draw_codex(c,f,panel)

func draw_codex(c:CanvasItem,f:Font,panel:Rect2)->void:
	c.draw_rect(panel,Color("#090c14",.82))
	var d:=detail_rect(panel)
	var row:Dictionary=snapshot.army[selected_unit]
	plate(c,d,Color("#161d29"),Color("#70818c"),14)
	Icons.draw(c,Rect2(d.position+Vector2(24,22),Vector2(44,44)),"army",MINT)
	txt(c,f,d.position+Vector2(80,48),"군단 도감  /  "+(NAMES[selected_unit] if row.discovered else "미발견 유닛"),d.size.x-170,30,MINT)
	txt(c,f,d.position+Vector2(80,76),"병과 능력치 · 일시 강화 제외",d.size.x-170,18,MUTED)
	var close:=close_rect(panel)
	plate(c,close,Color("#394957") if hover_close else Color("#293341"),Color("#61717e"),8)
	txt(c,f,close.position+Vector2(0,32),"×",close.size.x,30,PAPER,HORIZONTAL_ALIGNMENT_CENTER)
	c.draw_line(d.position+Vector2(24,92),Vector2(d.end.x-24,d.position.y+92),Color("#394355"))
	if not row.discovered:
		var sprite:Array=Codex.portrait(selected_unit,false)
		c.draw_texture_rect_region(sprite[0],Rect2(d.get_center()-Vector2(120,160),Vector2(240,240)),sprite[1],Color(.15,.19,.24,.9))
		txt(c,f,Vector2(d.position.x,d.get_center().y+112),"아직 발견하지 못한 병과입니다.",d.size.x,28,MUTED,HORIZONTAL_ALIGNMENT_CENTER)
		txt(c,f,Vector2(d.position.x,d.get_center().y+150),"전장에서 조우하거나 편입하면 정보가 공개됩니다.",d.size.x,20,MUTED,HORIZONTAL_ALIGNMENT_CENTER)
		return
	var half:=(d.size.x-72)*.5
	var left:=Rect2(d.position+Vector2(24,110),Vector2(half,d.size.y-166))
	var right:=Rect2(Vector2(left.end.x+24,left.position.y),left.size)
	_draw_profile(c,f,left,row.ally,false,row)
	_draw_profile(c,f,right,row.human,true,row)
	txt(c,f,Vector2(d.position.x,d.end.y-19),"ESC: 목록으로  ·  TAB: "+("일시정지 메뉴로 돌아가기" if return_to_pause else "전장으로 돌아가기"),d.size.x,19,MUTED,HORIZONTAL_ALIGNMENT_CENTER)

func _draw_profile(c:CanvasItem,f:Font,b:Rect2,info:Dictionary,human:bool,row:Dictionary)->void:
	var accent:=GOLD if human else MINT
	plate(c,b,Color("#202936"),Color("#655942") if human else Color("#3d6261"),10)
	txt(c,f,b.position+Vector2(20,32),"생전 모습 · 적군" if human else "현재 모습 · 아군",b.size.x-40,22,accent)
	c.draw_line(b.position+Vector2(20,45),Vector2(b.end.x-20,b.position.y+45),Color("#394355"))
	if info.is_empty():
		txt(c,f,b.position+Vector2(20,96),"대응하는 생전 병과 없음",b.size.x-40,24,MUTED)
		txt(c,f,b.position+Vector2(20,130),"별도의 생전 유닛이 등록되지 않았습니다.",b.size.x-40,20,MUTED)
		return
	var sprite:Array=Codex.portrait(selected_unit,human)
	var portrait:=Rect2(b.position+Vector2(18,60),Vector2(172,172))
	plate(c,portrait,Color("#141c27"),Color(accent,.35),8)
	c.draw_texture_rect_region(sprite[0],portrait.grow(-6),sprite[1])
	var x:=b.position.x+208
	var w:=b.end.x-x-18
	txt(c,f,Vector2(x,b.position.y+86),str(info.name),w,28,accent)
	txt(c,f,Vector2(x,b.position.y+118),str(info.role),w,20,Icons.functional_accent(info.get("icon","book")))
	txt(c,f,Vector2(x,b.position.y+154),"최대 체력  %.0f"%info.max_hp,w,24)
	if not human:
		txt(c,f,Vector2(x,b.position.y+190),"보유 %d기 · 전장 %d · 예비 %d"%[row.owned,row.live,row.reserve],w,18,MINT)
		txt(c,f,Vector2(x,b.position.y+214),"전사 %d · 최대 성장 단계 %d"%[row.dead,info.rank],w,17,MUTED)
	else:
		txt(c,f,Vector2(x,b.position.y+190),"생전 기본 능력치",w,18,MUTED)
	var origin:=b.position+Vector2(20,246)
	var available:=maxf(1.0,b.end.y-origin.y-12)
	var height:=InspectionView.action_height(info)
	var scale:=minf(1.0,available/maxf(1.0,height))
	InspectionView.draw_actions(c,f,origin,b.size.x-40,info,scale)

extends "res://tests/engine6_dynamic_retention_profile.gd"
# Isolate the actual slot drawing code from world effects and font timing.
var viewport: SubViewport
var base: Node2D
var over: Node2D
var cursor:=Vector2(-100,-100)
var field_lightning:=false
var available:=true
var retained:=true
var layout:=Vector2(2560,1440)
var callback_usec:=0
var scale_value:=.64

func draw_base() -> void:
	if retained:
		var signature: int=a._battle_skill_bar.base_signature(a.weapons,a.spells,a.barriers,true,field_lightning,available)
		a._battle_skill_bar.draw_retained_bases(base,layout/scale_value,signature)

func draw_over() -> void:
	var start:=Time.get_ticks_usec()
	a._battle_skill_bar.draw(over,a._font,layout/scale_value,cursor,a.weapons,a.spells,a.barriers,a.player_shield,true,Vector2(100,100),0.0,field_lightning,available,retained)
	callback_usec+=Time.get_ticks_usec()-start

func capture_hud_pair(label: String) -> void:
	var original: PackedByteArray
	var rows: Array=[]
	for enabled in [false,true]:
		a._battle_skill_bar.group_disjoint_slots=true
		a._battle_skill_bar.batch_slot_strokes=true
		a._battle_skill_bar.reuse_key_geometry=enabled
		a._battle_skill_bar.reset_feedback()
		base.queue_redraw()
		over.queue_redraw()
		for i in 5:await drawn()
		var im:=viewport.get_texture().get_image().get_data()
		var calls:=RenderingServer.viewport_get_render_info(viewport.get_viewport_rid(),RenderingServer.VIEWPORT_RENDER_INFO_TYPE_CANVAS,RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)
		rows.append(calls)
		check(calls>0,"actual calls "+label)
		if not enabled:original=im
		else:
			var exact:=original==im
			var changed:=0
			var max_channel:=0
			if not exact:
				for i in original.size():
					var delta:=absi(int(original[i])-int(im[i]))
					if delta>0:changed+=1
					max_channel=maxi(max_channel,delta)
			print("HUD_KEY_PACKET_PIXELS ",label," exact=",exact," changed=",changed," max=",max_channel," calls=",rows)
			check(exact,"exact HUD pixels "+label)
			check(rows[1]==rows[0],"same actual draw calls "+label)
	pixels.append({"label":label,"calls":rows})

func run() -> void:
	a=load("res://battlefield/arena.tscn").instantiate()
	root.add_child(a)
	a.set_process(false)
	a.set_physics_process(false)
	a.set_process_input(false)
	a.set_process_unhandled_input(false)
	a.unlocks.saves_enabled=false
	if DisplayServer.get_name()=="headless":
		a.free()
		quit(2)
		return
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_NO_FOCUS,true)
	Engine.max_fps=120
	await drawn()
	a.hide()
	viewport=SubViewport.new()
	viewport.size=Vector2i(layout)
	viewport.transparent_bg=false
	viewport.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	base=Node2D.new()
	over=Node2D.new()
	viewport.add_child(base)
	viewport.add_child(over)
	base.draw.connect(draw_base)
	over.draw.connect(draw_over)
	base.scale=Vector2.ONE*scale_value
	over.scale=base.scale
	a.barriers.clock=10.0
	a.spells.ready.fill(0.0)
	await capture_hud_pair("idle")
	a.spells.ready[1]=12.35
	a.spells.ready[2]=10.75
	a.spells.ready[3]=12.9
	field_lightning=true
	await capture_hud_pair("cooldown")
	var row:=Vector2((layout.x/scale_value-BattleSkillBar.WIDTH)*.5,layout.y/scale_value-112)
	cursor=row+Vector2(3*(BattleSkillBar.SLOT+BattleSkillBar.GAP)+40,40)
	a.barriers.mana[0]=0.0
	available=false
	await capture_hud_pair("hover shortage")
	base.modulate.a=.3
	over.modulate.a=.3
	await capture_hud_pair("faded")
	scale_value=.8
	base.scale=Vector2.ONE*scale_value
	over.scale=base.scale
	cursor=Vector2(-100,-100)
	await capture_hud_pair("larger faded")
	retained=false
	await capture_hud_pair("inline faded")
	var totals: Array=[]
	for enabled in [false,true,true,false]:
		a._battle_skill_bar.reuse_key_geometry=enabled
		var builds: int=a._battle_skill_bar.key_geometry_builds
		var hits: int=a._battle_skill_bar.key_geometry_hits
		var cpu_before:=callback_usec
		for j in 100:
			over.queue_redraw()
			await drawn()
		totals.append({"enabled":enabled,"builds":a._battle_skill_bar.key_geometry_builds-builds,"hits":a._battle_skill_bar.key_geometry_hits-hits,"draw_cpu_usec":callback_usec-cpu_before})
	print("HUD_KEY_PACKET_REUSE ",JSON.stringify(totals))
	check(totals[1].hits>=99 and totals[2].hits>=99,"stable exact key packet reused")
	a.free()
	viewport.free()
	print("HUD_KEY_PACKET_DONE checks=",checks," failed=",failed)
	quit(int(failed))

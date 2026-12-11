extends Node2D
# Preserve base -> impacts -> following sibling ordering. Effects remain in world coordinates.
var base: Node2D
var shield: PlayerShield
var point:=Vector2.ZERO
var now:=0.0
var key: Array=[]
var effects_live:=false
var base_draws:=0
var effect_draws:=0
# Optional diagnostic ledger; counts requests, not executed draw callbacks.
var operation_ledger: RefCounted

func setup() -> void:
	physics_interpolation_mode=Node.PHYSICS_INTERPOLATION_MODE_OFF
	base=Node2D.new()
	base.name="Base"
	base.physics_interpolation_mode=Node.PHYSICS_INTERPOLATION_MODE_OFF
	base.show_behind_parent=true
	add_child(base)
	base.draw.connect(_draw_base)
	clear_packet()

func clear_packet() -> void:
	hide()
	base.hide()
	shield=null
	key.clear()
	effects_live=false
	queue_redraw()

func prepare(owner: PlayerShield,p: Vector2,t: float) -> void:
	if operation_ledger!=null:operation_ledger.add("packet.prepares")
	var changed_owner:=shield!=owner or not visible
	shield=owner
	point=p
	now=t
	show()
	var fade:=shield.base_fade(now)
	var next_key: Array=[shield.get_instance_id(),shield.radius,shield.ink,shield.enhanced,fade]
	base.visible=fade>0.0
	base.position=p
	if next_key!=key:
		key=next_key
		if fade>0.0:
			if operation_ledger!=null:operation_ledger.add("packet.base_redraw_requests")
			base.queue_redraw()
	var live:=shield.has_visual_effects(now)
	if changed_owner or live or effects_live:
		if operation_ledger!=null:operation_ledger.add("packet.effect_redraw_requests")
		queue_redraw()
	effects_live=live

func _draw_base() -> void:
	if shield!=null and not key.is_empty():
		shield.draw_base(base,Vector2.ZERO,float(key[4]))
		base_draws+=1

func _draw() -> void:
	if shield!=null and effects_live:
		shield.draw_effects(self,point,now)
		effect_draws+=1

extends Node2D
# Shared retained player commands. The caller owns depth/order and interpolation.
signal rendered
var arena
var ring: Node2D
var retained:=false
var point:=Vector2.ZERO
var key: Array=[]
var inputs: Array=[]
var ring_hit := -1.0
var profile_label: String="retained_player_draw"
var draws:=0

func setup(owner, label: String) -> void:
	arena=owner
	profile_label=label
	physics_interpolation_mode=Node.PHYSICS_INTERPOLATION_MODE_OFF
	ring=Node2D.new()
	ring.name="Ring"
	ring.physics_interpolation_mode=Node.PHYSICS_INTERPOLATION_MODE_OFF
	ring.show_behind_parent=true
	add_child(ring)
	ring.draw.connect(_draw_ring)
	ring.hide()

func clear_packet() -> void:
	hide()
	key.clear()
	inputs.clear()
	ring_hit = -1.0
	retained=false
	if ring!=null:ring.hide()
	queue_redraw()

func prepare(p: Vector2, enabled: bool) -> void:
	point=p
	show()
	if retained!=enabled:
		retained=enabled
		ring.visible=retained
		key.clear()
		ring_hit = -1.0
	if not retained:
		position=Vector2.ZERO
		queue_redraw()
		return
	if position!=p:position=p
	var show_ring:bool=arena._reaper_presentation.arrival_remaining<=0.0
	if ring.visible!=show_ring:
		ring.visible=show_ring
		ring_hit=-1.0
	var next_inputs: Array=arena._player_render_inputs()
	var next_ring_hit: float = next_inputs[0]
	if next_ring_hit != ring_hit:
		ring_hit = next_ring_hit
		ring.queue_redraw()
	var next_key: Array=arena._player_render_key(next_inputs)
	if next_key!=key:
		key=next_key
		inputs=next_inputs
		queue_redraw()

func _draw_ring() -> void:
	if retained:
		arena._draw_player_ring(ring, Vector2.ZERO, ring_hit)

func _draw() -> void:
	if arena==null or not visible:return
	var started: int=arena._combat_profile.stamp()
	arena._draw_player(Vector2.ZERO if retained else point,self,not retained,inputs if retained else [])
	draws+=1
	rendered.emit()
	arena._combat_profile.record(profile_label,started)

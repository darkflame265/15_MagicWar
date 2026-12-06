extends SceneTree
const Warning = preload("res://battlefield/encounters/convergence_warning.gd")

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var warning := Warning.new()
	root.add_child(warning)
	var idle: Array[Dictionary] = []
	warning.sync(10, idle, 0.0)
	assert(warning._slots.size() == 2 and not warning._slots[0].visible and not warning._slots[1].visible)
	var prewarmed := warning._slots.duplicate()
	var center := Vector2(300,400)
	var axes := PackedVector2Array([Vector2.RIGHT,Vector2.UP,Vector2.LEFT])
	var rings: Array[Dictionary] = [{"serial":1,"center":center,"axes":axes,"radius":360.0,"start":1.0,"fire":1.72},{"serial":2,"center":center,"axes":axes,"radius":470.0,"start":1.18,"fire":1.90}]
	warning.sync(10,rings,1.05)
	assert(warning._slots == prewarmed)
	assert(warning._slots[0].visible and not warning._slots[1].visible)
	assert(warning._slots[0].multimesh.visible_instance_count==3)
	for i in axes.size():
		var transform := Warning.marker_transform(center,axes[i],360.0)
		assert((transform*Vector2(Warning.TIP_OFFSET,0.0)).is_equal_approx(center+axes[i]*360.0))
	warning.sync(10,rings,1.30)
	assert(warning._slots[1].visible)
	var existing := warning._slots[1]
	rings.pop_front()
	warning.sync(10,rings,1.75)
	assert(not warning._slots[0].visible and existing.visible)
	assert(warning._slots.size()==2)
	warning.sync(10,rings,1.91)
	assert(not existing.visible)
	rings.clear()
	warning.sync(10,rings,2.0)
	assert(not warning._slots[0].visible and not existing.visible)
	warning.clear()
	warning.queue_free()
	print("CONVERGENCE WARNING POOL PASS")
	quit()
